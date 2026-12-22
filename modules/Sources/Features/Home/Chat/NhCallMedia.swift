//
//  NhCallMedia.swift
//  Home
//
//  What the chat reducer needs from a running call, without the engine behind it.
//

import ComposableArchitecture
import Foundation

/// What a running call reports to the chat screen.
public enum NhCallEvent: Equatable, Sendable {
    /// The engine took the call. An incoming one may ring now.
    case ready
    /// The call could not be set up or answered.
    case failed
    /// Frames for the peer, to send over their encrypted DM in this order.
    case signals([String])
    case media(NhCallMedia)
    /// The engine ended the call by itself.
    case ended(NhCallEndReason)
}

public struct NhCallMedia: Equatable, Sendable {
    public var linked = false
    /// Six digits both people compare by voice.
    public var sasCode: String?
    public var peerMuted = false
    public var peerCameraOn = false

    public init(linked: Bool = false, sasCode: String? = nil, peerMuted: Bool = false, peerCameraOn: Bool = false) {
        self.linked = linked
        self.sasCode = sasCode
        self.peerMuted = peerMuted
        self.peerCameraOn = peerCameraOn
    }
}

public enum NhCallEndReason: Equatable, Sendable {
    case hungUp
    case rejected
    case connectionLost
    /// The safety code could not be trusted: somebody tampered with the call.
    case verificationFailed
}

/// The call engine with its microphone, speaker and camera. Every call returns at once; the work
/// happens in order in the background, and the event stream ends when the call does.
public struct NhCallMediaClient: Sendable {
    public var startOutgoing: @Sendable (_ callId: String, _ video: Bool, _ iceConfig: NhCallIceConfig) -> AsyncStream<NhCallEvent>
    public var receiveOffer: @Sendable (_ callId: String, _ offer: String, _ iceConfig: NhCallIceConfig) -> AsyncStream<NhCallEvent>
    public var accept: @Sendable (_ video: Bool) -> Void
    public var applyAnswer: @Sendable (_ answer: String, _ video: Bool) -> Void
    public var applySignal: @Sendable (_ wire: String) -> Void
    public var setMuted: @Sendable (Bool) -> Void
    public var setCameraOn: @Sendable (Bool) -> Void
    /// Our addresses may have changed.
    public var regatherIce: @Sendable () -> Void
    /// Hangs up or declines. `sayGoodbye` also sends the peer a frame about it.
    public var stop: @Sendable (_ sayGoodbye: Bool) -> Void

    public init(
        startOutgoing: @escaping @Sendable (String, Bool, NhCallIceConfig) -> AsyncStream<NhCallEvent>,
        receiveOffer: @escaping @Sendable (String, String, NhCallIceConfig) -> AsyncStream<NhCallEvent>,
        accept: @escaping @Sendable (Bool) -> Void = { _ in },
        applyAnswer: @escaping @Sendable (String, Bool) -> Void = { _, _ in },
        applySignal: @escaping @Sendable (String) -> Void = { _ in },
        setMuted: @escaping @Sendable (Bool) -> Void = { _ in },
        setCameraOn: @escaping @Sendable (Bool) -> Void = { _ in },
        regatherIce: @escaping @Sendable () -> Void = {},
        stop: @escaping @Sendable (Bool) -> Void = { _ in }
    ) {
        self.startOutgoing = startOutgoing
        self.receiveOffer = receiveOffer
        self.accept = accept
        self.applyAnswer = applyAnswer
        self.applySignal = applySignal
        self.setMuted = setMuted
        self.setCameraOn = setCameraOn
        self.regatherIce = regatherIce
        self.stop = stop
    }
}

extension NhCallMediaClient: DependencyKey {
    public static let liveValue = NhCallMediaClient(controller: .shared)
    public static let testValue = liveValue

    init(controller: NhRtcMediaController) {
        self.init(
            startOutgoing: { controller.startOutgoing(callId: $0, video: $1, iceConfig: $2) },
            receiveOffer: { controller.receiveOffer(callId: $0, offer: $1, iceConfig: $2) },
            accept: { controller.accept(video: $0) },
            applyAnswer: { controller.applyAnswer($0, video: $1) },
            applySignal: { controller.applySignal($0) },
            setMuted: { controller.setMuted($0) },
            setCameraOn: { controller.setCameraOn($0) },
            regatherIce: { controller.regatherIce() },
            stop: { controller.stop(sayGoodbye: $0) }
        )
    }
}

public extension DependencyValues {
    var callMedia: NhCallMediaClient {
        get { self[NhCallMediaClient.self] }
        set { self[NhCallMediaClient.self] = newValue }
    }
}
