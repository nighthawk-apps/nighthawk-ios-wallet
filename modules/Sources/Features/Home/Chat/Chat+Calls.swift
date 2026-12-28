//
//  Chat+Calls.swift
//  Home
//
//  Placing, answering and ending 1:1 calls, and sending their frames over the encrypted DM.
//

import ComposableArchitecture
import Generated
import DarkfiCore
import Foundation
import Models
import SubsonicClient
import UIKit

extension Chat {
    func appendDmSystemMessage(_ content: String, contactId: String?, peerLabel: String, state: inout State) {
        let resolvedContactId = contactId
            ?? state.dmContacts.first(where: {
                $0.contactLabel.caseInsensitiveCompare(peerLabel) == .orderedSame
            })?.id
        let sysMsg = State.Message(
            id: "system-\(UUID().uuidString)",
            sender: "System",
            content: content,
            channel: peerLabel,
            timestamp: Date(),
            isOutgoing: false
        )
        if let resolvedContactId {
            state.dmMessages[resolvedContactId, default: []].append(sysMsg)
            if state.selectedTab == .direct && state.selectedDmContact?.id == resolvedContactId {
                state.messages.append(sysMsg)
            }
        } else {
            state.channelMessages[peerLabel, default: []].append(sysMsg)
            if state.selectedTab == .direct && state.selectedDmContact?.contactLabel == peerLabel {
                state.messages.append(sysMsg)
            }
        }
    }

    func enqueuePendingCallSignal(peer: String, wire: String, state: inout State) {
        let trimmedPeer = peer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPeer.isEmpty, let frame = currentCallFrame(wire),
              !state.pendingCallSignals.contains(where: { $0.peer == trimmedPeer && $0.wire == wire }) else {
            return
        }
        if state.pendingCallSignals.count >= Self.maxPendingCallSignals {
            // Rather lose a candidate than the hangup of an earlier call.
            let oldest = state.pendingCallSignals.firstIndex { !$0.isTerminal } ?? 0
            state.pendingCallSignals.remove(at: oldest)
        }
        state.pendingCallSignals.append(
            State.PendingCallSignal(
                peer: trimmedPeer,
                wire: wire,
                callId: frame.callId,
                isTerminal: frame.kind == .hangup || frame.kind == .reject
            )
        )
    }

    private static let maxPendingCallSignals = 32

    func currentCallFrame(_ wire: String) -> NhCallFrame? {
        NhCallSignal.decode(wire, nowUnixS: UInt64(Date().timeIntervalSince1970))
    }

    func dispatchCallSignals(peer: String, wires: [String], state: inout State) -> Effect<Action> {
        guard !wires.isEmpty else { return .none }
        guard state.connectionState.isConnected else {
            for wire in wires {
                enqueuePendingCallSignal(peer: peer, wire: wire, state: &state)
            }
            if isInCall(state) {
                state.diagnosticDetail = L10n.Nighthawk.Calls.reconnecting
            }
            return .none
        }
        return sendCallSignalsEffect(peer: peer, contact: callContact(peer, state: state), nick: state.nickname, wires: wires)
    }

    /// Sends `wires` after everything handed over before them.
    func sendCallSignalsEffect(peer: String, contact: DmContact?, nick: String, wires: [String]) -> Effect<Action> {
        guard !wires.isEmpty else { return .none }
        let runtime = darkircRuntime
        let delivery = CallSignalLine.shared.enqueue {
            for (index, wire) in wires.enumerated() {
                do {
                    try await Self.sendCallSignal(wire, peer: peer, contact: contact, nick: nick)
                } catch {
                    let isOffline = runtime.status() != "running" || runtime.connectionPhase() != "connected"
                    return isOffline ? .offline(unsent: Array(wires[index...])) : .refused
                }
            }
            return .sent
        }
        return .run { send in
            switch await delivery.value {
            case .sent:
                break
            case let .offline(unsent):
                for wire in unsent {
                    await send(.queueCallSignal(peer: peer, wire: wire))
                }
            case .refused:
                await send(.ircBridgeError(L10n.Nighthawk.Calls.unreachable))
            }
        }
    }

    private static func sendCallSignal(_ wire: String, peer: String, contact: DmContact?, nick: String) async throws {
        do {
            _ = try sendChatMessage(channel: peer, nick: nick, message: wire)
        } catch {
            // The daemon may have restarted without this contact.
            var known = contact
            if known == nil {
                known = await DarkircCryptoStore.shared.findContact(byLabel: peer)
            }
            guard let known,
                  let secret = Base58.decode(known.mySecretB58), secret.count == 32,
                  let publicKey = Base58.decode(known.theirPublicB58), publicKey.count == 32 else {
                throw error
            }
            try registerDmContact(
                nick: known.contactLabel,
                mySecret: secret,
                theirPublic: publicKey,
                theirPqPublic: try NighthawkIdentityBridge.pqKeyBytes(known.pqPublicB64)
            )
            _ = try sendChatMessage(channel: known.contactLabel, nick: nick, message: wire)
        }
    }

