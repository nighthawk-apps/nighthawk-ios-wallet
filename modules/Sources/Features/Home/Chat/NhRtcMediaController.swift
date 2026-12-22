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

/// Retained for the life of the controller. VideoToolbox callbacks hold this box, never a
/// raw `CallEngine`, and read the engine weakly so `stop()` cannot leave a dangling pointer.
final class RtcEngineBox: @unchecked Sendable {
    private let gate = NSLock()
    private weak var engine: CallEngine?

    func current() -> CallEngine? {
        gate.lock()
        defer { gate.unlock() }
        return engine
    }

    func store(_ engine: CallEngine?) {
        gate.lock()
        self.engine = engine
        gate.unlock()
    }
}

final class RtcDecodeOwnerBox: @unchecked Sendable {
    weak var owner: NhRtcMediaController?
}

public final class NhRtcMediaController: @unchecked Sendable {
    public static let shared = NhRtcMediaController()

    let lock = NSLock()
    var engine: CallEngine?
    var activeCallId: String = ""
    var activeVideo: Bool = false
    var mediaPumpsStarted: Bool = false
    #if os(iOS)
    var callBackgroundTask: UIBackgroundTaskIdentifier = .invalid
    var wantsBackgroundTask = false
    #endif
    var pollTimer: DispatchSourceTimer?
    var pollContinuation: AsyncStream<NhRtcPollUpdate>.Continuation?

    var audioEngine: AVAudioEngine?
    var playerNode: AVAudioPlayerNode?
    var audioPlaybackTimer: DispatchSourceTimer?
    var pcmRingBuffer: [Int16] = []

    static let captureQueueToken = DispatchSpecificKey<Void>()
    static let videoDecodeQueueToken = DispatchSpecificKey<Void>()
    static let audioPlaybackQueueToken = DispatchSpecificKey<Void>()
    let engineBox = RtcEngineBox()
    let decodeOwnerBox = RtcDecodeOwnerBox()
    var compressionSession: VTCompressionSession?
    var decompressionSession: VTDecompressionSession?
    var formatDescription: CMVideoFormatDescription?
    var cachedSps: Data?
    var cachedPps: Data?
    var videoDecodeTimer: DispatchSourceTimer?
    var captureSession: AVCaptureSession?
    var cameraOutputOwner: CameraCaptureDelegate?
    let captureQueue: DispatchQueue = {
        let queue = DispatchQueue(label: "com.nighthawkapps.rtc.camera", qos: .userInitiated)
        queue.setSpecific(key: NhRtcMediaController.captureQueueToken, value: ())
        return queue
    }()
    let videoDecodeQueue: DispatchQueue = {
        let queue = DispatchQueue(label: "com.nighthawkapps.rtc.videodecode", qos: .userInitiated)
        queue.setSpecific(key: NhRtcMediaController.videoDecodeQueueToken, value: ())
        return queue
    }()
    let audioPlaybackQueue: DispatchQueue = {
        let queue = DispatchQueue(label: "com.nighthawkapps.rtc.audioplayback", qos: .userInteractive)
        queue.setSpecific(key: NhRtcMediaController.audioPlaybackQueueToken, value: ())
        return queue
    }()
    var audioInterruptionObserver: NSObjectProtocol?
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

    private init() {
        decodeOwnerBox.owner = self
    }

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
            let fingerprint = eng.localDtlsFingerprintHex()
            let ufrag = eng.localIceUfrag()
            let stream = installEngine(eng, callId: callId, video: video)
            return (
                NhRtcStartResult(offerWire: wire, localUfrag: ufrag, localDtlsFpHex: fingerprint),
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
            let fingerprint = eng.localDtlsFingerprintHex()
            let ufrag = eng.localIceUfrag()
            startMediaPumpsIfNeeded(withVideo: useVideo)
            return NhRtcAnswerResult(answerWire: answerWire, localUfrag: ufrag, localDtlsFpHex: fingerprint)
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
        lock.lock()
        let session = compressionSession
        lock.unlock()
        guard let session else { return }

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
        let retainedEngine = engine
        let endWire = emitEndSignal ? retainedEngine?.end(nowUnixS: nowS) : nil
        pollTimer?.cancel()
        pollTimer = nil
        pollContinuation?.finish()
        pollContinuation = nil
        activeCallId = ""
        activeVideo = false
        mediaPumpsStarted = false
        lock.unlock()

        // Camera and VideoToolbox finish while the engine is still alive.
        stopCameraCapture()
        stopAudioEngine()
        stopVideoToolbox()

        lock.lock()
        engine = nil
        lock.unlock()
        engineBox.store(nil)
        _ = retainedEngine
        #if os(iOS)
        endCallBackgroundTask()
        #endif
        DarkircDaemonManager.shared.callDidEnd()
        return endWire
    }

    final class CameraCaptureDelegate: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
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
}
