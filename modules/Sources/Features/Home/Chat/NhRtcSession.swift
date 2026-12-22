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
    // MARK: - Private Setup & Poll Loop

    func createEngine(video: Bool, iceConfig: NhCallIceConfig) -> CallEngine? {
        guard !iceConfig.hasUnsupportedRemoteRelaySocks else { return nil }
        let policy: RtcEngineIcePolicy = iceConfig.requiresTurnRelay
            ? .turnRelayOnly
            : .allowDirectWithWarning
        let proxyAuth = NhRtcProxyAuth.forRelay(
            port: iceConfig.relaySocksPort,
            inProcessProxy: iceConfig.relaySocksUseInProcessAuth
        )
        let cfg = RtcEngineConfig(
            video: video,
            icePolicy: policy,
            iceServers: iceConfig.preferredIceServers(),
            disableDirectConnection: iceConfig.disableDirectConnection,
            turnCredentials: nil,
            relaySocksPort: iceConfig.relaySocksPort,
            relaySocksUsername: proxyAuth?.username,
            relaySocksPassword: proxyAuth?.password
        )
        return try? CallEngine(config: cfg)
    }

    func installEngine(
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
        engineBox.store(eng)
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

    func tickPoll() {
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
}