    /// Runs until the call is over and its last frame is handed over, so it needs no cancelling.
    func callEventsEffect(peer: String, callId: String, events: AsyncStream<NhCallEvent>) -> Effect<Action> {
        .run { send in
            for await event in events {
                if case let .signals(wires) = event {
                    await send(.sendCallSignalWires(peer: peer, wires: wires))
                } else {
                    await send(.callEvent(callId: callId, event))
                }
            }
        }
    }

    func isInCall(_ state: State) -> Bool {
        state.callPhase != nil && state.callPhase != .ended
    }

    func callContact(_ peer: String, state: State) -> DmContact? {
        state.dmContacts.first { $0.contactLabel.caseInsensitiveCompare(peer) == .orderedSame }
    }

    private static func terminatedKey(peer: String, callId: String) -> String {
        "\(peer.lowercased())|\(callId)"
    }

    func rememberTerminatedCall(peer: String, callId: String, state: inout State) {
        state.terminatedCallIds.insert(Self.terminatedKey(peer: peer, callId: callId), maxCount: State.maxTerminatedCallIds)
    }

    func isTerminatedCall(peer: String, callId: String, state: State) -> Bool {
        state.terminatedCallIds.contains(Self.terminatedKey(peer: peer, callId: callId))
    }

    /// The settings of a new call, or nil when they name a SOCKS proxy the call engine cannot use.
    func callIceConfig(_ state: State) -> NhCallIceConfig? {
        let torHost = userStoredPreferences.torSocksHost()
        let disableDirectConnection = userStoredPreferences.disableDirectConnection()
        let relay = NhCallIceConfig.resolveRelaySocks(
            network: state.privacyNetwork,
            torPort: UInt16(userStoredPreferences.torSocksPort() ?? "") ?? 9050,
            torHost: torHost,
            useEmbeddedTor: userStoredPreferences.useEmbeddedTor(),
            disableDirectConnection: disableDirectConnection
        )
        var relayPort: UInt16?
        var inProcessAuth = true
        switch relay {
        case .direct:
            break
        case let .loopback(port, auth):
            relayPort = port
            inProcessAuth = auth
        case .unsupportedRemoteHost:
            return nil
        }
        return NhCallIceConfig.current(
            disableDirectConnection: disableDirectConnection,
            relaySocksPort: relayPort,
            relaySocksUseInProcessAuth: inProcessAuth,
            relaySocksHost: torHost
        )
    }

    /// Why a call with these settings could not be set up.
    func callSetupProblem(policySummary: String) -> String {
        policySummary == NhCallIceConfig.relayMissingSummary ? policySummary : L10n.Nighthawk.Calls.secureSetupFailed
    }

    /// Replaces every trace of an earlier call. The caller sets `callIcePolicySummary`.
    func beginCall(_ phase: State.CallPhase, peer: String, callId: String, video: Bool, state: inout State) {
        state.callPhase = phase
        state.callPeer = peer
        state.callId = callId
        state.callVideo = video
        state.callVideoEnabled = video
        state.callPeerRinging = false
        state.callMuted = false
        applyCallMedia(NhCallMedia(), state: &state)
    }

    func placeCall(video: Bool, state: inout State) -> Effect<Action> {
        guard let contact = state.selectedDmContact, !isInCall(state) else { return .none }
        let peer = contact.contactLabel
        guard state.connectionState.isConnected else {
            state.diagnosticDetail = L10n.Nighthawk.Calls.chatOffline
            return .none
        }
        guard let iceConfig = callIceConfig(state) else {
            state.diagnosticDetail = NhCallIceConfig.unsupportedRemoteSocksError
            return .none
        }
        let callId = String(format: "%016llx", UInt64.random(in: .min ... .max))
        state.incomingOffer = nil
        beginCall(.outgoing, peer: peer, callId: callId, video: video, state: &state)
        state.callIcePolicySummary = iceConfig.policySummary()
        appendDmSystemMessage(
            video ? L10n.Nighthawk.Calls.outgoingVideo : L10n.Nighthawk.Calls.outgoingAudio,
            contactId: contact.id,
            peerLabel: peer,
            state: &state
        )
        return callEventsEffect(peer: peer, callId: callId, events: callMedia.startOutgoing(callId, video, iceConfig))
    }

    /// Matches the offer frame TTL window: an older queued Answer belongs to a stale call.
    static let pendingNotificationAnswerTtl: TimeInterval = 45

