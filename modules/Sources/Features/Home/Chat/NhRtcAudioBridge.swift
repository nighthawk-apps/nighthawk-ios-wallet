//
//  NhRtcMediaController.swift
//  Home
//
//  Live 1:1 WebRTC audio + video controller backed by the isolated
//  BlackhawkRtc.xcframework (str0m + pure-Rust Opus + VideoToolbox + AVAudioEngine).
//

import AVFoundation
import BlackhawkRtc
import CoreMedia
import CoreVideo
import Foundation
import UIKit
import VideoToolbox

extension NhRtcMediaController {
    // MARK: - AVAudioEngine (48 kHz mono 20 ms)

    func startMediaPumpsIfNeeded(withVideo: Bool) {
        lock.lock()
        if mediaPumpsStarted {
            lock.unlock()
            return
        }
        mediaPumpsStarted = true
        lock.unlock()

        beginCallBackgroundTask()
        startAudioEngine()
        if withVideo {
            startVideoDecodeLoopIfNeeded()
            startCameraCaptureIfAuthorized()
        }
    }

    #if os(iOS)
    func beginCallBackgroundTask() {
        lock.lock()
        wantsBackgroundTask = true
        lock.unlock()
        Task { @MainActor in
            self.beginCallBackgroundTaskOnMain()
        }
    }

    @MainActor
    func beginCallBackgroundTaskOnMain() {
        lock.lock()
        let want = wantsBackgroundTask
        let existing = callBackgroundTask
        lock.unlock()
        guard want, existing == .invalid else { return }
        let task = UIApplication.shared.beginBackgroundTask(withName: "nighthawk.call") { [weak self] in
            Task { @MainActor in
                self?.endCallBackgroundTaskOnMain()
            }
        }
        lock.lock()
        if wantsBackgroundTask, callBackgroundTask == .invalid {
            callBackgroundTask = task
            lock.unlock()
        } else {
            lock.unlock()
            if task != .invalid {
                UIApplication.shared.endBackgroundTask(task)
            }
        }
    }

    func endCallBackgroundTask() {
        lock.lock()
        wantsBackgroundTask = false
        lock.unlock()
        Task { @MainActor in
            self.endCallBackgroundTaskOnMain()
        }
    }

    @MainActor
    func endCallBackgroundTaskOnMain() {
        lock.lock()
        let task = callBackgroundTask
        callBackgroundTask = .invalid
        lock.unlock()
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
    }
    #endif

