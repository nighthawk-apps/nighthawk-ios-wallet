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

@Reducer
public struct Chat {
    @ObservableState
    public struct State: Equatable {
        /// Connection state for the embedded chat daemon.
        public enum ConnectionState: Equatable {
            case disconnected
            case connecting
            case startingDaemon
            case waitingForDagSync
            case connectedDirect
            case connectedViaTor
            case connectedViaNym
            case degraded
            case error

            public var isConnected: Bool {
                switch self {
                case .connectedDirect, .connectedViaTor, .connectedViaNym:
                    return true
                default:
                    return false
                }
            }

            public var label: String {
                switch self {
                case .disconnected: return "Offline"
                case .connecting: return "Connecting…"
                case .startingDaemon: return "Starting chat…"
                case .waitingForDagSync: return "Syncing messages…"
                case .connectedDirect: return "Connected (direct)"
                case .connectedViaTor: return "Connected (Tor)"
                case .connectedViaNym: return "Connected (Nym)"
                case .degraded: return "Connection unstable"
                case .error: return "Not connected · tap Retry"
                }
            }

            public var indicatorColor: String {
                switch self {
                case .connectedDirect, .connectedViaTor, .connectedViaNym: return "green"
                case .connecting, .startingDaemon, .waitingForDagSync, .degraded: return "yellow"
                case .disconnected, .error: return "red"
                }
            }
        }

        /// Status of the embedded DarkIRC node.
        public enum EmbeddedNodeStatus: Equatable {
            case notUsed
            case starting
            case running
            case waitingForPeers
            case syncingDag
            case ready
            case missingBinary
            case failed

            public var label: String {
                switch self {
                case .notUsed: return "Not used"
                case .starting: return "Starting…"
                case .running: return "Running"
                case .waitingForPeers: return "Finding peers…"
                case .syncingDag: return L10n.Nighthawk.Chat.Status.syncingMessages
                case .ready: return L10n.Nighthawk.Chat.Status.ready
                case .missingBinary: return L10n.Nighthawk.Chat.Status.missingBinary
                case .failed: return L10n.Nighthawk.Chat.Status.failedShort
                }
            }
        }

        public struct Message: Equatable, Identifiable {
            public let id: String
            public let sender: String
            public let content: String
            public let channel: String
            public let timestamp: Date
            public let isOutgoing: Bool
            public let failedToDecrypt: Bool

            public init(
                id: String = UUID().uuidString,
                sender: String,
                content: String,
                channel: String = "",
                timestamp: Date = Date(),
                isOutgoing: Bool = false,
                failedToDecrypt: Bool = false
            ) {
                self.id = id
                self.sender = sender
                self.content = content
                self.channel = channel
                self.timestamp = timestamp
                self.isOutgoing = isOutgoing
                self.failedToDecrypt = failedToDecrypt
            }
        }

        public struct Channel: Equatable, Identifiable, Hashable {
            public let id: String
            public let name: String
            public let topic: String
            public var unreadCount: Int

            public init(
                id: String? = nil,
                name: String,
                topic: String = "",
                unreadCount: Int = 0
            ) {
                self.id = id ?? name
                self.name = name
                self.topic = topic
                self.unreadCount = unreadCount
            }

            public func hash(into hasher: inout Hasher) {
                hasher.combine(id)
            }
        }

        public enum ChatTab: String, Equatable, CaseIterable {
            case channels = "Channels"
            case direct = "Direct"
        }

        public var channels: IdentifiedArrayOf<Channel> = []
        public var selectedChannel: Channel?
        public var messages: IdentifiedArrayOf<Message> = []
        public var channelMessages: [String: [Message]] = [:]
        public var composedMessage: String = ""
        public var composerDrafts: [String: String] = [:]

        public var composerKey: String {
            selectedTab == .direct
                ? "dm:\(selectedDmContact?.id ?? "")"
                : "ch:\(selectedChannel?.id ?? "")"
        }

        mutating func moveComposer(from previous: String) {
            let next = composerKey
            guard previous != next else { return }
            if composedMessage.isEmpty {
                composerDrafts.removeValue(forKey: previous)
            } else {
                composerDrafts[previous] = composedMessage
            }
            composedMessage = composerDrafts[next] ?? ""
        }

        public var connectionState: ConnectionState = .disconnected
        public var fudNotice: String?
        public var embeddedNodeStatus: EmbeddedNodeStatus = .notUsed
        public var diagnosticDetail: String?
        public var nickname: String = DarkfiChatDefaults.persistentNickname()
        public var receiveAddress: String = ""
        public var chainTip: Int = 0
        public var lightStatusMessage: String?
        public var privacyNetwork: NighthawkSetting.PrivacyNetwork = .default
        public var dagSyncCount: Int = 0
        public var dagSyncProgress: String?
        /// Ready BLE mesh links (0 when mesh is off). Feeds the flow-sync wave like Android.
        public var meshPeerCount: Int = 0
        public var seenEventIds: Set<String> = []
        /// Delivery ids contacts acknowledged; outgoing `nhmsg:<id>` bubbles show "delivered".
        public var deliveredMessageIds: Set<String> = ChatDeliveryStore.load()

