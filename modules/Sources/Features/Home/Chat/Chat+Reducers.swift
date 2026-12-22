//
//  Chat.swift
//  stealth
//
//  DarkFi IRC chat reducer — connects to embedded darkirc via UniFFI event bridge.
//

import ComposableArchitecture
import DarkfiCore
import Foundation
import Generated
import Models
import SubsonicClient
import SwiftUI
import UIKit
import UserPreferencesStorage
import Utils
import WalletStorage

extension Chat {
    func lifecycleReducer() -> Reduce<State, Action> {
        Reduce { state, action in
            if let effect = lifecycleChrome(&state, action) {
                return effect
            }
            return lifecycleLink(&state, action)
        }
    }

    func lifecycleChrome(_ state: inout State, _ action: Action) -> Effect<Action>? {
        switch action {
        case .onAppear:
            return handleChatOnAppear(&state)
        case let .scenePhaseChanged(phase):
            return handleScenePhase(phase, state: &state)
        case .connectTapped, .retryTapped:
            return handleConnect(state: &state)
        case .disconnectTapped:
            NighthawkSounds.stopRing()
            ChatNotificationRouter.cancelCallAlert()
            DarkircDaemonManager.shared.stop()
            state.connectionState = .disconnected
            state.embeddedNodeStatus = .notUsed
            state.diagnosticDetail = nil
            return .merge(.cancel(id: CancelID.connection), .cancel(id: CancelID.outboxResend))
        case .dismissFudNotice:
            state.fudNotice = nil
            return .none
        default:
            return nil
        }
    }

    func handleChatOnAppear(_ state: inout State) -> Effect<Action> {
        state.privacyNetwork = SessionPrivacyOverride.resolved(
            stored: userStoredPreferences.walletPrivacyNetwork()
        )
        if let nhid = ChatSecureStorage().nhidDisplay?.trimmingCharacters(in: .whitespacesAndNewlines),
           !nhid.isEmpty {
            state.myNhid = nhid
        }
        restoreChatHistoryIfEmpty(&state)
        let contactsFx = loadDmContactsEffect()
        if state.connectionState == .disconnected {
            return .merge(contactsFx, .send(.connectTapped))
        }
        return contactsFx
    }

    func lifecycleLink(_ state: inout State, _ action: Action) -> Effect<Action> {
        switch action {
        case let .fudOfferTapped(raw, meshOn):
            return handleFudOffer(raw: raw, meshOn: meshOn, state: &state)
        case let .privacyNetworkChanged(network):
            state.privacyNetwork = network
            return .none
        case let .connectionStateChanged(newState):
            return handleConnectionStateChanged(newState, state: &state)
        case let .embeddedNodeStatusChanged(status):
            state.embeddedNodeStatus = status
            return .none
        default:
            return .none
        }
    }

    func channelMessagingReducer() -> Reduce<State, Action> {
        Reduce { state, action in
            switch action {
            case let .channelSelected(channel):
                return handleChannelSelected(channel, state: &state)
            case .sendMessage:
                return handleSendMessage(state: &state)
            case let .messageReceived(message):
                return handleMessageReceived(message, state: &state)
            case let .removeOptimisticMessage(id, channel):
                return handleRemoveOptimistic(id: id, channel: channel, contactId: nil, state: &state)
            case let .removeOptimisticDm(id, contactId):
                return handleRemoveOptimistic(id: id, channel: nil, contactId: contactId, state: &state)
            case let .dagSyncStatusUpdate(progress):
                state.dagSyncProgress = progress
                return .none
            case let .meshPeerCountChanged(count):
                state.meshPeerCount = count
                return .none
            case let .bootstrapMessagesReceived(messages):
                return handleBootstrapMessages(messages, state: &state)
            case let .ircBridgeError(detail):
                state.diagnosticDetail = detail
                return .none
            default:
                return .none
            }
        }
    }

    func handleChannelSelected(_ channel: State.Channel, state: inout State) -> Effect<Action> {
        let previous = state.composerKey
        state.selectedChannel = channel
        state.messages = IdentifiedArrayOf(uniqueElements: state.channelMessages[channel.name] ?? [])
        state.moveComposer(from: previous)
        if let idx = state.channels.index(id: channel.id) {
            state.channels[idx].unreadCount = 0
        }
        return .none
    }

