//
//  Chat+CallFrames.swift
//  Home
//
//  Inbound NHCALL2 frame handling. A public channel line and an unknown
//  contact are absorbed without ringing. Later frames must match the peer
//  already attached to the live call.
//

import ComposableArchitecture
import Foundation
import Generated
import Models

extension Chat {
    /// Handles `message` if it is a call frame. Those never show as chat: candidates hold IP addresses.
    func absorbCallFrame(
        _ message: State.Message,
        contactId: String? = nil,
        state: inout State
    ) -> (absorbed: Bool, effect: Effect<Action>) {
        guard NhCallSignal.isCall(message.content) else { return (false, .none) }
        let channel = message.channel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isOutgoing, !channel.hasPrefix("#"),
              let contact = callContact(contactId: contactId, channel: channel, state: state) else {
            return (true, .none)
        }
        let peer = contact.contactLabel
        guard let frame = currentCallFrame(message.content) else {
            noteForeignOffer(message.content, contact: contact, state: &state)
            return (true, .none)
        }
        switch frame.kind {
        case .offer:
            return (true, absorbOffer(frame, wire: message.content, contact: contact, state: &state))
        case .candidate:
            absorbCandidate(frame, wire: message.content, peer: peer, state: &state)
        case .ringing:
            absorbRinging(frame, contact: contact, state: &state)
        case .answer:
            absorbAnswer(frame, wire: message.content, contact: contact, state: &state)
        case .hangup, .reject:
            absorbTerminal(frame, contact: contact, state: &state)
        }
        return (true, .none)
    }

    private func callContact(contactId: String?, channel: String, state: State) -> DmContact? {
        state.dmContacts.first { contact in
            contact.id == contactId
                || contact.contactLabel.caseInsensitiveCompare(channel) == .orderedSame
                || contact.theirPublicB58 == channel
                || (contact.nhId?.caseInsensitiveCompare(channel) == .orderedSame)
        }
    }

    /// Says once that a contact with another version of the app tried to call.
    private func noteForeignOffer(_ wire: String, contact: DmContact, state: inout State) {
        let peer = contact.contactLabel
        let nowUnixS = UInt64(Date().timeIntervalSince1970)
        guard let callId = NhCallSignal.callIdOfForeignOffer(wire, nowUnixS: nowUnixS),
              !isTerminatedCall(peer: peer, callId: callId, state: state) else {
            return
        }
        rememberTerminatedCall(peer: peer, callId: callId, state: &state)
        appendDmSystemMessage(L10n.Nighthawk.Calls.missedUpdateNeeded, contactId: contact.id, peerLabel: peer, state: &state)
    }

    // MARK: - Offer

    /// Hands the offer to the engine. It rings only once the engine takes it, so a forged or broken
    /// one stays silent.
    private func absorbOffer(
        _ frame: NhCallFrame,
        wire: String,
        contact: DmContact,
        state: inout State
    ) -> Effect<Action> {
        let peer = contact.contactLabel
        guard !isInCall(state), state.incomingOffer == nil,
              !isTerminatedCall(peer: peer, callId: frame.callId, state: state) else {
            return .none
        }
        let iceConfig = callIceConfig(state)
        let offer = State.IncomingOffer(
            peer: peer,
            contactId: contact.id,
            callId: frame.callId,
            video: frame.video,
            icePolicySummary: iceConfig?.policySummary() ?? NhCallIceConfig.unsupportedRemoteSocksError
        )
        guard let iceConfig else {
            state.diagnosticDetail = NhCallIceConfig.unsupportedRemoteSocksError
            missed(offer, reason: NhCallIceConfig.unsupportedRemoteSocksError, state: &state)
            return .none
        }
        state.incomingOffer = offer
        let events = callMedia.receiveOffer(frame.callId, wire, iceConfig)
        for early in state.earlyCallCandidates.take(peer: peer, callId: frame.callId) {
            callMedia.applySignal(early)
        }
        return callEventsEffect(peer: peer, callId: frame.callId, events: events)
    }

    /// Reports about an offer that does not ring yet.
    func handleOfferEvent(_ event: NhCallEvent, offer: State.IncomingOffer, state: inout State) -> Effect<Action> {
        switch event {
        case .ready:
            return ring(offer, state: &state)
        case .failed, .ended:
            missed(offer, reason: callSetupProblem(policySummary: offer.icePolicySummary), state: &state)
            return .none
        case .signals, .media:
            return .none
        }
    }

