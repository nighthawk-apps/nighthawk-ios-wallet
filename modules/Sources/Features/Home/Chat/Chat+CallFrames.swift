//
//  Chat+CallFrames.swift
//  Home
//
//  Inbound NHCALL1 frame handling. A public channel line and an unknown
//  contact are absorbed without ringing. Later frames must match the peer
//  already attached to the live call.
//

import ComposableArchitecture
import Foundation
import Generated
import Models

extension Chat {
    private struct InboundCall {
        var message: State.Message
        var contactId: String?
        var peer: String
        var nowUnixS: UInt64
        var iceConfig: NhCallIceConfig
        var unsupportedRemoteSocks: Bool
    }

    func absorbCallFrame(
        _ message: State.Message,
        contactId: String? = nil,
        state: inout State
    ) -> (absorbed: Bool, effect: Effect<Action>) {
        guard NhCallSignal.isCall(message.content) else {
            return (false, .none)
        }
        let trimmedChannel = message.channel.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedChannel.hasPrefix("#") {
            return (true, .none)
        }
        guard let matched = callContact(contactId: contactId, channel: trimmedChannel, state: state) else {
            return (true, .none)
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
        let unsupportedRemoteSocks: Bool
        switch relaySocks {
        case .direct:
            relayPort = nil
            inProcessAuth = true
            unsupportedRemoteSocks = false
        case let .loopback(port, auth):
            relayPort = port
            inProcessAuth = auth
            unsupportedRemoteSocks = false
        case .unsupportedRemoteHost:
            relayPort = nil
            inProcessAuth = false
            unsupportedRemoteSocks = true
        }
        let ctx = InboundCall(
            message: message,
            contactId: contactId,
            peer: matched.contactLabel,
            nowUnixS: UInt64(Date().timeIntervalSince1970),
            iceConfig: NhCallIceConfig.current(
                disableDirectConnection: userStoredPreferences.disableDirectConnection(),
                relaySocksPort: relayPort,
                relaySocksUseInProcessAuth: inProcessAuth,
                relaySocksHost: torHost
            ),
            unsupportedRemoteSocks: unsupportedRemoteSocks
        )
        if let cand = NhCallSignal.decodeCandidate(message.content, nowUnixS: ctx.nowUnixS) {
            return absorbCandidate(cand, ctx: ctx, state: &state)
        }
        guard let frame = NhCallSignal.decode(message.content, nowUnixS: ctx.nowUnixS) else {
            return (true, .none)
        }
        return absorbDecodedFrame(frame, ctx: ctx, state: &state)
    }

    private func callContact(contactId: String?, channel: String, state: State) -> DmContact? {
        state.dmContacts.first { contact in
            contact.id == contactId
                || contact.contactLabel.caseInsensitiveCompare(channel) == .orderedSame
                || contact.theirPublicB58 == channel
                || (contact.nhId?.caseInsensitiveCompare(channel) == .orderedSame)
        }
    }

    private func absorbDecodedFrame(
        _ frame: NhCallFrame,
        ctx: InboundCall,
        state: inout State
    ) -> (absorbed: Bool, effect: Effect<Action>) {
        switch frame.kind {
        case .offer:
            return absorbOffer(frame, ctx: ctx, state: &state)
        case .ringing:
            return absorbRinging(frame, ctx: ctx, state: &state)
        case .answer:
            return absorbAnswer(frame, ctx: ctx, state: &state)
        case .hangup:
            return absorbTerminal(frame, ctx: ctx, endedLabel: L10n.Nighthawk.Calls.ended, state: &state)
        case .reject:
            return absorbTerminal(frame, ctx: ctx, endedLabel: L10n.Nighthawk.Calls.declined, state: &state)
        }
    }

    private func absorbCandidate(
        _ cand: NhCallIceCandidate,
        ctx: InboundCall,
        state: inout State
    ) -> (absorbed: Bool, effect: Effect<Action>) {
        guard !ctx.unsupportedRemoteSocks else { return (true, .none) }
        if let activePeer = state.callPeer, ctx.peer.caseInsensitiveCompare(activePeer) != .orderedSame {
            return (true, .none)
        }
        if activeCandidate(cand, ctx: ctx, state: state) {
            return applyActiveCandidate(cand, ctx: ctx, state: &state)
        }
        if earlyCandidate(cand, ctx: ctx, state: state) {
            state.earlyCallCandidates.hold(peer: ctx.peer, callId: cand.callId, wire: ctx.message.content)
        }
        return (true, .none)
    }

    private func activeCandidate(_ cand: NhCallIceCandidate, ctx: InboundCall, state: State) -> Bool {
        !ctx.message.isOutgoing
            && state.callId == cand.callId
            && state.callPhase != nil
            && state.callPhase != .ended
            && ctx.iceConfig.allowsCandidate(cand.candidateType)
    }

    private func earlyCandidate(_ cand: NhCallIceCandidate, ctx: InboundCall, state: State) -> Bool {
        !ctx.message.isOutgoing
            && state.callId != cand.callId
            && !state.terminatedCallIds.contains(cand.callId)
    }

    private func applyActiveCandidate(
        _ cand: NhCallIceCandidate,
        ctx: InboundCall,
        state: inout State
    ) -> (absorbed: Bool, effect: Effect<Action>) {
        if !alreadyHaveCandidate(cand, state: state) {
            if ctx.iceConfig.prefersTurnRelay && cand.candidateType == .relay {
                state.callRemoteCandidates.insert(cand, at: 0)
            } else {
                state.callRemoteCandidates.append(cand)
            }
        }
        let extra = NhRtcMediaController.shared.applyRemoteSignal(wire: ctx.message.content)
        guard !extra.isEmpty else { return (true, .none) }
        return (
            true,
            dispatchCallSignals(
                peer: ctx.peer,
                contact: contactMatching(id: ctx.contactId, peer: ctx.peer, state: state),
                wires: extra,
                state: &state
            )
        )
    }

    private func alreadyHaveCandidate(_ cand: NhCallIceCandidate, state: State) -> Bool {
        state.callRemoteCandidates.contains { existing in
            existing.address == cand.address
                && existing.port == cand.port
                && existing.transport == cand.transport
                && existing.candidateType == cand.candidateType
        }
    }

    private func absorbOffer(
        _ frame: NhCallFrame,
        ctx: InboundCall,
        state: inout State
    ) -> (absorbed: Bool, effect: Effect<Action>) {
        if ctx.message.isOutgoing || state.terminatedCallIds.contains(frame.callId) {
            return (true, .none)
        }
        guard state.callPhase == nil || state.callPhase == .ended else {
            return (true, .none)
        }
        guard !ctx.unsupportedRemoteSocks else {
            state.diagnosticDetail = NhCallIceConfig.unsupportedRemoteSocksError
            return (true, .none)
        }
        state.callPhase = .incoming
        state.callPeer = ctx.peer
        state.callId = frame.callId
        state.callVideo = frame.video
        state.callPeerRinging = false
        state.callMuted = false
        state.callVideoEnabled = frame.video
        state.callLocalDtlsFpHex = ""
        state.callRemoteUfrag = frame.iceUfrag
        state.callRemoteDtlsFpHex = frame.dtlsFpHex
        state.callRemoteCandidates = []
        state.callSasCode = nil
        state.callIcePolicySummary = ctx.iceConfig.policySummary()
        state.callMediaLinked = false
        let banner = frame.video ? L10n.Nighthawk.Calls.incomingVideo : L10n.Nighthawk.Calls.incomingAudio
        appendDmSystemMessage(banner, contactId: ctx.contactId, peerLabel: ctx.peer, state: &state)
        let prepared = NhRtcMediaController.shared.prepareIncomingOffer(
            callId: frame.callId,
            offerWire: ctx.message.content,
            video: frame.video,
            iceConfig: ctx.iceConfig
        )
        let earlyWires = applyEarlyCallCandidates(
            peer: ctx.peer,
            callId: frame.callId,
            iceConfig: ctx.iceConfig,
            nowUnixS: ctx.nowUnixS,
            state: &state
        )
        let ringingWires = offerRingingWires(
            prepared: prepared,
            frame: frame,
            early: earlyWires,
            nowUnixS: ctx.nowUnixS
        )
        let sendFx = dispatchCallSignals(
            peer: ctx.peer,
            contact: contactMatching(id: ctx.contactId, peer: ctx.peer, state: state),
            wires: ringingWires,
            state: &state
        )
        startCallFeedback(video: frame.video, notify: true, peer: ctx.peer)
        let ringCallId = frame.callId
        let ringTimeout: Effect<Action> = .run { [clock] send in
            try await clock.sleep(for: .seconds(Self.incomingRingTimeoutSeconds))
            await send(.incomingRingTimedOut(callId: ringCallId))
        }
        .cancellable(id: CancelID.incomingRingTimeout, cancelInFlight: true)
        var offerFx: Effect<Action> = .merge(sendFx, ringTimeout)
        offerFx = mergePreparedMedia(offerFx, prepared: prepared, peer: ctx.peer)
        return (true, mergePendingNotificationAnswer(offerFx, state: &state))
    }

    private func offerRingingWires(
        prepared: (immediateSignals: [String], updates: AsyncStream<NhRtcPollUpdate>)?,
        frame: NhCallFrame,
        early: [String],
        nowUnixS: UInt64
    ) -> [String] {
        var ringing: [String]
        if let prepared, !prepared.immediateSignals.isEmpty {
            ringing = prepared.immediateSignals
        } else if let fallback = ringingFallback(frame, nowUnixS: nowUnixS) {
            ringing = [fallback]
        } else {
            ringing = []
        }
        ringing.append(contentsOf: early)
        return ringing
    }

    private func ringingFallback(_ frame: NhCallFrame, nowUnixS: UInt64) -> String? {
        NhCallSignal.encode(
            NhCallFrame(kind: .ringing, callId: frame.callId, unixS: nowUnixS, video: frame.video)
        )
    }

    private func mergePreparedMedia(
        _ effect: Effect<Action>,
        prepared: (immediateSignals: [String], updates: AsyncStream<NhRtcPollUpdate>)?,
        peer: String
    ) -> Effect<Action> {
        guard let updates = prepared?.updates else { return effect }
        return .merge(effect, callMediaPollEffect(peer: peer, updates: updates))
    }

    private func mergePendingNotificationAnswer(
        _ effect: Effect<Action>,
        state: inout State
    ) -> Effect<Action> {
        guard let queuedAt = state.pendingNotificationAnswerAt else { return effect }
        state.pendingNotificationAnswerAt = nil
        guard !ChatNotificationPolicy.appLocked() else { return effect }
        guard Date().timeIntervalSince(queuedAt) < Self.pendingNotificationAnswerTtl else { return effect }
        return .merge(effect, answerCall(withVideo: nil, state: &state))
    }

    private func absorbRinging(
        _ frame: NhCallFrame,
        ctx: InboundCall,
        state: inout State
    ) -> (absorbed: Bool, effect: Effect<Action>) {
        let accept = !ctx.message.isOutgoing
            && state.callId == frame.callId
            && state.callPhase == .outgoing
            && !state.callPeerRinging
            && sameCallPeer(ctx.peer, state: state)
        guard accept else { return (true, .none) }
        state.callPeerRinging = true
        _ = NhRtcMediaController.shared.applyRemoteSignal(wire: ctx.message.content)
        appendDmSystemMessage(L10n.Nighthawk.Calls.ringing, contactId: ctx.contactId, peerLabel: ctx.peer, state: &state)
        return (true, .none)
    }

    private func absorbAnswer(
        _ frame: NhCallFrame,
        ctx: InboundCall,
        state: inout State
    ) -> (absorbed: Bool, effect: Effect<Action>) {
        let accept = !ctx.message.isOutgoing
            && state.callId == frame.callId
            && state.callPhase == .outgoing
            && sameCallPeer(ctx.peer, state: state)
        guard accept else { return (true, .none) }
        stopCallFeedback()
        state.callPhase = .active
        state.callPeerRinging = false
        state.callVideo = state.callVideo && frame.video
        state.callVideoEnabled = state.callVideo
        state.callRemoteUfrag = frame.iceUfrag
        state.callRemoteDtlsFpHex = frame.dtlsFpHex
        state.callSasCode = NhCallSignal.deriveSas(
            callId: frame.callId,
            fpA: state.callLocalDtlsFpHex,
            fpB: frame.dtlsFpHex
        )
        appendDmSystemMessage(L10n.Nighthawk.Calls.answered, contactId: ctx.contactId, peerLabel: ctx.peer, state: &state)
        let outgoing = NhRtcMediaController.shared.applyRemoteSignal(
            wire: ctx.message.content,
            isAnswer: true,
            answerHasVideo: frame.video
        )
        guard !outgoing.isEmpty else { return (true, .none) }
        return (
            true,
            dispatchCallSignals(
                peer: ctx.peer,
                contact: contactMatching(id: ctx.contactId, peer: ctx.peer, state: state),
                wires: outgoing,
                state: &state
            )
        )
    }

    private func absorbTerminal(
        _ frame: NhCallFrame,
        ctx: InboundCall,
        endedLabel: String,
        state: inout State
    ) -> (absorbed: Bool, effect: Effect<Action>) {
        rememberTerminatedCallId(frame.callId, state: &state)
        guard terminalApplies(frame, ctx: ctx, state: state) else { return (true, .none) }
        stopCallFeedback()
        NhRtcMediaController.shared.stop(emitEndSignal: false)
        state.callPhase = .ended
        state.callPeerRinging = false
        state.callMediaLinked = false
        appendDmSystemMessage(endedLabel, contactId: ctx.contactId, peerLabel: ctx.peer, state: &state)
        return (true, .cancel(id: CancelID.callMedia))
    }

    private func terminalApplies(_ frame: NhCallFrame, ctx: InboundCall, state: State) -> Bool {
        !ctx.message.isOutgoing
            && state.callId == frame.callId
            && state.callPhase != nil
            && state.callPhase != .ended
            && sameCallPeer(ctx.peer, state: state)
    }

    private func sameCallPeer(_ peer: String, state: State) -> Bool {
        peer.caseInsensitiveCompare(state.callPeer ?? "") == .orderedSame
    }

    private func contactMatching(id: String?, peer: String, state: State) -> DmContact? {
        state.dmContacts.first {
            $0.id == id || $0.contactLabel.caseInsensitiveCompare(peer) == .orderedSame
        }
    }
}
