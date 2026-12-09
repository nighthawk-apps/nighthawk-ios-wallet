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

public struct NhRtcStartResult: Sendable {
    public let offerWire: String
    public let localUfrag: String
    public let localDtlsFpHex: String
}

public struct NhRtcAnswerResult: Sendable {
    public let answerWire: String
    public let localUfrag: String
    public let localDtlsFpHex: String
}

public struct NhRtcPollUpdate: Equatable, Sendable {
    public let callId: String
    public let mediaLinked: Bool
    public let sasCode: String?
    public let outgoingSignals: [String]
}

public final class NhRtcMediaController: @unchecked Sendable {
    public static let shared = NhRtcMediaController()

    private let lock = NSLock()
    private var engine: CallEngine?
    private var activeCallId: String = ""
    private var activeVideo: Bool = false
    private var mediaPumpsStarted: Bool = false
    #if os(iOS)
    private var callBackgroundTask: UIBackgroundTaskIdentifier = .invalid
    #endif
    private var pollTimer: DispatchSourceTimer?
    private var pollContinuation: AsyncStream<NhRtcPollUpdate>.Continuation?

    private var audioEngine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?
    private var audioPlaybackTimer: DispatchSourceTimer?
    private var pcmRingBuffer: [Int16] = []

    private var compressionSession: VTCompressionSession?
    private var decompressionSession: VTDecompressionSession?
    private var formatDescription: CMVideoFormatDescription?
    private var cachedSps: Data?
    private var cachedPps: Data?
    private var videoDecodeTimer: DispatchSourceTimer?
    private var captureSession: AVCaptureSession?
    private var captureDelegate: CameraCaptureDelegate?
    private let captureQueue = DispatchQueue(label: "com.nighthawkapps.rtc.camera", qos: .userInitiated)
    private var audioInterruptionObserver: NSObjectProtocol?
    public var onRemoteDecodedFrame: (@Sendable (CVPixelBuffer) -> Void)?

    public var hasActiveCall: Bool {
        lock.lock()
        defer { lock.unlock() }
        return engine != nil
    }

    public var localCaptureSession: AVCaptureSession? {
        lock.lock()
        defer { lock.unlock() }
        return captureSession
    }

    private init() {}

    public func startOutgoing(
        callId: String,
        video: Bool,
        iceConfig: NhCallIceConfig
    ) -> (result: NhRtcStartResult, updates: AsyncStream<NhRtcPollUpdate>)? {
        let nowS = UInt64(Date().timeIntervalSince1970)
        guard let eng = createEngine(video: video, iceConfig: iceConfig) else {
            return nil
        }
        do {
            let wire = try eng.startOutgoing(callId: callId, nowUnixS: nowS, video: video)
            let fp = eng.localDtlsFingerprintHex()
            let ufrag = eng.localIceUfrag()
            let stream = installEngine(eng, callId: callId, video: video)
            return (
                NhRtcStartResult(offerWire: wire, localUfrag: ufrag, localDtlsFpHex: fp),
                stream
            )
        } catch {
            return nil
        }
    }

    public func prepareIncomingOffer(
        callId: String,
        offerWire: String,
        video: Bool,
        iceConfig: NhCallIceConfig
    ) -> (immediateSignals: [String], updates: AsyncStream<NhRtcPollUpdate>)? {
        let nowS = UInt64(Date().timeIntervalSince1970)
        guard let eng = createEngine(video: video, iceConfig: iceConfig) else {
            return nil
        }
        do {
            let signals = try eng.applySignal(wire: offerWire, nowUnixS: nowS)
            let stream = installEngine(eng, callId: callId, video: video)
            return (signals, stream)
        } catch {
            return nil
        }
    }

    public func acceptIncoming(acceptVideo: Bool) -> NhRtcAnswerResult? {
        let nowS = UInt64(Date().timeIntervalSince1970)
        lock.lock()
        guard let eng = engine else {
            lock.unlock()
            return nil
        }
        let useVideo = activeVideo && acceptVideo
        activeVideo = useVideo
        lock.unlock()

        do {
            guard let answerWire = try eng.acceptIncoming(nowUnixS: nowS, acceptVideo: acceptVideo) else {
                return nil
            }
            let fp = eng.localDtlsFingerprintHex()
            let ufrag = eng.localIceUfrag()
            startMediaPumpsIfNeeded(withVideo: useVideo)
            return NhRtcAnswerResult(answerWire: answerWire, localUfrag: ufrag, localDtlsFpHex: fp)
        } catch {
            return nil
        }
    }

