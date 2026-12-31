//
//  TransactionDetail.swift
//
//
//  Created by Matthew Watt on 7/14/23.
//

import ComposableArchitecture
import DerivationTool
import DiskSpaceChecker
import Foundation
import Generated
import Models
import Pasteboard
import SDKSynchronizer
import UIComponents
import UIKit
import UserPreferencesStorage
import Utils

@Reducer
public struct TransactionDetail {
    private enum CancelId { case timer }

    @ObservableState
    public struct State: Equatable {
        @CasePathable
        public enum Toast: Equatable {
            case replyToCopied
        }

        @Presents public var alert: AlertState<Action.Alert>?
        public var toast: Toast?
        public var latestMinedHeight: BlockHeight? = .zero
        public var requiredTransactionConfirmations: Int = .zero
        public var walletEvent: WalletEvent
        public var networkType: String
        public var latestFiatPrice: Double?
        public var isLoaded = false
        /// Decrypted payment memo from Rust core (retrieved on appear)
        public var decryptedMemo: String?
        /// Recipient address from Rust core (retrieved on appear)
        public var recipientAddress: String?

        public var address: String? { walletEvent.transaction.address }
        public var confirmations: BlockHeight { walletEvent.transaction.confirmationsWith(latestMinedHeight) }
        public var date: Date? {
            guard let timestamp = walletEvent.timestamp else { return nil }

            return Date(timeIntervalSince1970: timestamp)
        }
        public var fee: DrkAmount { walletEvent.transaction.fee }
        public var id: String { walletEvent.id }
        public var isNoticeOnly: Bool { walletEvent.transaction.isNoticeOnly }
        public var isSending: Bool { walletEvent.transaction.isSending }
        public var memo: Memo? { walletEvent.transaction.textMemo }
        public var minedHeight: BlockHeight? { walletEvent.transaction.minedHeight }
        public var shielded: Bool { walletEvent.transaction.shielded }
        public var status: TransactionState.Status { walletEvent.transaction.status }
        public var syncMethod: DarkfiSyncMethod { walletEvent.transaction.syncMethod }
        public var viewOnlineURL: URL? { walletEvent.transaction.viewOnlineURL(for: networkType) }
        public var drkAmount: DrkAmount { walletEvent.transaction.drkAmount }
        public var preferredCurrency: NighthawkSetting.FiatCurrency = .off
        public var fiatConversion: (NighthawkSetting.FiatCurrency, Double)? {
            if let latestFiatPrice, preferredCurrency != .off {
                (preferredCurrency, latestFiatPrice)
            } else {
                nil
            }
        }

        public var tokenName: String {
            return "DRK"
        }

        public init(
            walletEvent: WalletEvent,
            networkType: String = DarkfiNetwork.activeLabel,
            latestFiatPrice: Double?
        ) {
            self.walletEvent = walletEvent
            self.networkType = networkType
            self.latestFiatPrice = latestFiatPrice
        }
    }

    public enum Action: BindableAction, Equatable {
        case alert(PresentationAction<Alert>)
        case binding(BindingAction<State>)
        case copyReplyTo
        case delegate(Delegate)
        case onAppear
        case memoLoaded(String?)
        case mined(TransactionState)
        case recipientLoaded(String?)
        case sendAgainTapped
        case synchronizerStateChanged(SynchronizerState)
        case warnBeforeLeavingApp(URL?)

        public enum Alert: Equatable {
            case openBlockExplorer(URL?)
        }

        public enum Delegate: Equatable {
            case handleDiskFull
            case sendAgain(recipient: String, amount: DrkAmount)
        }
    }

