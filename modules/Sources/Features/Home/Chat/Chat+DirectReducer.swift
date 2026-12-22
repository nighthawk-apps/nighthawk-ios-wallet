//
//  Chat+DirectReducer.swift
//  Home
//
//  Direct-message and call actions, split so each switch stays small.
//

import ComposableArchitecture
import Foundation
import Models
import SubsonicClient

extension Chat {
    func routeDirectTab(_ state: inout State, _ action: Action) -> Effect<Action>? {
        switch action {
        case let .tabSelected(tab):
            return handleTabSelected(tab, state: &state)
        case .newDmTapped, .openContactCard, .newDmConversation(.presented(.dismiss)), .newDmConversation(.presented(.contactSaved)):
            return handleNewDmModalAction(action, state: &state)
        case .dmBackTapped:
            let previous = state.composerKey
            state.selectedDmContact = nil
            state.messages = []
            state.moveComposer(from: previous)
            return .none
        case let .deleteDmContactTapped(contact):
            return deleteDmContact(contact, state: &state)
        case let .dmContactSelected(contact):
            return handleDmContactSelected(contact, state: &state)
        case let .dmContactsLoaded(contacts, convos):
            state.dmContacts = contacts
            state.dmConversations = convos
            return .none
        default:
            return nil
        }
    }

    func routeDirectCalls(_ state: inout State, _ action: Action) -> Effect<Action>? {
        if let effect = routeCallPlacement(&state, action) { return effect }
        if let effect = routeMuteVideo(&state, action) { return effect }
        if let effect = routeCallChrome(&state, action) { return effect }
        if let effect = routeNotification(&state, action) { return effect }
        return routeCallSignals(&state, action)
    }

    func routeDirectRest(_ state: inout State, _ action: Action) -> Effect<Action> {
        switch action {
        case .sharePubkeyTapped, .sharePubkeyConfirmed, .sharePubkeyCancelled, .dmKeypairMinted, .pubkeyGenerated:
            return handlePubkeyAction(action, state: &state)
        case let .dmMessageReceived(contactId, message):
            return handleDmMessageReceived(contactId: contactId, message: message, state: &state)
        default:
            return .none
        }
    }

    private func deleteDmContact(_ contact: DmContact, state: inout State) -> Effect<Action> {
        if state.selectedDmContact?.id == contact.id {
            state.selectedDmContact = nil
            state.messages = []
        }
        state.dmMessages.removeValue(forKey: contact.id)
        state.dmContacts.removeAll { $0.id == contact.id }
        state.dmConversations.removeAll { $0.id == contact.id }
        ChatHistoryStore.save(channels: state.channelMessages, dms: state.dmMessages)
        return .run { send in
            await DarkircCryptoStore.shared.removeContact(id: contact.id)
            let contacts = await DarkircCryptoStore.shared.allContacts()
            let convos = await DarkircCryptoStore.shared.allConversations()
            await send(.dmContactsLoaded(contacts, convos))
        }
    }

    private func routeCallPlacement(_ state: inout State, _ action: Action) -> Effect<Action>? {
        switch action {
        case .audioCallTapped:
            return placeCall(video: false, state: &state)
        case .videoCallTapped:
            return placeCall(video: true, state: &state)
        case .answerCallTapped:
            return answerCall(withVideo: nil, state: &state)
        case .answerCallAudioOnlyTapped:
            return answerCall(withVideo: false, state: &state)
        case .declineCallTapped:
            return declineCall(state: &state)
        case .endCallTapped:
            return endCall(state: &state)
        default:
            return nil
        }
    }

    private func routeMuteVideo(_ state: inout State, _ action: Action) -> Effect<Action>? {
        switch action {
        case .toggleCallMuteTapped:
            if state.callPhase == .active || state.callPhase == .outgoing {
                state.callMuted.toggle()
                NhRtcMediaController.shared.setMuted(state.callMuted)
            }
            return .none
        case .toggleCallVideoTapped:
            if state.callPhase == .active || state.callPhase == .outgoing {
                state.callVideoEnabled.toggle()
                NhRtcMediaController.shared.setVideoEnabled(state.callVideoEnabled)
            }
            return .none
        default:
            return nil
        }
    }

    private func routeCallChrome(_ state: inout State, _ action: Action) -> Effect<Action>? {
        switch action {
        case .dismissCallBannerTapped:
            clearEndedCallBanner(&state)
            return .none
        case .openCallThreadTapped:
            guard let peer = state.callPeer else { return .none }
            return .send(.openNotifiedThread(peer))
        case let .incomingRingTimedOut(callId):
            return handleIncomingRingTimeout(callId: callId, state: &state)
        default:
            return nil
        }
    }

    private func clearEndedCallBanner(_ state: inout State) {
        guard state.callPhase == .ended else { return }
        state.callPhase = nil
        state.callPeer = nil
        state.callId = ""
        state.callPeerRinging = false
        state.callMuted = false
        state.callVideoEnabled = false
        state.callRemoteCandidates = []
        state.callSasCode = nil
        state.callMediaLinked = false
    }

    private func routeNotification(_ state: inout State, _ action: Action) -> Effect<Action>? {
        guard case .answerCallFromNotification = action else { return nil }
        guard !ChatNotificationPolicy.appLocked() else {
            state.pendingNotificationAnswerAt = nil
            return .none
        }
        if state.callPhase == .incoming {
            state.pendingNotificationAnswerAt = nil
            return answerCall(withVideo: nil, state: &state)
        }
        if state.callPhase == nil || state.callPhase == .ended {
            state.pendingNotificationAnswerAt = Date()
        }
        return .none
    }

    private func routeCallSignals(_ state: inout State, _ action: Action) -> Effect<Action>? {
        switch action {
        case let .callMediaStateUpdated(callId, mediaLinked, sasCode):
            applyCallMedia(callId: callId, mediaLinked: mediaLinked, sasCode: sasCode, state: &state)
            return .none
        case let .sendCallSignalWires(peer, wires):
            let contact = state.dmContacts.first {
                $0.contactLabel.caseInsensitiveCompare(peer) == .orderedSame
            }
            return dispatchCallSignals(peer: peer, contact: contact, wires: wires, state: &state)
        case let .queueCallSignal(peer, wire):
            enqueuePendingCallSignal(peer: peer, wire: wire, state: &state)
            return .none
        default:
            return nil
        }
    }

    private func applyCallMedia(
        callId: String,
        mediaLinked: Bool,
        sasCode: String?,
        state: inout State
    ) {
        if mediaLinked {
            NighthawkSounds.stopRing()
            ChatNotificationRouter.cancelCallAlert()
        }
        guard state.callId == callId, state.callPhase != nil, state.callPhase != .ended else { return }
        state.callMediaLinked = mediaLinked
        if let sasCode, !sasCode.isEmpty {
            state.callSasCode = sasCode
        }
    }
}
