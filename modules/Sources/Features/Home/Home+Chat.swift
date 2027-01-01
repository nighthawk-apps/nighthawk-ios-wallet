//
//  Home+Chat.swift
//
//  Forwards chat chrome actions (settings / request) out of the Chat tab.
//

import ComposableArchitecture
import Foundation
import Models
import Receive
import SendFlow
import Utils

extension Home {
    @ReducerBuilder<State, Action>
    func chatReducer() -> some ReducerOf<Self> {
        chatDelegateReducer()
    }

    private func chatDelegateReducer() -> Reduce<Home.State, Home.Action> {
        Reduce { state, action in
            switch action {
            case let .transfer(.destination(.presented(.send(.sendTransactionSuccess(transaction))))):
                return postReceipt(of: transaction, state: &state)
            case .transfer(.destination(.dismiss)),
                .transfer(.destination(.presented(.send(.closeButtonTapped)))),
                .transfer(.destination(.presented(.send(.path(.element(id: _, action: .failed(.delegate(.cancelTransaction)))))))):
                state.chatPayment = nil
                return .none
            case let .chat(.delegate(delegateAction)):
                switch delegateAction {
                case .openChatSettings:
                    return .send(.delegate(.openChatSettings))
                case .requestMoney:
                    state.transfer.destination = .request(
                        .init(
                            address: state.walletInfo.receiveAddress?.stringEncoded ?? "",
                            showCloseButton: processInfo.isiOSAppOnMac()
                        )
                    )
                    return .none
                case let .payInvoice(address, amount, memo, receiptFor):
                    state.chatPayment = receiptFor.map { label in
                        let supports = state.chat.dmContacts.first {
                            $0.contactLabel.caseInsensitiveCompare(label) == .orderedSame
                        }?.supportsWalletFrames ?? false
                        return .init(address: address, contactLabel: label, supportsWalletFrames: supports)
                    }
                    var sendState = SendFlow.State(
                        latestFiatPrice: state.walletInfo.latestFiatPrice,
                        showCloseButton: processInfo.isiOSAppOnMac()
                    )
                    sendState.spendableBalance = state.walletInfo.balance
                    sendState.receiveAddress = state.walletInfo.receiveAddress
                    sendState.recipient = address
                    if let amount, !amount.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        sendState.amountToSendInput = amount
                    }
                    if let memo, !memo.isEmpty {
                        sendState.memo = memo.redacted
                    }
                    state.transfer.destination = .send(sendState)
                    return .none
                case .rescanForMissedNotice:
                    return .concatenate(
                        .run { _ in sdkSynchronizer.setUnifomrV4Enabled(false) },
                        rescan()
                    )
                }
            case .alert,
                .autoRetryCompleted,
                .binding,
                .cancelSynchronizerUpdates,
                .cantStartSync,
                .chat,
                .delegate,
                .destination,
                .fetchLatestFiatPrice,
                .daoHub,
                .latestFiatResponse,
                .listenForSynchronizerUpdates,
                .onAppear,
                .rescanDone,
                .settings,
                .synchronizerStateChanged,
                .tabSelected,
                .transfer,
                .updateWalletEvents,
                .tokenBalancesLoaded,
                .receiveAddressLoaded,
                .receiveAddressGenerated,
                .receiveAddressGenerationFailed,
                .wallet:
                return .none
            }
        }
    }

    /// Tells the contact what was really sent. Another recipient or token was not their payment.
    private func postReceipt(of transaction: TransactionState, state: inout Home.State) -> Effect<Home.Action> {
        guard let payment = state.chatPayment,
              case let .send(sendState) = state.transfer.destination
        else { return .none }
        state.chatPayment = nil
        guard sendState.isNativeDrkSelected, sendState.recipient == payment.address else { return .none }
        if payment.supportsWalletFrames {
            return .send(.chat(.sendPaymentNotice(contactLabel: payment.contactLabel, txHash: transaction.id)))
        }
        let receipt = ChatReceipt(
            id: UUID().uuidString,
            phase: .broadcasted,
            amount: sendState.amountToSend.inputDecimalString(),
            address: payment.address,
            memo: sendState.memo?.data,
            txId: transaction.id
        )
        return .send(.chat(.postBroadcastedReceipt(receipt, contactLabel: payment.contactLabel)))
    }
}
