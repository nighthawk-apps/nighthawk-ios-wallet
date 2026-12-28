//
//  NhRtcMediaController.swift
//  Home
//
//  Connects the native call engine to the microphone, the speaker, the camera and the screen.
//

import AVFoundation
import BlackhawkRtc
import Foundation
import UIKit

public final class NhRtcMediaController: @unchecked Sendable {
    public static let shared = NhRtcMediaController()

    /// Everything that belongs to one call and goes away with it.
    private final class ActiveCall {
        let callId: String
        let engine: CallEngine
        let events: AsyncStream<NhCallEvent>.Continuation
        var cameraOn = true
        var media = NhCallMedia()
        var statusTimer: DispatchSourceTimer?
        var audio: NhCallAudio?
        var video: NhCallVideo?

        init(callId: String, engine: CallEngine, events: AsyncStream<NhCallEvent>.Continuation) {
            self.callId = callId
            self.engine = engine
            self.events = events
        }
    }

    private static let statusInterval = DispatchTimeInterval.milliseconds(100)

    /// Everything that touches the engine runs here, one at a time and in order: starting an engine
    /// looks up the TURN server's name, and a hangup must not overtake the start it follows.
    private let queue = DispatchQueue(label: "com.nighthawkapps.rtc.call", qos: .userInitiated)
    private var active: ActiveCall?
    /// False in tests that connect two calls on a machine without a microphone or camera.
    private let usesDevices: Bool

    /// Guards the values below, which other threads read.
    private let lock = NSLock()
    private var liveCallId: String?
    private var previewSession: AVCaptureSession?
    private var remotePictureHandler: (@Sendable (NhRemotePicture) -> Void)?

    @MainActor private var backgroundTask: UIBackgroundTaskIdentifier = .invalid

    init(usesDevices: Bool = true) {
        self.usesDevices = usesDevices
    }

    /// True from the moment a call is placed or offered until it ends.
    public var hasActiveCall: Bool {
        lock.withLock { liveCallId != nil }
    }

    /// The running camera, for the preview of our own picture.
    public var localCaptureSession: AVCaptureSession? {
        lock.withLock { previewSession }
    }

    /// Receives every decoded picture of the peer, on a background thread.
    public var onRemotePicture: (@Sendable (NhRemotePicture) -> Void)? {
        get { lock.withLock { remotePictureHandler } }
        set { lock.withLock { remotePictureHandler = newValue } }
    }

    public func startOutgoing(callId: String, video: Bool, iceConfig: NhCallIceConfig) -> AsyncStream<NhCallEvent> {
        begin(callId: callId, iceConfig: iceConfig) { try $0.startOutgoing(callId: callId, video: video) }
    }

    public func receiveOffer(callId: String, offer: String, iceConfig: NhCallIceConfig) -> AsyncStream<NhCallEvent> {
        begin(callId: callId, iceConfig: iceConfig) { try $0.applySignal(wire: offer) }
    }

    public func accept(video: Bool) {
        goLive(video: video) { try $0.acceptIncoming(video: video) }
    }

    public func applyAnswer(_ wire: String, video: Bool) {
        goLive(video: video) { try $0.applySignal(wire: wire) }
    }

    public func applySignal(_ wire: String) {
        onCall { try? $0.engine.applySignal(wire: wire) }
    }

    public func setMuted(_ muted: Bool) {
        onCall { $0.engine.setMuted(muted: muted) }
    }

    public func setCameraOn(_ isOn: Bool) {
        onCall { call in
            call.cameraOn = isOn
            call.engine.setCameraOn(on: isOn)
            call.video?.setCameraOn(isOn)
        }
    }

    public func regatherIce() {
        onCall { $0.engine.regatherIce() }
    }

    public func stop(sayGoodbye: Bool = false) {
        lock.withLock { liveCallId = nil }
        queue.async { [self] in
            if let call = active {
                close(call, sayGoodbye: sayGoodbye)
            }
            DarkircDaemonManager.shared.callDidEnd()
        }
    }

    // MARK: - On the call queue

    private func onCall(_ action: @escaping @Sendable (ActiveCall) -> Void) {
        queue.async { [self] in
            if let call = active {
                action(call)
            }
        }
    }

    private func begin(
        callId: String,
        iceConfig: NhCallIceConfig,
        start: @escaping @Sendable (CallEngine) throws -> Void
    ) -> AsyncStream<NhCallEvent> {
        stop()
        lock.withLock { liveCallId = callId }
        let (stream, events) = AsyncStream<NhCallEvent>.makeStream()
        queue.async { [self] in
            guard isLive(callId) else {
                events.finish()
                return
            }
            do {
                let engine = try Self.makeEngine(iceConfig)
                // Resolving the TURN server took a while. The call can be over by now.
                guard isLive(callId) else {
                    events.finish()
                    return
                }
                try start(engine)
                let call = ActiveCall(callId: callId, engine: engine, events: events)
                active = call
                events.yield(.ready)
                watch(call)
            } catch {
                forget(callId)
                events.yield(.failed)
                events.finish()
            }
        }
        return stream
    }

