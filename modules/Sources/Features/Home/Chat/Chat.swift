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
import SDKSynchronizer
import SubsonicClient
import SwiftUI
import UIKit
import UserPreferencesStorage
import Utils
import WalletStorage

@Reducer
public struct Chat {
    public enum Action: BindableAction, Equatable {
        case binding(BindingAction<State>)
        case onAppear
        case connectTapped
        case retryTapped
        case disconnectTapped
        case connectionStateChanged(State.ConnectionState)
        case restartRequested
        case restartNotification(UInt64)
        case fudOfferTapped(String, meshOn: Bool)
        case dismissFudNotice
        case embeddedNodeStatusChanged(State.EmbeddedNodeStatus)
        case channelSelected(State.Channel)
        case sendMessage
        case messageReceived(State.Message)
        /// A contact acknowledged the DM blackhawk gave this delivery id.
        case messageDelivered(String)
        case ircBridgeError(String)
        case dagSyncStatusUpdate(String?)
        case meshPeerCountChanged(Int)
        case scenePhaseChanged(ScenePhase)
        /// The chat page came on screen in the active app, or left it.
        case threadShown(Bool)
        /// The newest message on screen.
        case messageSeen(String)
        case saveReadMarks
        case tabSelected(State.ChatTab)
        case newDmTapped
        case openContactCard(String)
        case newDmConversation(PresentationAction<NewDmConversation.Action>)
        case dmContactSelected(DmContact)
        case dmContactsLoaded([DmContact], [DmConversation])
        case dmBackTapped
        case deleteDmContactTapped(DmContact)
        case dmContactRemoved(id: String)
        case audioCallTapped
        case videoCallTapped
        case answerCallTapped
        case answerCallAudioOnlyTapped
        case answerCallFromNotification(peer: String?)
        case incomingRingTimedOut(callId: String)
        case declineCallTapped
        case endCallTapped
        case toggleCallMuteTapped
        case toggleCallVideoTapped
        case dismissCallBannerTapped
        case openCallThreadTapped
        case callEvent(callId: String, NhCallEvent)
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
        case postBroadcastedReceipt(ChatReceipt, contactLabel: String)
        case shareClueKeyConfirmed(DmContact)
        case paymentRequestDelivered(label: String, address: String)
        case queuedPaymentRequestDelivered(channel: String, text: String)
        case shareClueKeyFinished(String)
        case dismissWalletFrameFeedback
        case sendPaymentNotice(contactLabel: String, txHash: String)
        case paymentNoticeSendFailed(String)
        case resolvePaymentNotice(messageId: String, rawFrame: String)
        case paymentNoticeResolved(messageId: String, State.ResolvedPaymentNotice)
        case refreshPaymentNotices(includeTerminal: Bool)
        case rescanForMissedNoticeTapped
        case openNotifiedThread(String)
        case retryOutgoing(channel: String, text: String)
        case markOutgoingSent(id: String, channel: String)
        case markOutgoingFailed(id: String, channel: String)
        case delegate(Delegate)

        public enum Delegate: Equatable {
            case openChatSettings
            case requestMoney
            /// `receiptFor` is the private contact who hears about the payment once it is out.
            case payInvoice(address: String, amount: String?, memo: String?, receiptFor: String?)
            case rescanForMissedNotice
        }
    }

    enum CancelID { case readLoop, connection, incomingRingTimeout, outboxResend, readMarks }

    @Dependency(\.userStoredPreferences) var userStoredPreferences
    @Dependency(\.continuousClock) var clock
    @Dependency(\.date) var date
    @Dependency(\.darkircRuntime) var darkircRuntime
    @Dependency(\.callMedia) var callMedia
    @Dependency(\.sdkSynchronizer) var sdkSynchronizer

    public var body: some ReducerOf<Self> {
        BindingReducer()

        lifecycleReducer()
        channelMessagingReducer()
        walletAndDeliveryReducer()
        walletFramesReducer()
        directMessageReducer()
            .ifLet(\.$newDmConversation, action: \.newDmConversation) {
                NewDmConversation()
            }
        readMarkReducer()
    }

    public init() {}
}

// MARK: - Modular Sub-Reducers