    public func applyRemoteSignal(
        wire: String,
        isAnswer: Bool = false,
        answerHasVideo: Bool = false
    ) -> [String] {
        let nowS = UInt64(Date().timeIntervalSince1970)
        lock.lock()
        guard let eng = engine else {
            lock.unlock()
            return []
        }
        if isAnswer {
            activeVideo = activeVideo && answerHasVideo
        }
        let useVideo = activeVideo
        lock.unlock()

        let signals = (try? eng.applySignal(wire: wire, nowUnixS: nowS)) ?? []
        if isAnswer {
            startMediaPumpsIfNeeded(withVideo: useVideo)
        }
        return signals
    }

    public func setMuted(_ muted: Bool) {
        lock.lock()
        let eng = engine
        lock.unlock()
        eng?.setMuted(muted: muted)
    }

    public func setVideoEnabled(_ enabled: Bool) {
        lock.lock()
        let eng = engine
        let started = mediaPumpsStarted
        activeVideo = enabled
        lock.unlock()
        eng?.setVideoEnabled(enabled: enabled)
        guard eng != nil, started else { return }
        if enabled {
            startVideoDecodeLoopIfNeeded()
            startCameraCaptureIfAuthorized()
        } else {
            stopCameraCapture()
        }
    }

    public func regatherIce() -> [String] {
        lock.lock()
        let eng = engine
        lock.unlock()
        guard let eng else { return [] }
        let nowS = UInt64(Date().timeIntervalSince1970)
        return eng.regatherIce(nowUnixS: nowS)
    }

    /// Encode a captured `CVPixelBuffer` via `VTCompressionSession` into H.264 Annex-B
    /// and push it into `CallEngine.pushEncodedVideo`.
    public func pushCameraPixelBuffer(_ pixelBuffer: CVPixelBuffer, presentationTime: CMTime) {
        lock.lock()
        let eng = engine
        let videoOn = activeVideo
        lock.unlock()
        guard let eng, videoOn else { return }

        let width = Int32(CVPixelBufferGetWidth(pixelBuffer))
        let height = Int32(CVPixelBufferGetHeight(pixelBuffer))
        guard width > 0, height > 0 else { return }

        ensureCompressionSession(width: width, height: height, engine: eng)
        guard let session = compressionSession else { return }

        VTCompressionSessionEncodeFrame(
            session,
            imageBuffer: pixelBuffer,
            presentationTimeStamp: presentationTime,
            duration: CMTime(value: 1, timescale: 15),
            frameProperties: nil,
            sourceFrameRefcon: nil,
            infoFlagsOut: nil
        )
    }

    @discardableResult
    public func stop(emitEndSignal: Bool = false) -> String? {
        let nowS = UInt64(Date().timeIntervalSince1970)
        lock.lock()
        let endWire = emitEndSignal ? engine?.end(nowUnixS: nowS) : nil
        pollTimer?.cancel()
        pollTimer = nil
        pollContinuation?.finish()
        pollContinuation = nil
        engine = nil
        activeCallId = ""
        activeVideo = false
        mediaPumpsStarted = false
        lock.unlock()

        stopCameraCapture()
        stopAudioEngine()
        stopVideoToolbox()
        #if os(iOS)
        endCallBackgroundTask()
        #endif
        DarkircDaemonManager.shared.callDidEnd()
        return endWire
    }

    // MARK: - Private Setup & Poll Loop

    private func createEngine(video: Bool, iceConfig: NhCallIceConfig) -> CallEngine? {
        let policy: RtcEngineIcePolicy = iceConfig.requiresTurnRelay
            ? .turnRelayOnly
            : .allowDirectWithWarning
        let cfg = RtcEngineConfig(
            video: video,
            icePolicy: policy,
            iceServers: iceConfig.preferredIceServers(),
            disableDirectConnection: iceConfig.disableDirectConnection,
            turnCredentials: nil,
            relaySocksPort: iceConfig.relaySocksPort
        )
        return try? CallEngine(config: cfg)
    }