    func answerCall(withVideo: Bool? = nil, state: inout State) -> Effect<Action> {
        guard state.callPhase == .incoming, let peer = state.callPeer,
              !ChatNotificationPolicy.appLocked() else { return .none }
        let video = state.callVideo && (withVideo ?? true)
        // Stop the ringer before the call takes over the audio session.
        stopCallFeedback()
        state.callPhase = .active
        // Audio-only answer of a video offer: the call is audio now (hides strip / cam toggle).
        state.callVideo = video
        state.callVideoEnabled = video
        callMedia.accept(video)
        appendDmSystemMessage(
            video ? L10n.Nighthawk.Calls.acceptedVideo : L10n.Nighthawk.Calls.acceptedAudio,
            contactId: nil,
            peerLabel: peer,
            state: &state
        )
        return .none
    }

    func endCall(state: inout State) -> Effect<Action> {
        hangUp(
            logLabel: state.callPhase == .incoming ? L10n.Nighthawk.Calls.declined : L10n.Nighthawk.Calls.ended,
            state: &state
        )
        return .none
    }

    /// Unanswered incoming ring: stop the ringer, reject to the caller, log a missed call.
    static let incomingRingTimeoutSeconds = 45

    func handleIncomingRingTimeout(callId: String, state: inout State) -> Effect<Action> {
        guard state.callPhase == .incoming, state.callId == callId else { return .none }
        hangUp(logLabel: L10n.Nighthawk.Calls.missed, state: &state)
        return .none
    }

    // MARK: - Reports from the engine

    func handleCallEvent(_ event: NhCallEvent, callId: String, state: inout State) -> Effect<Action> {
        if let offer = state.incomingOffer, offer.callId == callId {
            return handleOfferEvent(event, offer: offer, state: &state)
        }
        guard isInCall(state), state.callId == callId else { return .none }
        switch event {
        case .ready, .signals:
            break
        case .failed:
            let problem = callSetupProblem(policySummary: state.callIcePolicySummary)
            state.diagnosticDetail = problem
            hangUp(logLabel: problem, state: &state)
        case let .media(media):
            if media.linked {
                stopCallFeedback()
            }
            applyCallMedia(media, state: &state)
        case let .ended(reason):
            callEnded(logLabel: Self.label(for: reason), state: &state)
        }
        return .none
    }

    private func applyCallMedia(_ media: NhCallMedia, state: inout State) {
        state.callMediaLinked = media.linked
        state.callSasCode = media.sasCode
        state.callPeerMuted = media.peerMuted
        state.callPeerCameraOn = media.peerCameraOn
    }

    private static func label(for reason: NhCallEndReason) -> String {
        switch reason {
        case .hungUp: return L10n.Nighthawk.Calls.ended
        case .rejected: return L10n.Nighthawk.Calls.declined
        case .connectionLost: return L10n.Nighthawk.Calls.connectionLost
        case .verificationFailed: return L10n.Nighthawk.Calls.tampered
        }
    }

    private func hangUp(logLabel: String, state: inout State) {
        callMedia.stop(true)
        callEnded(logLabel: logLabel, state: &state)
    }

    /// Shows that the call is over. The engine must be stopped already.
    func callEnded(logLabel: String, state: inout State) {
        stopCallFeedback()
        guard isInCall(state), let peer = state.callPeer else { return }
        rememberTerminatedCall(peer: peer, callId: state.callId, state: &state)
        state.callPhase = .ended
        state.callPeerRinging = false
        applyCallMedia(NhCallMedia(), state: &state)
        appendDmSystemMessage(logLabel, contactId: nil, peerLabel: peer, state: &state)
    }

    func startCallFeedback(video: Bool, notify: Bool, peer: String?) {
        NighthawkSounds.ring(video: video)
        if notify {
            ChatNotificationRouter.notifyIncomingCall(video: video, peer: peer)
        }
    }

    func stopCallFeedback() {
        NighthawkSounds.stopRing()
        ChatNotificationRouter.cancelCallAlert()
    }
}

/// Sends call frames one after another: a hangup that overtakes its offer would leave the contact's
/// phone ringing.
final class CallSignalLine: Sendable {
    enum Delivery: Equatable, Sendable {
        case sent
        /// Chat is not connected. The rest has to wait.
        case offline(unsent: [String])
        case refused
    }

    static let shared = CallSignalLine()

    private let last = LockIsolated<Task<Delivery, Never>?>(nil)

    func enqueue(_ job: @escaping @Sendable () async -> Delivery) -> Task<Delivery, Never> {
        last.withValue { last in
            let earlier = last
            let task = Task {
                _ = await earlier?.value
                return await job()
            }
            last = task
            return task
        }
    }
}
