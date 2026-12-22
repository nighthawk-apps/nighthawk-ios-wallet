//
//  Chat+Messaging.swift
//  Home
//
//  Public channel sending, slash commands, incoming message handling, and payment receipts for Chat.
//

import ComposableArchitecture
import Generated
import Security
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
        let trimmedWire = wire.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPeer.isEmpty, !trimmedWire.isEmpty else { return }
        if state.pendingCallSignals.contains(where: { $0.peer == trimmedPeer && $0.wire == trimmedWire }) {
            return
        }
        let callId: String = {
            guard trimmedWire.hasPrefix(NhCallSignal.prefix) else { return "" }
            let parts = trimmedWire.dropFirst(NhCallSignal.prefix.count).split(separator: "|", omittingEmptySubsequences: false)
            return parts.count > 1 ? String(parts[1]) : ""
        }()
        let isTerminal = trimmedWire.hasPrefix("\(NhCallSignal.prefix)H|") || trimmedWire.hasPrefix("\(NhCallSignal.prefix)X|")
        if state.pendingCallSignals.count >= 32 {
            if let idx = state.pendingCallSignals.firstIndex(where: { !$0.isTerminal }) {
                state.pendingCallSignals.remove(at: idx)
            } else {
                state.pendingCallSignals.removeFirst()
            }
        }
        state.pendingCallSignals.append(
            State.PendingCallSignal(
                peer: trimmedPeer,
                wire: trimmedWire,
                callId: callId,
                isTerminal: isTerminal
            )
        )
    }

    func dispatchCallSignals(
        peer: String,
        contact: DmContact?,
        wires: [String],
        state: inout State
    ) -> Effect<Action> {
        guard !wires.isEmpty else { return .none }
        if !state.connectionState.isConnected {
            for wire in wires {
                enqueuePendingCallSignal(peer: peer, wire: wire, state: &state)
            }
            if state.callPhase == .active || state.callPhase == .outgoing || state.callPhase == .incoming {
                state.diagnosticDetail = L10n.Nighthawk.Calls.reconnecting
            }
            return .none
        }
        return sendCallSignalBatchEffect(
            peer: peer,
            contact: contact,
            nick: state.nickname,
            wires: wires,
            isConnected: true
        )
    }

    private func sendCallSignalEffect(
        peer: String,
        contact: DmContact?,
        nick: String,
        wire: String,
        isConnected: Bool
    ) -> Effect<Action> {
        guard isConnected else {
            return .send(.queueCallSignal(peer: peer, wire: wire))
        }
        let runtime = darkircRuntime
        return .run { send in
            do {
                _ = try sendChatMessage(channel: peer, nick: nick, message: wire)
            } catch {
                let targetContact: DmContact?
                if let contact {
                    targetContact = contact
                } else {
                    targetContact = await DarkircCryptoStore.shared.findContact(byLabel: peer)
                }
                if let targetContact,
                   let skBytes = Base58.decode(targetContact.mySecretB58), skBytes.count == 32,
                   let pkBytes = Base58.decode(targetContact.theirPublicB58), pkBytes.count == 32 {
                    do {
                        try registerDmContact(
                            nick: targetContact.contactLabel,
                            mySecret: skBytes,
                            theirPublic: pkBytes,
                            theirPqPublic: try NighthawkIdentityBridge.pqKeyBytes(targetContact.pqPublicB64)
                        )
                        _ = try sendChatMessage(channel: targetContact.contactLabel, nick: nick, message: wire)
                        return
                    } catch {}
                }
                if runtime.status() != "running" || runtime.connectionPhase() != "connected" {
                    await send(.queueCallSignal(peer: peer, wire: wire))
                } else {
                    await send(.ircBridgeError(L10n.Nighthawk.Calls.unreachable))
                }
            }
        }
    }

    func sendCallSignalBatchEffect(
        peer: String,
        contact: DmContact?,
        nick: String,
        wires: [String],
        isConnected: Bool
    ) -> Effect<Action> {
        guard isConnected, !wires.isEmpty else { return .none }
        return .merge(wires.map { wire in
            sendCallSignalEffect(
                peer: peer,
                contact: contact,
                nick: nick,
                wire: wire,
                isConnected: isConnected
            )
        })
    }

    func callMediaPollEffect(
        peer: String,
        updates: AsyncStream<NhRtcPollUpdate>
    ) -> Effect<Action> {
        .run { send in
            for await update in updates {
                if Task.isCancelled { break }
                if !update.outgoingSignals.isEmpty {
                    await send(.sendCallSignalWires(peer: peer, wires: update.outgoingSignals))
                }
                await send(.callMediaStateUpdated(
                    callId: update.callId,
                    mediaLinked: update.mediaLinked,
                    sasCode: update.sasCode
                ))
            }
        }
        .cancellable(id: CancelID.callMedia, cancelInFlight: true)
    }

    /// Applies candidates that arrived before the offer for `callId`; returns any engine replies.
    func applyEarlyCallCandidates(
        peer: String,
        callId: String,
        iceConfig: NhCallIceConfig,
        nowUnixS: UInt64,
        state: inout State
    ) -> [String] {
        var replies: [String] = []
        for wire in state.earlyCallCandidates.take(peer: peer, callId: callId) {
            guard let cand = NhCallSignal.decodeCandidate(wire, nowUnixS: nowUnixS),
                  iceConfig.allowsCandidate(cand.candidateType) else { continue }
            let duplicate = state.callRemoteCandidates.contains {
                $0.address == cand.address && $0.port == cand.port
                    && $0.transport == cand.transport && $0.candidateType == cand.candidateType
            }
            if !duplicate {
                if iceConfig.prefersTurnRelay && cand.candidateType == .relay {
                    state.callRemoteCandidates.insert(cand, at: 0)
                } else {
                    state.callRemoteCandidates.append(cand)
                }
            }
            replies.append(contentsOf: NhRtcMediaController.shared.applyRemoteSignal(wire: wire))
        }
        return replies
    }

    func rememberTerminatedCallId(_ callId: String, state: inout State) {
        guard !callId.isEmpty else { return }
        state.terminatedCallIds.insert(callId, maxCount: State.maxTerminatedCallIds)
    }

    func placeCall(video: Bool, state: inout State) -> Effect<Action> {
        guard let contact = state.selectedDmContact else { return .none }
        let peer = contact.contactLabel
        guard state.connectionState.isConnected else {
            state.diagnosticDetail = L10n.Nighthawk.Calls.chatOffline
            return .none
        }
        let torHost = userStoredPreferences.torSocksHost()
        let relaySocks = NhCallIceConfig.resolveRelaySocks(
            network: state.privacyNetwork,
            torPort: UInt16(userStoredPreferences.torSocksPort() ?? "") ?? 9050,
            torHost: torHost,
            useEmbeddedTor: userStoredPreferences.useEmbeddedTor()
        )
        let relayPort: UInt16?
        let inProcessAuth: Bool
        switch relaySocks {
        case .direct:
            relayPort = nil
            inProcessAuth = true
        case let .loopback(port, auth):
            relayPort = port
            inProcessAuth = auth
        case .unsupportedRemoteHost:
            state.diagnosticDetail = NhCallIceConfig.unsupportedRemoteSocksError
            return .none
        }
        var bytes = [UInt8](repeating: 0, count: 8)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let callId = bytes.map { String(format: "%02x", $0) }.joined()
        let iceConfig = NhCallIceConfig.current(
            disableDirectConnection: userStoredPreferences.disableDirectConnection(),
            relaySocksPort: relayPort,
            relaySocksUseInProcessAuth: inProcessAuth,
            relaySocksHost: torHost
        )
        let started = NhRtcMediaController.shared.startOutgoing(
            callId: callId,
            video: video,
            iceConfig: iceConfig
        )
        guard let started, NhCallSignal.hasUsableDtlsHex(started.result.localDtlsFpHex) else {
            NhRtcMediaController.shared.stop(emitEndSignal: false)
            state.diagnosticDetail = L10n.Nighthawk.Calls.secureSetupFailed
            return .none
        }
        let localFp = started.result.localDtlsFpHex
        let localUfrag = started.result.localUfrag
        let wire = started.result.offerWire
        state.callPhase = .outgoing
        state.callPeer = peer
        state.callId = callId
        state.callVideo = video
        state.callPeerRinging = false
        state.callMuted = false
        state.callVideoEnabled = video
        state.callLocalDtlsFpHex = localFp
        state.callRemoteUfrag = ""
        state.callRemoteDtlsFpHex = ""
        state.callRemoteCandidates = []
        state.callSasCode = nil
        state.callIcePolicySummary = iceConfig.policySummary()
        state.callMediaLinked = false
        appendDmSystemMessage(
            video ? L10n.Nighthawk.Calls.outgoingVideo : L10n.Nighthawk.Calls.outgoingAudio,
            contactId: contact.id,
            peerLabel: peer,
            state: &state
        )
        let sendFx = sendCallSignalEffect(
            peer: peer,
            contact: contact,
            nick: state.nickname,
            wire: wire,
            isConnected: state.connectionState.isConnected
        )
        return .merge(sendFx, callMediaPollEffect(peer: peer, updates: started.updates))
    }

    /// Matches the offer frame TTL window: an older queued Answer belongs to a stale call.
    static let pendingNotificationAnswerTtl: TimeInterval = 45

    func answerCall(withVideo: Bool? = nil, state: inout State) -> Effect<Action> {
        guard state.callPhase == .incoming, let peer = state.callPeer else { return .none }
        let acceptedVideo = state.callVideo && (withVideo ?? state.callVideo)
        // Stop ringer and cancel alert before AVAudioEngine configures voiceChat.
        stopCallFeedback()
        let answered = NhRtcMediaController.shared.acceptIncoming(acceptVideo: acceptedVideo)
        guard let answered, NhCallSignal.hasUsableDtlsHex(answered.localDtlsFpHex) else {
            state.diagnosticDetail = L10n.Nighthawk.Calls.secureSetupFailed
            return finishCall(kind: .reject, logLabel: L10n.Nighthawk.Calls.secureSetupFailed, state: &state)
        }
        let localFp = answered.localDtlsFpHex
        let localUfrag = answered.localUfrag
        let wire = answered.answerWire
        state.callPhase = .active
        // Audio-only answer of a video offer: the call is audio now (hides strip / cam toggle).
        state.callVideo = acceptedVideo
        state.callVideoEnabled = acceptedVideo
        state.callLocalDtlsFpHex = localFp
        state.callSasCode = NhCallSignal.deriveSas(
            callId: state.callId,
            fpA: localFp,
            fpB: state.callRemoteDtlsFpHex
        )
        let contact = state.dmContacts.first {
            $0.contactLabel.caseInsensitiveCompare(peer) == .orderedSame
        }
        appendDmSystemMessage(
            acceptedVideo ? L10n.Nighthawk.Calls.acceptedVideo : L10n.Nighthawk.Calls.acceptedAudio,
            contactId: contact?.id,
            peerLabel: peer,
            state: &state
        )
        return dispatchCallSignals(
            peer: peer,
            contact: contact,
            wires: [wire],
            state: &state
        )
    }

    func declineCall(state: inout State) -> Effect<Action> {
        guard state.callPhase == .incoming else {
            return endCall(state: &state)
        }
        return finishCall(kind: .reject, logLabel: L10n.Nighthawk.Calls.declined, state: &state)
    }

    func endCall(state: inout State) -> Effect<Action> {
        if state.callPhase == .incoming {
            return finishCall(kind: .reject, logLabel: L10n.Nighthawk.Calls.declined, state: &state)
        }
        return finishCall(kind: .hangup, logLabel: L10n.Nighthawk.Calls.ended, state: &state)
    }

    /// Unanswered incoming ring: stop the ringer, reject to the caller, log a missed call.
    static let incomingRingTimeoutSeconds = 45

    func handleIncomingRingTimeout(callId: String, state: inout State) -> Effect<Action> {
        guard state.callPhase == .incoming, state.callId == callId else { return .none }
        return finishCall(kind: .reject, logLabel: L10n.Nighthawk.Calls.missed, state: &state)
    }

    private func finishCall(kind: NhCallKind, logLabel: String, state: inout State) -> Effect<Action> {
        stopCallFeedback()
        guard let peer = state.callPeer, !state.callId.isEmpty else {
            NhRtcMediaController.shared.stop(emitEndSignal: false)
            state.callPhase = nil
            state.callPeerRinging = false
            state.callMediaLinked = false
            return .cancel(id: CancelID.callMedia)
        }
        let engineWire = NhRtcMediaController.shared.stop(emitEndSignal: true)
        let wire = engineWire ?? NhCallSignal.encode(
            NhCallFrame(
                kind: kind,
                callId: state.callId,
                unixS: UInt64(Date().timeIntervalSince1970),
                video: state.callVideo
            )
        )
        rememberTerminatedCallId(state.callId, state: &state)
        state.callPhase = .ended
        state.callPeerRinging = false
        state.callMediaLinked = false
        let contact = state.dmContacts.first {
            $0.contactLabel.caseInsensitiveCompare(peer) == .orderedSame
        }
        appendDmSystemMessage(logLabel, contactId: contact?.id, peerLabel: peer, state: &state)
        guard let wire else {
            return .cancel(id: CancelID.callMedia)
        }
        return .merge(
            .cancel(id: CancelID.callMedia),
            dispatchCallSignals(
                peer: peer,
                contact: contact,
                wires: [wire],
                state: &state
            )
        )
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
