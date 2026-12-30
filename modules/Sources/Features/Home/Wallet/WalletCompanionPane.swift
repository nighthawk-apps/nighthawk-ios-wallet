//
//  WalletCompanionPane.swift
//
//  Right fold of the wallet split. Empty selection is the companion hub.
//  A selected transaction shows detail plus Next Steps.
//

import ComposableArchitecture
import Generated
import Models
import SwiftUI
import UIComponents
import Utils

struct WalletCompanionPane: View {
    @Bindable var store: StoreOf<Wallet>

    var body: some View {
        ScrollView {
            if let event = store.selectedTransaction {
                selectedDetail(event)
            } else {
                companionHub
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .applyNighthawkBackground()
    }

    private var companionHub: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L10n.Nighthawk.HomeScreen.wallet)
                .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)

            syncCard

            if let address = store.walletInfo.receiveAddress?.stringEncoded, !address.isEmpty {
                receiveCard(address)
            }

            if store.walletInfo.synchronizerState.activeSyncMethod == .unifOmr {
                Text(L10n.Nighthawk.WalletCompanion.shieldedNote)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
            }
        }
        .padding(20)
    }

    private var syncCard: some View {
        let syncState = store.walletInfo.synchronizerState
        let method = syncState.activeSyncMethod
        let title: String = {
            switch method {
            case .trialDecrypt:
                return L10n.Nighthawk.WalletCompanion.trialDecrypt
            case .unifOmr:
                return L10n.Nighthawk.WalletCompanion.unifOmr
            case .unknown:
                return L10n.General.unknown
            }
        }()
        let height = syncState.latestBlockHeight
        return VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
            Text(height > 0 ? L10n.Nighthawk.WalletCompanion.blockHeight(height) : L10n.Nighthawk.WalletCompanion.waitingForHeight)
                .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
            if syncState.isOmrWindowOverflow {
                let overflowHeight = String(syncState.overflowDisplayHeight)
                Text(L10n.Nighthawk.WalletCompanion.overflowTitle(overflowHeight))
                    .captionBold(color: StealthTheme.Colors.statusWarning)
                Text(L10n.Nighthawk.WalletCompanion.overflowBody(overflowHeight))
                    .caption(color: Asset.Colors.Nighthawk.textHeader.color)
                Button(L10n.Nighthawk.WalletCompanion.overflowAction) {
                    store.send(.switchToTrialDecryptionTapped)
                }
                .buttonStyle(.nighthawkSecondary())
            } else if syncState.isOmrHalted {
                Text(L10n.Nighthawk.WalletCompanion.trialActive)
                    .caption(color: StealthTheme.Colors.statusDanger)
                Button(L10n.Nighthawk.WalletCompanion.overflowAction) {
                    store.send(.switchToTrialDecryptionTapped)
                }
                .buttonStyle(.nighthawkSecondary())
            } else if method == .unifOmr {
                Text(L10n.Nighthawk.WalletCompanion.syncedUnifOmr)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
            }
            if syncState.clueKeyStatus == .directoryFull {
                Text(L10n.Nighthawk.WalletCompanion.directoryFull)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
            } else if syncState.clueKeyStatus == .failed {
                Text(L10n.Nighthawk.WalletCompanion.clueKeyFailed)
                    .caption(color: Asset.Colors.Nighthawk.textMuted.color)
            }
            let fallback = syncState.fallbackUserMessage
            if !fallback.isEmpty && !syncState.isOmrWindowOverflow {
                Text(fallback)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .nighthawkBox(12, fill: Asset.Colors.Nighthawk.navy.color, drawnLine: Asset.Colors.Nighthawk.steelBorder.color)
    }

    private func receiveCard(_ address: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.Nighthawk.WalletCompanion.receive)
                .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
            if let image = QRCodeGenerator.generate(from: address, scale: 8) {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.none)
                    .accessibilityLabel(L10n.Nighthawk.WalletCompanion.receive)
                    .scaledToFit()
                    .frame(width: 160, height: 160)
            }
            Text(address)
                .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .nighthawkBox(12, fill: Asset.Colors.Nighthawk.navy.color, drawnLine: Asset.Colors.Nighthawk.steelBorder.color)
    }

    private func selectedDetail(_ event: WalletEvent) -> some View {
        let tx = event.transaction
        let memo = tx.textMemo?.toString()
        return VStack(alignment: .leading, spacing: 16) {
            Text(tx.isSending ? L10n.Nighthawk.Transaction.sent : L10n.Nighthawk.Transaction.received)
                .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
            Text("\(tx.drkAmount.decimalString()) \(store.tokenName)")
                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 28))
                .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
            if let date = tx.date {
                Text(date.timestamp())
                    .caption()
            }
            if let memo, !memo.isEmpty {
                Text(memo)
                    .caption(color: Asset.Colors.Nighthawk.textHeader.color)
            }
            if let address = tx.address, !address.isEmpty {
                Text(address)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                    .textSelection(.enabled)
            }
            if !tx.isNoticeOnly {
                Text(tx.id)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                    .textSelection(.enabled)
            }

            nextSteps(tx: tx, memo: memo)
        }
        .padding(20)
    }

    private func nextSteps(tx: TransactionState, memo: String?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.Nighthawk.WalletCompanion.nextSteps)
                .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
            if !tx.isNoticeOnly {
                Button(L10n.Nighthawk.WalletCompanion.copyTxId) {
                    store.send(.copyTransactionId(tx.id))
                }
                .buttonStyle(.nighthawkSecondary())
            }
            if tx.isSending, let address = tx.address, !address.isEmpty {
                Button(L10n.Nighthawk.WalletCompanion.sendAgain) {
                    store.send(.sendAgainTapped)
                }
                .buttonStyle(.nighthawkPrimary())
            }
            if let memo, !memo.isEmpty {
                Button(L10n.Nighthawk.WalletCompanion.copyMemo) {
                    store.send(.copyMemo(memo))
                }
                .buttonStyle(.nighthawkSecondary())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .nighthawkBox(12, fill: Asset.Colors.Nighthawk.navy.color, drawnLine: Asset.Colors.Nighthawk.steelBorder.color)
    }
}