    private func ring(_ offer: State.IncomingOffer, state: inout State) -> Effect<Action> {
        state.incomingOffer = nil
        beginCall(.incoming, peer: offer.peer, callId: offer.callId, video: offer.video, state: &state)
        state.callIcePolicySummary = offer.icePolicySummary
        let banner = offer.video ? L10n.Nighthawk.Calls.incomingVideo : L10n.Nighthawk.Calls.incomingAudio
        appendDmSystemMessage(banner, contactId: offer.contactId, peerLabel: offer.peer, state: &state)
        startCallFeedback(video: offer.video, notify: true, peer: offer.peer)
        let timeout: Effect<Action> = .run { [clock] send in
            try await clock.sleep(for: .seconds(Self.incomingRingTimeoutSeconds))
            await send(.incomingRingTimedOut(callId: offer.callId))
        }
        .cancellable(id: CancelID.incomingRingTimeout, cancelInFlight: true)
        return .merge(timeout, pendingNotificationAnswer(state: &state))
    }

    private func missed(_ offer: State.IncomingOffer, reason: String, state: inout State) {
        state.incomingOffer = nil
        rememberTerminatedCall(peer: offer.peer, callId: offer.callId, state: &state)
        appendDmSystemMessage(
            L10n.Nighthawk.Calls.missedReason(reason),
            contactId: offer.contactId,
            peerLabel: offer.peer,
            state: &state
        )
    }

    /// The user tapped Answer in the notification before the offer was here.
    private func pendingNotificationAnswer(state: inout State) -> Effect<Action> {
        guard let answer = state.pendingNotificationAnswer else { return .none }
        let isOpen = !ChatNotificationPolicy.appLocked()
            && Date().timeIntervalSince(answer.since) < Self.pendingNotificationAnswerTtl
        // Someone else calls first: their call rings, and the answer still waits for the one it was for.
        if isOpen, !answer.isFor(state.callPeer) { return .none }
        state.pendingNotificationAnswer = nil
        guard isOpen else { return .none }
        return answerCall(withVideo: nil, state: &state)
    }

    // MARK: - Later frames

    private func absorbCandidate(_ frame: NhCallFrame, wire: String, peer: String, state: inout State) {
        let isOffered = state.incomingOffer?.callId == frame.callId
            && state.incomingOffer?.peer.caseInsensitiveCompare(peer) == .orderedSame
        if isOffered || isLiveCall(frame, peer: peer, state: state) {
            callMedia.applySignal(wire)
        } else if !isTerminatedCall(peer: peer, callId: frame.callId, state: state) {
            // DarkIRC can hand us a candidate just before its offer.
            state.earlyCallCandidates.hold(peer: peer, callId: frame.callId, wire: wire)
        }
    }

    private func absorbRinging(_ frame: NhCallFrame, contact: DmContact, state: inout State) {
        guard state.callPhase == .outgoing, !state.callPeerRinging,
              isLiveCall(frame, peer: contact.contactLabel, state: state) else {
            return
        }
        state.callPeerRinging = true
        appendDmSystemMessage(L10n.Nighthawk.Calls.ringing, contactId: contact.id, peerLabel: contact.contactLabel, state: &state)
    }

    private func absorbAnswer(_ frame: NhCallFrame, wire: String, contact: DmContact, state: inout State) {
        guard state.callPhase == .outgoing, isLiveCall(frame, peer: contact.contactLabel, state: state) else { return }
        stopCallFeedback()
        state.callPhase = .active
        state.callPeerRinging = false
        state.callVideo = state.callVideo && frame.video
        state.callVideoEnabled = state.callVideoEnabled && state.callVideo
        callMedia.applyAnswer(wire, state.callVideo)
        appendDmSystemMessage(L10n.Nighthawk.Calls.answered, contactId: contact.id, peerLabel: contact.contactLabel, state: &state)
    }

    private func absorbTerminal(_ frame: NhCallFrame, contact: DmContact, state: inout State) {
        let peer = contact.contactLabel
        if let offer = state.incomingOffer, offer.callId == frame.callId,
           offer.peer.caseInsensitiveCompare(peer) == .orderedSame {
            callMedia.stop(false)
            state.incomingOffer = nil
            appendDmSystemMessage(L10n.Nighthawk.Calls.missed, contactId: contact.id, peerLabel: peer, state: &state)
        } else if isLiveCall(frame, peer: peer, state: state) {
            callMedia.stop(false)
            let label = frame.kind == .reject ? L10n.Nighthawk.Calls.declined : L10n.Nighthawk.Calls.ended
            callEnded(logLabel: label, state: &state)
        }
        rememberTerminatedCall(peer: peer, callId: frame.callId, state: &state)
    }

    private func isLiveCall(_ frame: NhCallFrame, peer: String, state: State) -> Bool {
        isInCall(state)
            && state.callId == frame.callId
            && peer.caseInsensitiveCompare(state.callPeer ?? "") == .orderedSame
    }
}