    private func goLive(video: Bool, connect: @escaping @Sendable (CallEngine) throws -> Void) {
        onCall { [self] call in
            do {
                try connect(call.engine)
            } catch {
                call.events.yield(.failed)
                return
            }
            guard usesDevices else { return }
            beginBackgroundTask()
            let engine = call.engine
            let audio = NhCallAudio(push: { try? engine.pushAudio(pcm: $0) }, pull: { engine.pullAudio() })
            call.audio = audio
            audio.start()
            guard video else { return }
            let camera = NhCallVideo(
                push: { try? engine.pushVideo(frame: $0) },
                pop: { engine.popVideo() },
                show: { [weak self] in self?.onRemotePicture?($0) },
                preview: { [weak self] in self?.setPreview($0, callId: call.callId) }
            )
            call.video = camera
            camera.start(cameraOn: call.cameraOn)
        }
    }

    private func watch(_ call: ActiveCall) {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: Self.statusInterval)
        timer.setEventHandler { [weak self, weak call] in
            guard let self, let call, active === call else { return }
            report(call)
        }
        call.statusTimer = timer
        timer.resume()
    }

    /// Passes on what the engine reports.
    private func report(_ call: ActiveCall) {
        let status = call.engine.poll()
        if !status.outgoingSignals.isEmpty {
            call.events.yield(.signals(status.outgoingSignals))
        }
        if status.state == .ended {
            call.events.yield(.ended(NhCallEndReason(status.endReason)))
            forget(call.callId)
            close(call, sayGoodbye: false)
            DarkircDaemonManager.shared.callDidEnd()
            return
        }
        call.video?.tuneEncoder(bitrate: Int(status.videoBitrateBps), keyframeWanted: status.keyframeWanted)
        let media = NhCallMedia(
            linked: status.mediaLinked,
            sasCode: status.sasCode,
            peerMuted: status.peerMuted,
            peerCameraOn: status.peerCameraOn
        )
        if media != call.media {
            call.media = media
            call.events.yield(.media(media))
        }
    }

    private func close(_ call: ActiveCall, sayGoodbye: Bool) {
        active = nil
        call.statusTimer?.cancel()
        call.audio?.stop()
        call.video?.stop()
        let goodbye = call.engine.end()
        if sayGoodbye, let goodbye {
            call.events.yield(.signals([goodbye]))
        }
        call.events.finish()
        endBackgroundTask()
    }

    /// Only the call that ended: the user may already have started the next one.
    private func isLive(_ callId: String) -> Bool {
        lock.withLock { liveCallId == callId }
    }

    private func forget(_ callId: String) {
        lock.withLock {
            if liveCallId == callId {
                liveCallId = nil
            }
        }
    }

    private func setPreview(_ session: AVCaptureSession?, callId: String) {
        lock.withLock {
            if session == nil || liveCallId == callId {
                previewSession = session
            }
        }
    }

    /// Resolves the TURN server's name, so it can take seconds.
    static func makeEngine(_ iceConfig: NhCallIceConfig) throws -> CallEngine {
        guard !iceConfig.hasUnsupportedRemoteRelaySocks else {
            throw RtcEngineError.ConfigError(message: "the relay's SOCKS proxy must be on this device")
        }
        let proxyAuth = NhRtcProxyAuth.forRelay(
            port: iceConfig.relaySocksPort,
            inProcessProxy: iceConfig.relaySocksUseInProcessAuth
        )
        return try CallEngine(config: RtcEngineConfig(
            icePolicy: iceConfig.requiresTurnRelay ? .turnRelayOnly : .allowDirectWithWarning,
            iceServers: iceConfig.preferredIceServers(),
            disableDirectConnection: iceConfig.disableDirectConnection,
            turnCredentials: nil,
            relaySocksPort: iceConfig.relaySocksPort,
            relaySocksUsername: proxyAuth?.username,
            relaySocksPassword: proxyAuth?.password
        ))
    }

    // MARK: - Background time

    private func beginBackgroundTask() {
        Task { @MainActor in
            guard hasActiveCall, backgroundTask == .invalid else { return }
            backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "nighthawk.call") { [weak self] in
                MainActor.assumeIsolated { self?.endBackgroundTaskOnMain() }
            }
        }
    }

    private func endBackgroundTask() {
        Task { @MainActor in
            // A new call may have started meanwhile and still needs it.
            if !hasActiveCall {
                endBackgroundTaskOnMain()
            }
        }
    }

    @MainActor
    private func endBackgroundTaskOnMain() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }
}

private extension NhCallEndReason {
    init(_ reason: RtcCallEndReason?) {
        switch reason {
        case .local, .peerHungUp: self = .hungUp
        case .peerRejected: self = .rejected
        case .connectionLost, nil: self = .connectionLost
        case .verificationFailed: self = .verificationFailed
        }
    }
}