    @Dependency(\.derivationTool) var derivationTool
    @Dependency(\.diskSpaceChecker) var diskSpaceChecker
    @Dependency(\.dismiss) var dismiss
    @Dependency(\.mainQueue) var mainQueue
    @Dependency(\.pasteboard) var pasteboard
    @Dependency(\.sdkSynchronizer) var sdkSynchronizer
    @Dependency(\.userStoredPreferences) var userStoredPreferences

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case let .alert(.presented(.openBlockExplorer(blockExplorerURL))):
                if let url = blockExplorerURL {
                    UIApplication.shared.open(url, options: [:], completionHandler: nil)
                }
                return .none
            case .alert(.dismiss):
                return .none
            case .alert:
                return .none
            case .binding:
                return .none
            case .copyReplyTo:
                let memo = state.decryptedMemo ?? state.memo?.toString()
                if !state.isSending, let memo, !memo.isEmpty {
                    if let address = Self.replyToAddress(in: memo),
                       derivationTool.isDarkFiAddress(address, state.networkType) {
                        pasteboard.setString(address.redacted)
                        state.toast = .replyToCopied
                    }
                }
                return .none
            case .delegate:
                return .none
            case .onAppear:
                state.preferredCurrency = userStoredPreferences.fiatCurrency()
                state.isLoaded = sdkSynchronizer.latestState().syncStatus.isSynced
                state.latestMinedHeight = sdkSynchronizer.latestState().latestBlockHeight
                state.requiredTransactionConfirmations = 10
                let isNoticeOnly = state.isNoticeOnly
                let txHash = state.id
                if diskSpaceChecker.hasEnoughFreeSpaceForSync() {
                    var effects: [Effect<Action>] = [
                        .publisher {
                            sdkSynchronizer.stateStream()
                                .throttle(for: .seconds(0.2), scheduler: mainQueue, latest: true)
                                .map(Action.synchronizerStateChanged)
                        }
                        .cancellable(id: CancelId.timer, cancelInFlight: true)
                    ]
                    if !isNoticeOnly {
                        effects.append(
                            .run { send in
                                let memo = try? await sdkSynchronizer.getTransactionMemo(txHash)
                                await send(.memoLoaded(memo))
                            }
                        )
                        effects.append(
                            .run { send in
                                let recipient = try? await sdkSynchronizer.getTransactionRecipient(txHash)
                                await send(.recipientLoaded(recipient))
                            }
                        )
                    }
                    return .merge(effects)
                } else {
                    return .run { send in
                        await send(.delegate(.handleDiskFull))
                        await self.dismiss()
                    }
                }
            case let .memoLoaded(memo):
                state.decryptedMemo = memo
                return .none
            case let .mined(transaction):
                state.walletEvent = WalletEvent(transaction: transaction)
                return .none
            case let .recipientLoaded(recipient):
                state.recipientAddress = recipient
                return .none
            case .sendAgainTapped:
                guard state.isSending else { return .none }
                let resolved = (state.recipientAddress?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap {
                    $0.isEmpty ? nil : $0
                } ?? state.address
                guard let recipient = resolved, !recipient.isEmpty else { return .none }
                let amount = max(abs(state.drkAmount) - state.fee, 0)
                return .send(.delegate(.sendAgain(recipient: recipient, amount: amount)))
            case .synchronizerStateChanged(let latestState):
                guard latestState.syncStatus == .upToDate else { return .none }
                let isNewBlock = state.latestMinedHeight != latestState.latestBlockHeight
                state.isLoaded = true
                state.latestMinedHeight = latestState.latestBlockHeight
                guard isNewBlock, state.minedHeight == nil else { return .none }
                // The screen opens right after sending. Show the block once it is there.
                return .run { [id = state.id] send in
                    let overviews = (try? await sdkSynchronizer.getAllTransactions()) ?? []
                    if let mined = overviews.first(where: { $0.rawId == id && $0.minedHeight != nil }) {
                        await send(.mined(TransactionState(from: mined)))
                    }
                }
            case .warnBeforeLeavingApp(let blockExplorerURL):
                state.alert = AlertState.warnBeforeLeavingApp(blockExplorerURL)
                return .none
            }
        }
        .ifLet(\.$alert, action: \.alert)
    }

    public init () {}

    /// Address after a reply-to prefix in any shipped language, or English.
    static func replyToAddress(in memo: String) -> String? {
        ReplyToMemo.address(in: memo)
    }
}

// MARK: Alerts

extension AlertState where Action == TransactionDetail.Action.Alert {
    public static func warnBeforeLeavingApp(_ blockExplorerURL: URL?) -> AlertState {
        AlertState {
            TextState(L10n.Nighthawk.TransactionDetails.leavingWallet)
        } actions: {
            ButtonState(action: .openBlockExplorer(blockExplorerURL)) {
                TextState(L10n.Nighthawk.TransactionDetails.viewTxDetails)
            }
            ButtonState(role: .cancel) {
                TextState(L10n.General.cancel)
            }
        } message: {
            TextState(L10n.Nighthawk.TransactionDetails.leavingWarning(blockExplorerURL?.host() ?? ""))
        }
    }
}