    func handleRemoveOptimistic(
        id: String,
        channel: String?,
        contactId: String?,
        state: inout State
    ) -> Effect<Action> {
        state.seenEventIds.remove(id)
        if let channel {
            state.channelMessages[channel]?.removeAll { $0.id == id }
            if state.selectedChannel?.name == channel {
                state.messages.removeAll { $0.id == id }
            }
        }
        if let contactId {
            state.dmMessages[contactId]?.removeAll { $0.id == id }
            if state.selectedDmContact?.id == contactId {
                state.messages.removeAll { $0.id == id }
            }
        }
        return .none
    }

    func walletAndDeliveryReducer() -> Reduce<State, Action> {
        Reduce { state, action in
            switch action {
            case .settingsTapped, .requestMoneyTapped, .payInvoiceTapped:
                return handleWalletDelegateForwarding(action)
            case let .walletRequest(amount, memo):
                return handleWalletRequest(amount: amount, memo: memo, state: &state)
            case let .walletSend(address, amount, memo, tip):
                return handleWalletSend(address: address, amount: amount, memo: memo, tip: tip, state: &state)
            case let .postBroadcastedReceipt(receipt, channel):
                return handlePostBroadcastedReceipt(receipt, channel: channel, state: &state)
            case let .openNotifiedThread(thread):
                return handleOpenNotifiedThread(thread, state: &state)
            case let .retryOutgoing(channel, text):
                return handleRetryOutgoing(channel: channel, text: text, state: &state)
            case let .messageDelivered(deliveryId):
                state.deliveredMessageIds.insert(deliveryId)
                ChatDeliveryStore.markDelivered(deliveryId)
                return .run { _ in
                    await ChatOutboxStore.shared.removeByDeliveryId(deliveryId)
                }
            case let .markOutgoingSent(id, channel):
                return updateOutgoingDelivery(state: &state, oldId: id, newId: "local-\(UUID().uuidString)", channel: channel)
            case let .markOutgoingFailed(id, channel):
                return handleMarkOutgoingFailed(id: id, channel: channel, state: &state)
            default:
                return .none
            }
        }
    }

    func handleWalletDelegateForwarding(_ action: Action) -> Effect<Action> {
        switch action {
        case .settingsTapped:
            return .send(.delegate(.openChatSettings))
        case .requestMoneyTapped:
            return .send(.delegate(.requestMoney))
        case let .payInvoiceTapped(address, amount, memo):
            return .send(.delegate(.payInvoice(address: address, amount: amount, memo: memo)))
        default:
            return .none
        }
    }

    func handleMarkOutgoingFailed(id: String, channel: String, state: inout State) -> Effect<Action> {
        let failedId = id.hasPrefix("failed-") ? id : "failed-\(id)"
        return updateOutgoingDelivery(state: &state, oldId: id, newId: failedId, channel: channel)
    }

    func directMessageReducer() -> Reduce<State, Action> {
        Reduce { state, action in
            if let effect = routeDirectTab(&state, action) { return effect }
            if let effect = routeDirectCalls(&state, action) { return effect }
            return routeDirectRest(&state, action)
        }
    }

    func handleNewDmModalAction(_ action: Action, state: inout State) -> Effect<Action> {
        switch action {
        case .newDmTapped:
            var dmState = NewDmConversation.State()
            dmState.myPublicKey = userStoredPreferences.dmPublicKey() ?? ""
            dmState.mySecretKey = userStoredPreferences.dmSecretKey() ?? ""
            let secure = ChatSecureStorage()
            if let nhid = secure.nhidDisplay?.trimmingCharacters(in: .whitespacesAndNewlines), !nhid.isEmpty {
                dmState.myNhid = nhid
            }
            dmState.myDmEpoch = secure.dmEpoch
            dmState.myNickname = state.nickname
            dmState.myContactCard = NewDmConversation.signedContactCard(nhidRoot: secure.nhidRoot, state: dmState)
            state.newDmConversation = dmState
            return .none
        case let .openContactCard(raw):
            state.selectedTab = .direct
            var dmState = NewDmConversation.State(initialPeerPublicKey: raw)
            dmState.myPublicKey = userStoredPreferences.dmPublicKey() ?? ""
            dmState.mySecretKey = userStoredPreferences.dmSecretKey() ?? ""
            let secure = ChatSecureStorage()
            if let nhid = secure.nhidDisplay?.trimmingCharacters(in: .whitespacesAndNewlines), !nhid.isEmpty {
                dmState.myNhid = nhid
            }
            dmState.myDmEpoch = secure.dmEpoch
            dmState.myNickname = state.nickname
            dmState.myContactCard = NewDmConversation.signedContactCard(nhidRoot: secure.nhidRoot, state: dmState)
            state.newDmConversation = dmState
            return loadDmContactsEffect()
        case .newDmConversation(.presented(.dismiss)):
            state.newDmConversation = nil
            return loadDmContactsEffect()
        case let .newDmConversation(.presented(.contactSaved(contact))):
            if (userStoredPreferences.dmSecretKey() ?? "").isEmpty, !contact.mySecretB58.isEmpty {
                userStoredPreferences.setDmSecretKey(contact.mySecretB58)
                userStoredPreferences.setDmPublicKey(contact.myPublicB58)
            }
            state.selectedTab = .direct
            state.selectedDmContact = contact
            state.messages = IdentifiedArrayOf(uniqueElements: state.dmMessages[contact.id] ?? [])
            return .none
        default:
            return .none
        }
    }