        public var selectedTab: ChatTab = .channels
        public var dmContacts: [DmContact] = []
        public var dmConversations: [DmConversation] = []
        public var selectedDmContact: DmContact?
        public var dmMessages: [String: [Message]] = [:]
        @Presents public var newDmConversation: NewDmConversation.State?
        public var showSharePubkeyWarning: Bool = false
        public var myDmPublicKey: String?
        public var myNhid: String?
        public enum CallPhase: String, Equatable, Sendable {
            case outgoing
            case incoming
            case active
            case ended
        }
        public var callPhase: CallPhase?
        public var callPeer: String?
        public var callId: String = ""
        public var callVideo: Bool = false
        public var callPeerRinging: Bool = false
        public var callMuted: Bool = false
        public var callVideoEnabled: Bool = false
        public var callLocalDtlsFpHex: String = ""
        public var callRemoteUfrag: String = ""
        public var callRemoteDtlsFpHex: String = ""
        public var callRemoteCandidates: [NhCallIceCandidate] = []
        public var callSasCode: String?
        public var callIcePolicySummary: String = NhCallIceConfig.relayMissingSummary
        public var terminatedCallIds: Set<String> = []
        /// Remote ICE candidates that arrived before their offer (DAG order is not send order).
        public var earlyCallCandidates = EarlyCallCandidateBuffer()
        /// Reflects live `BlackhawkRtc.CallEngine` DTLS-SRTP media link state.
        public var callMediaLinked: Bool = false
        /// Notification Answer tapped before the offer was absorbed (cold launch / resume);
        /// applied when the offer arrives, if still fresh.
        public var pendingNotificationAnswerAt: Date?

        public struct PendingCallSignal: Equatable, Sendable {
            public let peer: String
            public let wire: String
            public let callId: String
            public let isTerminal: Bool
        }
        public var pendingCallSignals: [PendingCallSignal] = []

        public init() {
            let defaults = DarkfiChatDefaults.defaultPublicChannels.map { name in
                Channel(
                    name: name,
                    topic: DarkfiChatDefaults.defaultChannelTopics[name] ?? ""
                )
            }
            self.channels = IdentifiedArrayOf(uniqueElements: defaults)
            self.selectedChannel = defaults.first
        }
    }

    public enum Action: BindableAction, Equatable {
        case binding(BindingAction<State>)
        case onAppear
        case connectTapped
        case retryTapped
        case disconnectTapped
        case connectionStateChanged(State.ConnectionState)
        case privacyNetworkChanged(NighthawkSetting.PrivacyNetwork)
        case fudOfferTapped(String, meshOn: Bool)
        case dismissFudNotice
        case embeddedNodeStatusChanged(State.EmbeddedNodeStatus)
        case channelSelected(State.Channel)
        case sendMessage
        case messageReceived(State.Message)
        /// A contact acknowledged the DM blackhawk gave this delivery id.
        case messageDelivered(String)
        case removeOptimisticMessage(id: String, channel: String)
        case removeOptimisticDm(id: String, contactId: String)
        case bootstrapMessagesReceived([State.Message])
        case ircBridgeError(String)
        case dagSyncStatusUpdate(String?)
        case meshPeerCountChanged(Int)
        case scenePhaseChanged(ScenePhase)
        case tabSelected(State.ChatTab)
        case newDmTapped
        case openContactCard(String)
        case newDmConversation(PresentationAction<NewDmConversation.Action>)
        case dmContactSelected(DmContact)
        case dmContactsLoaded([DmContact], [DmConversation])
        case dmBackTapped
        case deleteDmContactTapped(DmContact)
        case audioCallTapped
        case videoCallTapped
        case answerCallTapped
        case answerCallAudioOnlyTapped
        case answerCallFromNotification
        case incomingRingTimedOut(callId: String)
        case declineCallTapped
        case endCallTapped
        case toggleCallMuteTapped
        case toggleCallVideoTapped
        case dismissCallBannerTapped
        case openCallThreadTapped
        case callMediaStateUpdated(callId: String, mediaLinked: Bool, sasCode: String?)
        case sendCallSignalWires(peer: String, wires: [String])
        case queueCallSignal(peer: String, wire: String)
        case sharePubkeyTapped
        case sharePubkeyConfirmed
        case sharePubkeyCancelled
        case dmKeypairMinted(secret: String, publicKey: String)
        case pubkeyGenerated(String)
        case dmMessageReceived(String, State.Message)
        case settingsTapped
        case requestMoneyTapped
        case payInvoiceTapped(address: String, amount: String?, memo: String?)
        case walletRequest(amount: String, memo: String)
        case walletSend(address: String, amount: String, memo: String, tip: Bool)
        case postBroadcastedReceipt(ChatReceipt, channel: String?)
        case openNotifiedThread(String)
        case retryOutgoing(channel: String, text: String)
        case markOutgoingSent(id: String, channel: String)
        case markOutgoingFailed(id: String, channel: String)
        case delegate(Delegate)

