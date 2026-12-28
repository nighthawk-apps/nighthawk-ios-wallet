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
        case let .dmContactRemoved(id):
            forgetDmThread(id, state: &state)
            return .none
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

    /// Drops a contact's thread on screen and in the stored history.
    private func forgetDmThread(_ id: String, state: inout State) {
        // Saving before the history was read would empty every other thread.
        restoreChatHistoryIfEmpty(&state)
        if state.selectedDmContact?.id == id {
            state.selectedDmContact = nil
            state.messages = []
        }
        state.dmMessages.removeValue(forKey: id)
        state.readMarks.removeValue(forKey: State.dmKey(id))
        state.dmContacts.removeAll { $0.id == id }
        state.dmConversations.removeAll { $0.id == id }
        ChatHistoryStore.save(channels: state.channelMessages, dms: state.dmMessages, readMarks: state.readMarks)
    }

    private func deleteDmContact(_ contact: DmContact, state: inout State) -> Effect<Action> {
        forgetDmThread(contact.id, state: &state)
        return .run { send in
            await DarkircCryptoStore.shared.removeContact(id: contact.id)
            await ChatOutboxStore.shared.removeAll(channel: contact.contactLabel)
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
        case .declineCallTapped, .endCallTapped:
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
                callMedia.setMuted(state.callMuted)
            }
            return .none
        case .toggleCallVideoTapped:
            if state.callPhase == .active || state.callPhase == .outgoing {
                state.callVideoEnabled.toggle()
                callMedia.setCameraOn(state.callVideoEnabled)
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
        state.callSasCode = nil
        state.callMediaLinked = false
    }

    private func routeNotification(_ state: inout State, _ action: Action) -> Effect<Action>? {
        guard case let .answerCallFromNotification(peer) = action else { return nil }
        guard !ChatNotificationPolicy.appLocked() else {
            state.pendingNotificationAnswer = nil
            return .none
        }
        let answer = State.PendingAnswer(peer: peer, since: Date())
        if state.callPhase == .incoming {
            state.pendingNotificationAnswer = nil
            guard answer.isFor(state.callPeer) else { return .none }
            return answerCall(withVideo: nil, state: &state)
        }
        if state.callPhase == nil || state.callPhase == .ended {
            state.pendingNotificationAnswer = answer
        }
        return .none
    }

    private func routeCallSignals(_ state: inout State, _ action: Action) -> Effect<Action>? {
        switch action {
        case let .callEvent(callId, event):
            return handleCallEvent(event, callId: callId, state: &state)
        case let .sendCallSignalWires(peer, wires):
            return dispatchCallSignals(peer: peer, wires: wires, state: &state)
        case let .queueCallSignal(peer, wire):
            enqueuePendingCallSignal(peer: peer, wire: wire, state: &state)
            return .none
        default:
            return nil
        }
    }
}