    func handleBootstrapMessages(_ messages: [State.Message], state: inout State) -> Effect<Action> {
        state.dagSyncCount = messages.count
        for msg in messages {
            state.channelMessages[msg.channel, default: []].append(msg)
        }
        if let selected = state.selectedChannel {
            state.messages = IdentifiedArrayOf(uniqueElements: state.channelMessages[selected.name] ?? [])
        }
        ChatHistoryStore.save(channels: state.channelMessages, dms: state.dmMessages)
        return .none
    }

    func handleTabSelected(_ tab: State.ChatTab, state: inout State) -> Effect<Action> {
        let previous = state.composerKey
        state.selectedTab = tab
        state.moveComposer(from: previous)
        if tab == .direct {
            if let nhid = ChatSecureStorage().nhidDisplay?.trimmingCharacters(in: .whitespacesAndNewlines),
               !nhid.isEmpty {
                state.myNhid = nhid
            }
            return loadDmContactsEffect()
        }
        return .none
    }

    func handleDmContactSelected(_ contact: DmContact, state: inout State) -> Effect<Action> {
        let previous = state.composerKey
        state.selectedDmContact = contact
        state.moveComposer(from: previous)
        state.messages = IdentifiedArrayOf(uniqueElements: state.dmMessages[contact.id] ?? [])
        return .run { _ in await DarkircCryptoStore.shared.clearUnread(contactId: contact.id) }
    }

    func loadDmContactsEffect() -> Effect<Action> {
        .run { send in
            let contacts = await DarkircCryptoStore.shared.allContacts()
            let convos = await DarkircCryptoStore.shared.allConversations()
            await send(.dmContactsLoaded(contacts, convos))
        }
    }