        public enum Delegate: Equatable {
            case openChatSettings
            case requestMoney
            case payInvoice(address: String, amount: String?, memo: String?)
        }
    }

    enum CancelID { case readLoop, connection, callMedia, incomingRingTimeout, outboxResend }

    @Dependency(\.userStoredPreferences) var userStoredPreferences
    @Dependency(\.continuousClock) var clock
    @Dependency(\.darkircRuntime) var darkircRuntime

    public var body: some ReducerOf<Self> {
        BindingReducer()

        lifecycleReducer()
        channelMessagingReducer()
        walletAndDeliveryReducer()
        directMessageReducer()
            .ifLet(\.$newDmConversation, action: \.newDmConversation) {
                NewDmConversation()
            }
    }

    public init() {}
}

// MARK: - Modular Sub-Reducers
private extension Chat {
    func lifecycleReducer() -> Reduce<State, Action> {
        Reduce { state, action in
            switch action {
            case .onAppear:
                state.privacyNetwork = SessionPrivacyOverride.resolved(
                    stored: userStoredPreferences.walletPrivacyNetwork()
                )
                if let nhid = ChatSecureStorage().nhidDisplay?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !nhid.isEmpty {
                    state.myNhid = nhid
                }
                restoreChatHistoryIfEmpty(&state)
                let contactsFx = loadDmContactsEffect()
                return state.connectionState == .disconnected
                    ? .merge(contactsFx, .send(.connectTapped))
                    : contactsFx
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
                return .run { _ in
                    ChatDeliveryStore.markDelivered(deliveryId)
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
            case .audioCallTapped:
                return placeCall(video: false, state: &state)
            case .videoCallTapped:
                return placeCall(video: true, state: &state)
            case .answerCallTapped:
                return answerCall(withVideo: nil, state: &state)
            case .answerCallAudioOnlyTapped:
                return answerCall(withVideo: false, state: &state)
            case let .incomingRingTimedOut(callId):
                return handleIncomingRingTimeout(callId: callId, state: &state)
            case .answerCallFromNotification:
                if state.callPhase == .incoming {
                    state.pendingNotificationAnswerAt = nil
                    return answerCall(withVideo: nil, state: &state)
                }
                if state.callPhase == nil || state.callPhase == .ended {
                    state.pendingNotificationAnswerAt = Date()
                }
                return .none
            case .declineCallTapped:
                return declineCall(state: &state)
            case .endCallTapped:
                return endCall(state: &state)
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
            case .dismissCallBannerTapped:
                if state.callPhase == .ended {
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
                return .none
            case .openCallThreadTapped:
                guard let peer = state.callPeer else { return .none }
                return .send(.openNotifiedThread(peer))
            case let .callMediaStateUpdated(callId, mediaLinked, sasCode):
                if mediaLinked {
                    NighthawkSounds.stopRing()
                    ChatNotificationRouter.cancelCallAlert()
                }
                if state.callId == callId && state.callPhase != nil && state.callPhase != .ended {
                    state.callMediaLinked = mediaLinked
                    if let sasCode, !sasCode.isEmpty {
                        state.callSasCode = sasCode
                    }
                }
                return .none
            case let .sendCallSignalWires(peer, wires):
                let contact = state.dmContacts.first {
                    $0.contactLabel.caseInsensitiveCompare(peer) == .orderedSame
                }
                return dispatchCallSignals(
                    peer: peer,
                    contact: contact,
                    wires: wires,
                    state: &state
                )
            case let .queueCallSignal(peer, wire):
                enqueuePendingCallSignal(peer: peer, wire: wire, state: &state)
                return .none
            case let .dmContactSelected(contact):
                return handleDmContactSelected(contact, state: &state)
            case let .dmContactsLoaded(contacts, convos):
                state.dmContacts = contacts
                state.dmConversations = convos
                return .none
            case .sharePubkeyTapped, .sharePubkeyConfirmed, .sharePubkeyCancelled, .dmKeypairMinted, .pubkeyGenerated:
                return handlePubkeyAction(action, state: &state)
            case let .dmMessageReceived(contactId, message):
                return handleDmMessageReceived(contactId: contactId, message: message, state: &state)
            default:
                return .none
            }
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