    func startAudioEngine() {
        // The call can end before this runs. Never open the microphone for an ended call.
        lock.lock()
        let callIsActive = engine != nil && mediaPumpsStarted
        lock.unlock()
        guard callIsActive else { return }

        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetooth])
        try? session.setPreferredSampleRate(48_000)
        try? session.setPreferredIOBufferDuration(0.02)
        try? session.setActive(true)
        #endif

        let avEngine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        avEngine.attach(player)

        guard let targetFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: 48_000,
            channels: 1,
            interleaved: true
        ) else { return }

        avEngine.connect(player, to: avEngine.mainMixerNode, format: targetFormat)

        let inputNode = avEngine.inputNode
        let hwFormat = inputNode.outputFormat(forBus: 0)
        if hwFormat.sampleRate > 0 && hwFormat.channelCount > 0,
           let converter = AVAudioConverter(from: hwFormat, to: targetFormat) {
            inputNode.installTap(onBus: 0, bufferSize: 960, format: hwFormat) { [weak self] buffer, _ in
                self?.handleCapturedAudio(buffer: buffer, converter: converter, targetFormat: targetFormat)
            }
        }

        do {
            try avEngine.start()
            player.play()
        } catch {
            // Headless Simulator without audio hardware still pumps poll/DTLS cleanly.
            inputNode.removeTap(onBus: 0)
            return
        }

        _ = installAudioPlayback(
            avEngine: avEngine,
            player: player,
            inputNode: inputNode,
            targetFormat: targetFormat
        )
    }

    /// Commits a started `AVAudioEngine` into active state, or tears it down if the call
    /// ended mid-startup. The `DispatchSourceTimer` is created only after the guard so no
    /// path ever cancels or releases an unresumed timer (which traps in libdispatch).
    @discardableResult
    func installAudioPlayback(
        avEngine: AVAudioEngine,
        player: AVAudioPlayerNode,
        inputNode: AVAudioInputNode?,
        targetFormat: AVAudioFormat
    ) -> Bool {
        lock.lock()
        guard engine != nil, mediaPumpsStarted else {
            lock.unlock()
            inputNode?.removeTap(onBus: 0)
            player.stop()
            avEngine.stop()
            #if os(iOS)
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            #endif
            return false
        }
        let playbackTimer = DispatchSource.makeTimerSource(queue: audioPlaybackQueue)
        playbackTimer.schedule(deadline: .now() + .milliseconds(20), repeating: .milliseconds(20))
        playbackTimer.setEventHandler { [weak self] in
            self?.pumpAudioPlayback(player: player, format: targetFormat)
        }
        let oldTimer = audioPlaybackTimer
        let oldEngine = audioEngine
        let oldPlayer = playerNode
        let oldObs = audioInterruptionObserver
        audioEngine = avEngine
        playerNode = player
        audioPlaybackTimer = playbackTimer
        pcmRingBuffer.removeAll()
        audioInterruptionObserver = nil
        #if os(iOS)
        audioInterruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: nil
        ) { [weak self] note in
            self?.handleAudioInterruption(note)
        }
        #endif
        lock.unlock()

        if let oldObs {
            NotificationCenter.default.removeObserver(oldObs)
        }
        oldTimer?.cancel()
        if oldEngine != nil || oldPlayer != nil {
            if DispatchQueue.getSpecific(key: Self.audioPlaybackQueueToken) == nil {
                audioPlaybackQueue.sync {}
            }
            oldEngine?.inputNode.removeTap(onBus: 0)
            oldPlayer?.stop()
            oldEngine?.stop()
        }
        playbackTimer.resume()
        return true
    }

    #if os(iOS)
    func handleAudioInterruption(_ notification: Notification) {
        guard let rawType = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: rawType),
              type == .ended else {
            return
        }
        lock.lock()
        let active = engine != nil
        let avEngine = audioEngine
        let player = playerNode
        lock.unlock()
        guard active else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetooth])
        try? session.setActive(true)
        if let avEngine, !avEngine.isRunning {
            try? avEngine.start()
        }
        player?.play()
    }
    #endif

    func handleCapturedAudio(
        buffer: AVAudioPCMBuffer,
        converter: AVAudioConverter,
        targetFormat: AVAudioFormat
    ) {
        let ratio = 48_000.0 / max(buffer.format.sampleRate, 1.0)
        let outCap = AVAudioFrameCount(max(Double(buffer.frameLength) * ratio + 32, 960))
        guard let outBuf = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: outCap) else {
            return
        }

        var error: NSError?
        var consumed = false
        converter.convert(to: outBuf, error: &error) { _, outStatus in
            if consumed {
                outStatus.pointee = .noDataNow
                return nil
            }
            consumed = true
            outStatus.pointee = .haveData
            return buffer
        }
        guard error == nil, let channels = outBuf.int16ChannelData else { return }
        let count = Int(outBuf.frameLength)
        let ptr = channels[0]

        lock.lock()
        for i in 0..<count {
            pcmRingBuffer.append(ptr[i])
        }
        var chunks: [[Int16]] = []
        while pcmRingBuffer.count >= 960 {
            chunks.append(Array(pcmRingBuffer.prefix(960)))
            pcmRingBuffer.removeFirst(960)
        }
        let eng = engine
        lock.unlock()

        let tsMs = UInt64(Date().timeIntervalSince1970 * 1000)
        for chunk in chunks {
            try? eng?.pushPcm20ms(samples: chunk, timestampMs: tsMs)
        }
    }

    func pumpAudioPlayback(player: AVAudioPlayerNode, format: AVAudioFormat) {
        lock.lock()
        let eng = (audioEngine != nil && playerNode === player) ? engine : nil
        lock.unlock()
        guard let samples = eng?.popPcm20ms(), samples.count == 960 else { return }
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 960),
              let channels = buf.int16ChannelData else { return }
        buf.frameLength = 960
        samples.withUnsafeBufferPointer { src in
            guard let base = src.baseAddress else { return }
            channels[0].update(from: base, count: 960)
        }
        player.scheduleBuffer(buf, completionHandler: nil)
    }

    func stopAudioEngine() {
        lock.lock()
        let timer = audioPlaybackTimer
        let eng = audioEngine
        let player = playerNode
        let obs = audioInterruptionObserver
        audioPlaybackTimer = nil
        audioEngine = nil
        playerNode = nil
        audioInterruptionObserver = nil
        pcmRingBuffer.removeAll()
        lock.unlock()

        if let obs {
            NotificationCenter.default.removeObserver(obs)
        }
        timer?.cancel()
        if DispatchQueue.getSpecific(key: Self.audioPlaybackQueueToken) == nil {
            audioPlaybackQueue.sync {}
        }
        eng?.inputNode.removeTap(onBus: 0)
        player?.stop()
        eng?.stop()
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }
}