    func handlePubkeyAction(_ action: Action, state: inout State) -> Effect<Action> {
        switch action {
        case .sharePubkeyTapped:
            state.showSharePubkeyWarning = true
            return .none
        case .sharePubkeyConfirmed:
            return handleSharePubkeyConfirmed(state: &state)
        case let .dmKeypairMinted(secret, publicKey):
            guard !publicKey.isEmpty else { return .none }
            userStoredPreferences.setDmSecretKey(secret)
            userStoredPreferences.setDmPublicKey(publicKey)
            return .send(.pubkeyGenerated(publicKey))
        case .sharePubkeyCancelled:
            state.showSharePubkeyWarning = false
            return .none
        case let .pubkeyGenerated(publicKey):
            state.myDmPublicKey = publicKey
            let secure = ChatSecureStorage()
            let nhid = secure.nhidDisplay?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let nhid, !nhid.isEmpty {
                state.myNhid = nhid
            }
            let cardUri = NighthawkIdentityBridge.formatContactCard(
                nhidRoot: secure.nhidRoot,
                nhid: (nhid?.isEmpty == false) ? nhid : nil,
                dmPublicKeyB58: publicKey,
                dmEpoch: secure.dmEpoch,
                nickname: state.nickname.isEmpty ? nil : state.nickname,
                capabilities: NighthawkIdentityBridge.defaultCapabilities
            )
            let shareText = cardUri.isEmpty
                ? DarkircDmPubkeyParser.formatForSharing(publicKey)
                : cardUri
            UIPasteboard.general.setItems(
                [[UIPasteboard.typeAutomatic: shareText]],
                options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(60)]
            )
            return .none
        default:
            return .none
        }
    }

    static func isBenignSyncPhase(_ phase: String) -> Bool {
        switch phase {
        case "starting", "static_sync", "syncing_dag", "loading_history", "connected":
            return true
        default:
            return false
        }
    }

    func handleScenePhase(_ phase: ScenePhase, state: inout State) -> Effect<Action> {
        guard phase == .active else { return .none }
        let ffiStatus = darkircRuntime.status()
        let ffiPhase = darkircRuntime.connectionPhase()
        let daemonDead = (ffiStatus == "not_running" || ffiStatus == "failed")
        let uiDisconnected = (state.connectionState == .disconnected || state.connectionState == .error)
        let peerStalled = ffiPhase == "waiting_for_peers"
        let callNeedsMesh = state.callPhase == .active || state.callPhase == .outgoing || state.callPhase == .incoming
        if peerStalled && (ffiStatus == "running" || ffiStatus == "starting") {
            darkircRuntime.nudgePeers()
        }
        let shouldReconnect =
            daemonDead ||
            uiDisconnected ||
            (peerStalled && !state.connectionState.isConnected) ||
            (callNeedsMesh && !state.connectionState.isConnected && !Self.isBenignSyncPhase(ffiPhase))
        if shouldReconnect {
            restoreChatHistoryIfEmpty(&state)
            if !uiDisconnected {
                state.connectionState = .disconnected
            }
            return .send(.connectTapped)
        }
        if callNeedsMesh && !state.callMediaLinked, let peer = state.callPeer {
            let wires = NhRtcMediaController.shared.regatherIce()
            if !wires.isEmpty {
                let contact = state.dmContacts.first {
                    $0.contactLabel.caseInsensitiveCompare(peer) == .orderedSame
                }
                return dispatchCallSignals(
                    peer: peer,
                    contact: contact,
                    wires: wires,
                    state: &state
                )
            }
        }
        return .none
    }

    func handleWalletRequest(amount: String, memo: String, state: inout State) -> Effect<Action> {
        let address = state.receiveAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else {
            state.diagnosticDetail = L10n.Nighthawk.Chat.Errors.walletAddressNotReady
            return .none
        }
        let amountText = amount.trimmingCharacters(in: .whitespacesAndNewlines)
        let memoText = memo.trimmingCharacters(in: .whitespacesAndNewlines)
        state.composedMessage = PaymentRequestUri.build(
            address: address,
            amount: amountText.isEmpty ? nil : amountText,
            memo: memoText.isEmpty ? nil : memoText
        )
        return .send(.sendMessage)
    }

    func handleWalletSend(
        address: String,
        amount: String,
        memo: String,
        tip: Bool,
        state: inout State
    ) -> Effect<Action> {
        let trimmedAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedAddress.isEmpty else {
            state.diagnosticDetail = L10n.Nighthawk.Chat.Errors.enterPayAddress
            return .none
        }
        let amountText = amount.trimmingCharacters(in: .whitespacesAndNewlines)
        let typedMemo = memo.trimmingCharacters(in: .whitespacesAndNewlines)
        let memoText: String? = typedMemo.isEmpty ? (tip ? "Tip" : nil) : typedMemo
        let targetChannel: String? = state.selectedTab == .direct
            ? state.selectedDmContact?.contactLabel
            : state.selectedChannel?.name
        let receipt = ChatReceipt(
            id: UUID().uuidString,
            phase: .pending,
            amount: amountText.isEmpty ? "0" : amountText,
            address: trimmedAddress,
            memo: memoText
        )
        ChatReceiptBook.stage(receipt, targetChannel: targetChannel)
        return .send(.delegate(.payInvoice(
            address: trimmedAddress,
            amount: amountText.isEmpty ? nil : amountText,
            memo: memoText
        )))
    }

    func handleOpenNotifiedThread(_ thread: String, state: inout State) -> Effect<Action> {
        let key = thread.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return .none }
        if key.hasPrefix("#") {
            let channel = state.channels.first {
                $0.name.caseInsensitiveCompare(key) == .orderedSame
            } ?? State.Channel(name: key)
            if state.channels[id: channel.id] == nil {
                state.channels.append(channel)
            }
            return .merge(.send(.tabSelected(.channels)), .send(.channelSelected(channel)))
        }
        if let contact = state.dmContacts.first(where: {
            $0.contactLabel.caseInsensitiveCompare(key) == .orderedSame || $0.id == key
        }) {
            return .merge(.send(.tabSelected(.direct)), .send(.dmContactSelected(contact)))
        }
        return .send(.tabSelected(.direct))
    }

    func handleSharePubkeyConfirmed(state: inout State) -> Effect<Action> {
        state.showSharePubkeyWarning = false
        if let existing = userStoredPreferences.dmPublicKey()?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !existing.isEmpty {
            return .send(.pubkeyGenerated(existing))
        }
        return .run { send in
            if let keypair = DarkircContactManager.generateKeypair() {
                await send(.dmKeypairMinted(secret: keypair.secretB58, publicKey: keypair.publicB58))
            }
        }
    }
}
