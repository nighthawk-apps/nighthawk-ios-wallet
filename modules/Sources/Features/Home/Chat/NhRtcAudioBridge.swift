//
//  NhRtcAudioBridge.swift
//  Home
//
//  The microphone and the speaker of a call.
//

import AVFoundation
import Foundation

/// Moves speech between the audio hardware and the call engine, as 20 ms frames of 48 kHz mono,
/// 16-bit little-endian. The hardware sets the pace in both directions.
final class NhCallAudio: @unchecked Sendable {
    static let frameSamples = 960
    static let frameBytes = frameSamples * MemoryLayout<Int16>.size
    private static let sampleRate = 48_000.0
    /// How many frames the speaker has waiting, so that a late one is not heard.
    private static let framesAhead = 3

    private let push: @Sendable (Data) -> Void
    private let pull: @Sendable () -> Data?
    private let queue = DispatchQueue(label: "com.nighthawkapps.rtc.audio", qos: .userInteractive)
    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private var observers: [NSObjectProtocol] = []
    private var isStopped = false

    /// `pull` returns nil once the call is over.
    init(push: @escaping @Sendable (Data) -> Void, pull: @escaping @Sendable () -> Data?) {
        self.push = push
        self.pull = pull
    }

    func start() {
        queue.async { [self] in
            guard !isStopped else { return }
            observeAudioChanges()
            open()
        }
    }

    /// Returns when the microphone is off. It stays off: use a new instance for the next call.
    func stop() {
        queue.sync {
            isStopped = true
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            close()
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    // MARK: - On the audio queue

    private func open() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetooth])
        try? session.setPreferredSampleRate(Self.sampleRate)
        try? session.setPreferredIOBufferDuration(0.02)
        try? session.setActive(true)

        let engine = AVAudioEngine()
        let input = engine.inputNode
        #if !targetEnvironment(simulator)
        // Echo cancellation. Without it the other side hears itself from our speaker.
        try? input.setVoiceProcessingEnabled(true)
        #endif
        let player = AVAudioPlayerNode()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: Self.speakerFormat)
        if let microphone = NhMicrophoneFramer(format: input.outputFormat(forBus: 0)) {
            input.installTap(onBus: 0, bufferSize: AVAudioFrameCount(Self.frameSamples), format: microphone.format) { [push] buffer, _ in
                microphone.frames(from: buffer).forEach(push)
            }
        }
        do {
            try engine.start()
        } catch {
            // No audio hardware, or another app has it: we try again when that changes.
            input.removeTap(onBus: 0)
            return
        }
        self.engine = engine
        self.player = player
        player.play()
        for _ in 0..<Self.framesAhead {
            playNext(on: player)
        }
    }

    private func close() {
        guard let engine, let player else { return }
        self.engine = nil
        self.player = nil
        engine.inputNode.removeTap(onBus: 0)
        player.stop()
        engine.stop()
    }

    private func reopen() {
        guard !isStopped else { return }
        close()
        open()
    }

    /// Each frame the speaker finishes asks for the next one.
    private func playNext(on player: AVAudioPlayerNode) {
        guard player === self.player, let pcm = pull(), let buffer = Self.speakerBuffer(pcm) else { return }
        player.scheduleBuffer(buffer, completionCallbackType: .dataConsumed) { [weak self] _ in
            guard let self else { return }
            queue.async { self.playNext(on: player) }
        }
    }

    /// The audio engine stops when a phone call interrupts it, when headphones come or go, and when
    /// the system restarts its audio server.
    private func observeAudioChanges() {
        observe(AVAudioSession.interruptionNotification) { [weak self] note in
            let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt)
                .flatMap(AVAudioSession.InterruptionType.init(rawValue:))
            if type == .ended {
                self?.reopen()
            }
        }
        observe(.AVAudioEngineConfigurationChange) { [weak self] note in
            guard let self, let engine, note.object as? AVAudioEngine === engine, !engine.isRunning else { return }
            reopen()
        }
        observe(AVAudioSession.mediaServicesWereResetNotification) { [weak self] _ in
            self?.reopen()
        }
    }

    private func observe(_ name: Notification.Name, _ action: @escaping (Notification) -> Void) {
        observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [queue] note in
            queue.async { action(note) }
        })
    }

    /// The mixer takes floating point only.
    private static let speakerFormat = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)

    static func speakerBuffer(_ pcm: Data) -> AVAudioPCMBuffer? {
        guard pcm.count == frameBytes, let speakerFormat,
              let buffer = AVAudioPCMBuffer(pcmFormat: speakerFormat, frameCapacity: AVAudioFrameCount(frameSamples)),
              let samples = buffer.floatChannelData?[0] else {
            return nil
        }
        buffer.frameLength = AVAudioFrameCount(frameSamples)
        pcm.withUnsafeBytes { raw in
            for index in 0..<frameSamples {
                let level = Int16(littleEndian: raw.loadUnaligned(fromByteOffset: index * MemoryLayout<Int16>.size, as: Int16.self))
                samples[index] = Float(level) / 32_768
            }
        }
        return buffer
    }
}

/// Turns the microphone's buffers, whatever their size and format, into frames for the engine.
final class NhMicrophoneFramer: @unchecked Sendable {
    let format: AVAudioFormat
    private let converter: AVAudioConverter
    private var rest = Data()

    /// Nil when there is no microphone.
    init?(format: AVAudioFormat) {
        guard format.sampleRate > 0, format.channelCount > 0,
              let speech = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 48_000, channels: 1, interleaved: true),
              let converter = AVAudioConverter(from: format, to: speech) else {
            return nil
        }
        // With echo cancellation some devices offer several channels. The first one is the voice.
        converter.channelMap = [0]
        self.format = format
        self.converter = converter
    }

    func frames(from buffer: AVAudioPCMBuffer) -> [Data] {
        let ratio = converter.outputFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64
        guard let speech = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: capacity) else { return [] }
        var isUsed = false
        let status = converter.convert(to: speech, error: nil) { _, inputStatus in
            inputStatus.pointee = isUsed ? .noDataNow : .haveData
            defer { isUsed = true }
            return isUsed ? nil : buffer
        }
        guard status != .error, let samples = speech.int16ChannelData?[0] else { return [] }
        rest.append(Data(bytes: samples, count: Int(speech.frameLength) * MemoryLayout<Int16>.size))
        var frames: [Data] = []
        while rest.count >= NhCallAudio.frameBytes {
            frames.append(Data(rest.prefix(NhCallAudio.frameBytes)))
            rest = Data(rest.dropFirst(NhCallAudio.frameBytes))
        }
        return frames
    }
}