    private func installEngine(
        _ eng: CallEngine,
        callId: String,
        video: Bool
    ) -> AsyncStream<NhRtcPollUpdate> {
        lock.lock()
        pollTimer?.cancel()
        pollTimer = nil
        pollContinuation?.finish()
        pollContinuation = nil
        engine = eng
        activeCallId = callId
        activeVideo = video
        mediaPumpsStarted = false

        var capturedCont: AsyncStream<NhRtcPollUpdate>.Continuation?
        let stream = AsyncStream<NhRtcPollUpdate> { continuation in
            capturedCont = continuation
        }
        pollContinuation = capturedCont

        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .userInteractive))
        timer.schedule(deadline: .now() + .milliseconds(20), repeating: .milliseconds(20))
        timer.setEventHandler { [weak self] in
            self?.tickPoll()
        }
        pollTimer = timer
        lock.unlock()

        timer.resume()
        return stream
    }

    private func tickPoll() {
        lock.lock()
        guard let eng = engine else {
            lock.unlock()
            return
        }
        let callId = activeCallId
        let cont = pollContinuation
        lock.unlock()

        let nowS = UInt64(Date().timeIntervalSince1970)
        let res = eng.poll(nowUnixS: nowS)
        cont?.yield(
            NhRtcPollUpdate(
                callId: callId,
                mediaLinked: res.mediaLinked,
                sasCode: res.sasCode,
                outgoingSignals: res.outgoingSignals
            )
        )
    }

    // MARK: - AVAudioEngine (48 kHz mono 20 ms)

    private func startMediaPumpsIfNeeded(withVideo: Bool) {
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
    private func beginCallBackgroundTask() {
        guard callBackgroundTask == .invalid else { return }
        callBackgroundTask = UIApplication.shared.beginBackgroundTask(withName: "nighthawk.call") { [weak self] in
            self?.endCallBackgroundTask()
        }
    }

    private func endCallBackgroundTask() {
        guard callBackgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(callBackgroundTask)
        callBackgroundTask = .invalid
    }
    #endif

    private func startAudioEngine() {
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
            return
        }

        let playbackTimer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .userInteractive))
        playbackTimer.schedule(deadline: .now() + .milliseconds(20), repeating: .milliseconds(20))
        playbackTimer.setEventHandler { [weak self] in
            self?.pumpAudioPlayback(player: player, format: targetFormat)
        }
        playbackTimer.resume()

        lock.lock()
        audioEngine = avEngine
        playerNode = player
        audioPlaybackTimer = playbackTimer
        pcmRingBuffer.removeAll()
        if let oldObs = audioInterruptionObserver {
            NotificationCenter.default.removeObserver(oldObs)
            audioInterruptionObserver = nil
        }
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
    }

    #if os(iOS)
    private func handleAudioInterruption(_ notification: Notification) {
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

    private func handleCapturedAudio(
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
        guard error == nil, let ch = outBuf.int16ChannelData else { return }
        let count = Int(outBuf.frameLength)
        let ptr = ch[0]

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

    private func pumpAudioPlayback(player: AVAudioPlayerNode, format: AVAudioFormat) {
        lock.lock()
        let eng = engine
        lock.unlock()
        guard let samples = eng?.popPcm20ms(), samples.count == 960 else { return }
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 960),
              let ch = buf.int16ChannelData else { return }
        buf.frameLength = 960
        samples.withUnsafeBufferPointer { src in
            guard let base = src.baseAddress else { return }
            ch[0].update(from: base, count: 960)
        }
        player.scheduleBuffer(buf, completionHandler: nil)
    }

    private func stopAudioEngine() {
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
        eng?.inputNode.removeTap(onBus: 0)
        player?.stop()
        eng?.stop()
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }

    // MARK: - VideoToolbox H.264 Bridge

    private func ensureCompressionSession(width: Int32, height: Int32, engine: CallEngine) {
        if compressionSession != nil { return }
        let refcon = Unmanaged.passUnretained(engine).toOpaque()
        var session: VTCompressionSession?
        let status = VTCompressionSessionCreate(
            allocator: nil,
            width: width,
            height: height,
            codecType: kCMVideoCodecType_H264,
            encoderSpecification: nil,
            imageBufferAttributes: nil,
            compressedDataAllocator: nil,
            outputCallback: { outputCallbackRefCon, _, status, _, sampleBuffer in
                guard status == noErr,
                      let refcon = outputCallbackRefCon,
                      let sampleBuffer else { return }
                let eng = Unmanaged<CallEngine>.fromOpaque(refcon).takeUnretainedValue()
                NhRtcMediaController.forwardCompressedSampleBuffer(sampleBuffer, to: eng)
            },
            refcon: refcon,
            compressionSessionOut: &session
        )
        guard status == noErr, let session else { return }
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_ProfileLevel, value: kVTProfileLevel_H264_Baseline_AutoLevel)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_MaxKeyFrameInterval, value: 30 as CFNumber)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AverageBitRate, value: 450_000 as CFNumber)
        VTCompressionSessionPrepareToEncodeFrames(session)
        compressionSession = session
    }

    private static func forwardCompressedSampleBuffer(_ sampleBuffer: CMSampleBuffer, to engine: CallEngine) {
        guard let dataBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { return }
        var annexB = Data()
        let startCode = Data([0, 0, 0, 1])

        let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[CFString: Any]]
        let isKeyframe = !(attachments?.first?[kCMSampleAttachmentKey_NotSync] as? Bool ?? false)

        if isKeyframe, let fmt = CMSampleBufferGetFormatDescription(sampleBuffer) {
            var spsPtr: UnsafePointer<UInt8>?
            var spsLen = 0
            var ppsPtr: UnsafePointer<UInt8>?
            var ppsLen = 0
            if CMVideoFormatDescriptionGetH264ParameterSetAtIndex(fmt, parameterSetIndex: 0, parameterSetPointerOut: &spsPtr, parameterSetSizeOut: &spsLen, parameterSetCountOut: nil, nalUnitHeaderLengthOut: nil) == noErr,
               let spsPtr {
                annexB.append(startCode)
                annexB.append(spsPtr, count: spsLen)
            }
            if CMVideoFormatDescriptionGetH264ParameterSetAtIndex(fmt, parameterSetIndex: 1, parameterSetPointerOut: &ppsPtr, parameterSetSizeOut: &ppsLen, parameterSetCountOut: nil, nalUnitHeaderLengthOut: nil) == noErr,
               let ppsPtr {
                annexB.append(startCode)
                annexB.append(ppsPtr, count: ppsLen)
            }
        }

        var totalLen = 0
        var ptr: UnsafeMutablePointer<Int8>?
        guard CMBlockBufferGetDataPointer(dataBuffer, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &totalLen, dataPointerOut: &ptr) == noErr,
              let ptr else { return }
        var offset = 0
        while offset + 4 <= totalLen {
            var nalLenBE: UInt32 = 0
            memcpy(&nalLenBE, ptr.advanced(by: offset), 4)
            let nalLen = Int(CFSwapInt32BigToHost(nalLenBE))
            offset += 4
            guard nalLen > 0, offset + nalLen <= totalLen else { break }
            annexB.append(startCode)
            annexB.append(UnsafeBufferPointer(start: UnsafeRawPointer(ptr.advanced(by: offset)).assumingMemoryBound(to: UInt8.self), count: nalLen))
            offset += nalLen
        }
        guard !annexB.isEmpty else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let ts90k = pts.isValid ? UInt32(max(0, CMTimeConvertScale(pts, timescale: 90_000, method: .default).value)) : 0
        try? engine.pushEncodedVideo(
            frame: RtcVideoFrame(
                codec: .h264,
                keyframe: isKeyframe,
                timestamp90khz: ts90k,
                payload: annexB
            )
        )
    }

    private func startVideoDecodeLoopIfNeeded() {
        lock.lock()
        if videoDecodeTimer != nil {
            lock.unlock()
            return
        }
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .userInitiated))
        timer.schedule(deadline: .now() + .milliseconds(16), repeating: .milliseconds(16))
        timer.setEventHandler { [weak self] in
            self?.pumpVideoDecode()
        }
        videoDecodeTimer = timer
        lock.unlock()
        timer.resume()
    }

    // MARK: - AVCaptureSession Camera Pump

    private final class CameraCaptureDelegate: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
        weak var owner: NhRtcMediaController?

        init(owner: NhRtcMediaController) {
            self.owner = owner
        }

        func captureOutput(
            _ output: AVCaptureOutput,
            didOutput sampleBuffer: CMSampleBuffer,
            from connection: AVCaptureConnection
        ) {
            guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
            let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
            owner?.pushCameraPixelBuffer(pixelBuffer, presentationTime: pts)
        }
    }

    private func startCameraCaptureIfAuthorized() {
        #if os(iOS)
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { return }
        lock.lock()
        if let existing = captureSession {
            lock.unlock()
            captureQueue.async {
                if !existing.isRunning {
                    existing.startRunning()
                }
            }
            return
        }
        lock.unlock()

        captureQueue.async { [weak self] in
            guard let self else { return }
            self.lock.lock()
            guard self.engine != nil, self.activeVideo, self.captureSession == nil else {
                self.lock.unlock()
                return
            }
            self.lock.unlock()

            let session = AVCaptureSession()
            session.beginConfiguration()
            if session.canSetSessionPreset(.vga640x480) {
                session.sessionPreset = .vga640x480
            } else if session.canSetSessionPreset(.low) {
                session.sessionPreset = .low
            }
            if #available(iOS 16.0, *), session.isMultitaskingCameraAccessSupported {
                session.isMultitaskingCameraAccessEnabled = true
            }
            let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
                ?? AVCaptureDevice.default(for: .video)
            guard let device, let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
                session.commitConfiguration()
                return
            }
            session.addInput(input)

            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.videoSettings = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
            ]
            let delegate = CameraCaptureDelegate(owner: self)
            output.setSampleBufferDelegate(delegate, queue: self.captureQueue)
            guard session.canAddOutput(output) else {
                session.commitConfiguration()
                return
            }
            session.addOutput(output)
            if let conn = output.connection(with: .video), conn.isVideoMirroringSupported {
                conn.isVideoMirrored = true
            }
            session.commitConfiguration()

            self.lock.lock()
            guard self.engine != nil, self.activeVideo else {
                self.lock.unlock()
                return
            }
            self.captureSession = session
            self.captureDelegate = delegate
            self.lock.unlock()

            session.startRunning()
        }
        #endif
    }

    private func stopCameraCapture() {
        lock.lock()
        let session = captureSession
        captureSession = nil
        captureDelegate = nil
        lock.unlock()
        guard let session else { return }
        captureQueue.async {
            if session.isRunning {
                session.stopRunning()
            }
        }
    }

    private func pumpVideoDecode() {
        lock.lock()
        let eng = engine
        lock.unlock()
        guard let frame = eng?.popEncodedVideo(), frame.codec == .h264 else { return }

        let nals = splitAnnexB(frame.payload)
        var avccData = Data()
        for nal in nals {
            guard let first = nal.first else { continue }
            let nalType = first & 0x1F
            if nalType == 7 {
                cachedSps = nal
            } else if nalType == 8 {
                cachedPps = nal
            } else {
                var lenBE = CFSwapInt32HostToBig(UInt32(nal.count))
                withUnsafeBytes(of: &lenBE) { avccData.append(contentsOf: $0) }
                avccData.append(nal)
            }
        }
        if let sps = cachedSps, let pps = cachedPps, formatDescription == nil {
            sps.withUnsafeBytes { spsBuf in
                pps.withUnsafeBytes { ppsBuf in
                    guard let spsBase = spsBuf.bindMemory(to: UInt8.self).baseAddress,
                          let ppsBase = ppsBuf.bindMemory(to: UInt8.self).baseAddress else { return }
                    let ptrs = [spsBase, ppsBase]
                    let sizes = [sps.count, pps.count]
                    var fmt: CMVideoFormatDescription?
                    if CMVideoFormatDescriptionCreateFromH264ParameterSets(
                        allocator: nil,
                        parameterSetCount: 2,
                        parameterSetPointers: ptrs,
                        parameterSetSizes: sizes,
                        nalUnitHeaderLength: 4,
                        formatDescriptionOut: &fmt
                    ) == noErr {
                        formatDescription = fmt
                    }
                }
            }
        }
        guard !avccData.isEmpty, let fmt = formatDescription else { return }
        if decompressionSession == nil {
            var sess: VTDecompressionSession?
            let attrs: [CFString: Any] = [
                kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA
            ]
            var cb = VTDecompressionOutputCallbackRecord(
                decompressionOutputCallback: { refcon, _, status, _, imageBuffer, _, _ in
                    guard status == noErr, let refcon, let imageBuffer else { return }
                    let ctrl = Unmanaged<NhRtcMediaController>.fromOpaque(refcon).takeUnretainedValue()
                    ctrl.onRemoteDecodedFrame?(imageBuffer)
                },
                decompressionOutputRefCon: Unmanaged.passUnretained(self).toOpaque()
            )
            if VTDecompressionSessionCreate(
                allocator: nil,
                formatDescription: fmt,
                decoderSpecification: nil,
                imageBufferAttributes: attrs as CFDictionary,
                outputCallback: &cb,
                decompressionSessionOut: &sess
            ) == noErr {
                decompressionSession = sess
            }
        }
        guard let sess = decompressionSession else { return }

        var blockBuf: CMBlockBuffer?
        let count = avccData.count
        guard CMBlockBufferCreateWithMemoryBlock(
            allocator: nil,
            memoryBlock: nil,
            blockLength: count,
            blockAllocator: nil,
            customBlockSource: nil,
            offsetToData: 0,
            dataLength: count,
            flags: 0,
            blockBufferOut: &blockBuf
        ) == noErr, let blockBuf else { return }

        avccData.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            CMBlockBufferReplaceDataBytes(with: base, blockBuffer: blockBuf, offsetIntoDestination: 0, dataLength: count)
        }
        var sampleBuf: CMSampleBuffer?
        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: 15),
            presentationTimeStamp: CMTime(value: CMTimeValue(frame.timestamp90khz), timescale: 90_000),
            decodeTimeStamp: .invalid
        )
        var size = count
        guard CMSampleBufferCreateReady(
            allocator: nil,
            dataBuffer: blockBuf,
            formatDescription: fmt,
            sampleCount: 1,
            sampleTimingEntryCount: 1,
            sampleTimingArray: &timing,
            sampleSizeEntryCount: 1,
            sampleSizeArray: &size,
            sampleBufferOut: &sampleBuf
        ) == noErr, let sampleBuf else { return }

        VTDecompressionSessionDecodeFrame(sess, sampleBuffer: sampleBuf, flags: [._EnableAsynchronousDecompression], frameRefcon: nil, infoFlagsOut: nil)
    }

    private func splitAnnexB(_ data: Data) -> [Data] {
        var starts: [(Int, Int)] = []
        let bytes = [UInt8](data)
        var i = 0
        while i + 3 <= bytes.count {
            if i + 4 <= bytes.count && bytes[i] == 0 && bytes[i + 1] == 0 && bytes[i + 2] == 0 && bytes[i + 3] == 1 {
                starts.append((i, 4))
                i += 4
            } else if bytes[i] == 0 && bytes[i + 1] == 0 && bytes[i + 2] == 1 {
                starts.append((i, 3))
                i += 3
            } else {
                i += 1
            }
        }
        guard !starts.isEmpty else { return data.isEmpty ? [] : [data] }
        var out: [Data] = []
        for idx in 0..<starts.count {
            let start = starts[idx].0 + starts[idx].1
            let end = idx + 1 < starts.count ? starts[idx + 1].0 : bytes.count
            if start < end {
                out.append(Data(bytes[start..<end]))
            }
        }
        return out
    }

    private func stopVideoToolbox() {
        lock.lock()
        let vTimer = videoDecodeTimer
        videoDecodeTimer = nil
        lock.unlock()
        vTimer?.cancel()
        if let comp = compressionSession {
            VTCompressionSessionInvalidate(comp)
            compressionSession = nil
        }
        if let decomp = decompressionSession {
            VTDecompressionSessionInvalidate(decomp)
            decompressionSession = nil
        }
        formatDescription = nil
        cachedSps = nil
        cachedPps = nil
    }
}
