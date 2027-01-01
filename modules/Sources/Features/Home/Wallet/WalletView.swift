//
//  WalletView.swift
//  stealth
//
//  Created by Matthew Watt on 5/5/23.
//

import Addresses
import ComposableArchitecture
import Generated
import SDKSynchronizer
import SwiftUI
import TransactionDetail
import UIComponents
import Utils

@MainActor
public struct WalletView: View {
    @Bindable var store: StoreOf<Wallet>
    @State private var balancePage: BalanceView.ViewType?
    @State private var dismissedReorgMessage: String?

    @Environment(\.nighthawkUsesCompanionPane) private var usesCompanionPane

    public var body: some View {
        NighthawkSplitContainer {
            walletColumn
        } secondary: {
            WalletCompanionPane(store: store)
        }
    }

    private var walletColumn: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                // Clears the overlaid QR / Scan stack (top inset matches trailing = 25).
                Color.clear.frame(height: 25 + 88)
                syncStatusDot
                    .padding(.top, 8)
                    .padding(.bottom, 8)
                omrStatusBanners
                stalenessOrErrorBanner
                reorgRecoveryBanner
                // Balance sits in the space under the status dot.
                balanceTabsView
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                walletActionRow
                    .padding(.horizontal, 25)
                    .padding(.bottom, 8)
                customTokensSection
                latestWalletEvents
            }

            walletHeader
                .zIndex(1)

            // QR actions stay in the top inset.
            qrCodeButtons
                .zIndex(1)
        }
        .applyNighthawkBackground()
        .onAppear { store.send(.refreshPreferences) }
    }

    public init(store: StoreOf<Wallet>) {
        self.store = store
    }
}

private extension WalletView {
    var syncState: SynchronizerState {
        store.walletInfo.synchronizerState
    }

    var isStaleSyncWarning: Bool {
        guard let msg = syncState.lightStatusMessage?.lowercased(), !msg.isEmpty else {
            return false
        }
        return msg.contains("not reached darkfid")
            || msg.contains("stale")
            || msg.contains("unreachable")
            || msg.contains("disconnected")
            || msg.contains("failed")
            || msg.contains("error")
    }

    var isUnreachableError: Bool {
        if case .error = store.walletInfo.synchronizerStatusSnapshot.syncStatus {
            return true
        }
        guard let msg = syncState.lightStatusMessage?.lowercased() else { return false }
        return msg.contains("unreachable") || msg.contains("connection refused") || msg.contains("error")
    }

    /// Green ONLY when lightwalletd has a live session, sync status is upToDate,
    /// and there is no stale-tip / darkfid reachability warning.
    var isHonestlySynced: Bool {
        syncState.lightwalletdConnected
            && store.walletInfo.synchronizerStatusSnapshot.syncStatus == .upToDate
            && !isStaleSyncWarning
    }

    var syncStatusDot: some View {
        StatusDot(color: syncStatusColor, size: 14)
            .accessibilityLabel(syncStatusAccessibilityLabel)
    }

    var syncStatusColor: Color {
        switch store.walletInfo.synchronizerStatusSnapshot.syncStatus {
        case .upToDate:
            if isHonestlySynced {
                return StealthTheme.Colors.statusSuccess
            }
            return isUnreachableError ? StealthTheme.Colors.statusDanger : StealthTheme.Colors.statusWarning
        case .syncing, .unprepared:
            return StealthTheme.Colors.statusWarning
        case .error:
            return StealthTheme.Colors.statusDanger
        case .stopped:
            return Asset.Colors.Nighthawk.parmaviolet.color
        }
    }

    var syncStatusAccessibilityLabel: String {
        let blockHeight = syncState.latestBlockHeight
        switch store.walletInfo.synchronizerStatusSnapshot.syncStatus {
        case .upToDate:
            if !isHonestlySynced {
                return syncState.lightStatusMessage ?? L10n.Nighthawk.WalletTab.syncStale
            }
            return L10n.Nighthawk.WalletTab.syncedBlock(blockHeight)
        case let .syncing(progress):
            let percent = Int((progress * 100).rounded())
            return blockHeight > 0
                ? L10n.Nighthawk.WalletTab.syncingBlock(percent, blockHeight)
                : L10n.Nighthawk.WalletTab.syncingPercent(percent)
        case .unprepared:
            return L10n.Nighthawk.Sync.Message.unprepared
        case .error:
            return L10n.Nighthawk.WalletTab.syncError
        case .stopped:
            return L10n.Nighthawk.WalletTab.syncStopped
        }
    }

    @ViewBuilder
    var omrStatusBanners: some View {
        if syncState.isOmrWindowOverflow {
            let height = String(syncState.overflowDisplayHeight)
            omrAlertCard(
                title: L10n.Nighthawk.WalletCompanion.overflowTitle(height),
                body: L10n.Nighthawk.WalletCompanion.overflowBody(height),
                accent: StealthTheme.Colors.statusWarning,
                identifier: "nighthawk.wallet.omrOverflowBanner"
            )
        } else if syncState.isOmrHalted {
            let body = syncState.fallbackUserMessage.trimmingCharacters(in: .whitespacesAndNewlines)
            omrAlertCard(
                title: L10n.Nighthawk.WalletCompanion.trialActive,
                body: body.isEmpty ? nil : body,
                accent: StealthTheme.Colors.statusDanger,
                identifier: "nighthawk.wallet.omrHaltedBanner"
            )
        }
        if syncState.clueKeyStatus == .directoryFull {
            omrInfoBanner(
                text: L10n.Nighthawk.WalletCompanion.directoryFull,
                icon: "info.circle.fill",
                color: Asset.Colors.Nighthawk.parmaviolet.color,
                identifier: "nighthawk.wallet.directoryFullBanner"
            )
        } else if syncState.clueKeyStatus == .failed {
            omrInfoBanner(
                text: L10n.Nighthawk.WalletCompanion.clueKeyFailed,
                icon: "exclamationmark.circle",
                color: Asset.Colors.Nighthawk.textMuted.color,
                identifier: "nighthawk.wallet.clueKeyFailedHint"
            )
        }
    }

    func omrAlertCard(title: String, body: String?, accent: Color, identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .captionBold(color: accent)
            if let body, !body.isEmpty {
                Text(body)
                    .caption(color: Asset.Colors.Nighthawk.textHeader.color)
                    .multilineTextAlignment(.leading)
            }
            Button(L10n.Nighthawk.WalletCompanion.overflowAction) {
                store.send(.switchToTrialDecryptionTapped)
            }
            .buttonStyle(.nighthawkSecondary())
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .nighthawkBox(8, fill: accent.opacity(0.14), line: accent.opacity(0.45))
        .padding(.horizontal, 25)
        .padding(.bottom, 6)
        .accessibilityIdentifier(identifier)
    }

    func omrInfoBanner(text: String, icon: String, color: Color, identifier: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundColor(color)
            Text(text)
                .caption(color: color)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .nighthawkBox(8, fill: color.opacity(0.1), line: color.opacity(0.35))
        .padding(.horizontal, 25)
        .padding(.bottom, 6)
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder
    var stalenessOrErrorBanner: some View {
        let statusMessage = syncState.lightStatusMessage?.trimmingCharacters(in: .whitespacesAndNewlines)
        let status = store.walletInfo.synchronizerStatusSnapshot.syncStatus
        let shouldShow = !syncState.isOmrHalted
            && (isStaleSyncWarning
                || (!syncState.lightwalletdConnected && (status == .upToDate || status == .unprepared)))
        if shouldShow {
            let text = (statusMessage?.isEmpty == false ? statusMessage : nil)
                ?? L10n.Nighthawk.WalletTab.unreachableBanner
            let accent = isUnreachableError ? StealthTheme.Colors.statusDanger : StealthTheme.Colors.statusWarning
            HStack(spacing: 8) {
                Image(systemName: isUnreachableError ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 13))
                    .foregroundColor(accent)
                Text(text)
                    .caption(color: accent)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .nighthawkBox(8, fill: accent.opacity(0.14), line: accent.opacity(0.45))
            .padding(.horizontal, 25)
            .padding(.bottom, 6)
            .accessibilityIdentifier("nighthawk.wallet.stalenessBanner")
        }
    }

    @ViewBuilder
    var reorgRecoveryBanner: some View {
        let msg = syncState.fallbackUserMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        if syncState.fallbackReason == "Reorg", !msg.isEmpty, dismissedReorgMessage != msg {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                    .font(.system(size: 14))
                    .foregroundColor(StealthTheme.Colors.statusWarning)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.Nighthawk.WalletTab.reorgTitle)
                        .captionBold(color: StealthTheme.Colors.statusWarning)
                    Text(msg)
                        .caption(color: Asset.Colors.Nighthawk.textHeader.color)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Button {
                    dismissedReorgMessage = msg
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.General.close)
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("nighthawk.wallet.reorgDismiss")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .nighthawkBox(
                8,
                fill: StealthTheme.Colors.statusWarning.opacity(0.14),
                line: StealthTheme.Colors.statusWarning.opacity(0.5)
            )
            .padding(.horizontal, 25)
            .padding(.bottom, 6)
            .accessibilityIdentifier("nighthawk.wallet.reorgBanner")
        }
    }

    var walletHeader: some View {
        HStack {
            if WalletNetworkBadge.showsTestnetPill(network: DarkfiNetwork.active()) {
                Text(L10n.Nighthawk.WalletTab.testnetBadge)
                    .font(.custom(FontFamily.PulpDisplay.medium.name, size: 11, relativeTo: .caption2))
                    .foregroundColor(Asset.Colors.Nighthawk.textMuted.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .nighthawkPill(line: Asset.Colors.Nighthawk.steelBorderMuted.color)
                    .accessibilityLabel(L10n.Nighthawk.WalletTab.testnetBadge)
                    .accessibilityAddTraits(.isStaticText)
                    .accessibilityIdentifier("nighthawk.wallet.testnetBadge")
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 25)
        .padding(.leading, 25)
        .padding(.trailing, 88)
    }

    var qrCodeButtons: some View {
        // Receive QR stacked above Scan on the top-right (Scan stays in its prior slot).
        VStack(alignment: .trailing, spacing: 0) {
            Button(action: { store.send(.viewAddressesTapped) }) {
                Asset.Assets.Icons.Nighthawk.nhQrCode.image
                    .resizable()
                    .renderingMode(.template)
                    .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                    .frame(width: 24, height: 24)
                    .scaledToFit()
                    .frame(width: 44, height: 44, alignment: .topTrailing)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(L10n.Nighthawk.WalletTab.Addresses.receiveAddress)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("nighthawk.wallet.viewAddresses")

            if store.showScanButton {
                Button(action: { store.send(.scanPaymentRequestTapped) }) {
                    Asset.Assets.Icons.Nighthawk.boxedQrCode.image
                        .resizable()
                        .renderingMode(.template)
                        .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                        .frame(width: 24, height: 24)
                        .scaledToFit()
                        .frame(width: 44, height: 44, alignment: .topTrailing)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(L10n.Nighthawk.TransferTab.Send.scanCode)
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("nighthawk.wallet.scan")
            }
        }
        .frame(maxWidth: .infinity, alignment: .topTrailing)
        // Standard screen margin. Top matches the trailing inset.
        .padding(.top, 25)
        .padding(.trailing, 25)
        .environment(\.layoutDirection, .leftToRight)
    }

    var balanceTabsView: some View {
        VStack {
            Spacer(minLength: 0)
            tabs
                .transaction { transaction in
                    transaction.animation = nil
                }
            tabIndicators
            Spacer(minLength: 0)
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder
    var tabs: some View {
        if store.isSyncingForFirstTime {
            SyncStatusView(
                status: store.walletInfo.synchronizerStatusSnapshot,
                scannedHeight: Int64(store.walletInfo.synchronizerState.scannedHeight)
            )
        } else if store.walletInfo.synchronizerStatusSnapshot.syncStatus.isSyncing
            || store.isSyncingFailed
            || store.isSyncingStopped {
            SyncStatusView(
                status: store.walletInfo.synchronizerStatusSnapshot,
                scannedHeight: Int64(store.walletInfo.synchronizerState.scannedHeight)
            )
        } else {
            balancePager
        }
    }

    var balancePager: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 0) {
                balancePage(.hidden)
                    .containerRelativeFrame(.horizontal)
                    .id(BalanceView.ViewType.hidden)

                balancePage(.total)
                    .containerRelativeFrame(.horizontal)
                    .id(BalanceView.ViewType.total)
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $balancePage)
        .frame(height: 150)
        .fixedSize(horizontal: false, vertical: true)
        .clipped()
        .contentShape(Rectangle())
        .onAppear {
            balancePage = store.balanceViewType
        }
        .onChange(of: balancePage) { _, newPage in
            guard let newPage, newPage != store.balanceViewType else { return }
            store.balanceViewType = newPage
        }
        .onChange(of: store.balanceViewType) { _, newType in
            guard balancePage != newType else { return }
            balancePage = newType
        }
    }

    func balancePage(_ viewType: BalanceView.ViewType) -> some View {
        BalanceView(
            balance: store.walletInfo.totalBalance,
            type: viewType,
            tokenName: store.tokenName,
            synchronizerState: store.walletInfo.synchronizerState
        )
        .padding(.top, viewType == .total ? 32 : 0)
    }

    var tabIndicators: some View {
        HStack {
            ForEach(BalanceView.ViewType.allCases, id: \.self) { viewType in
                Button {
                    store.balanceViewType = viewType
                } label: {
                    PageDot(isOpen: viewType == store.balanceViewType)
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("nighthawk.wallet.balance.\(viewType == .hidden ? "hidden" : "total")")
            }
        }
    }

    var walletActionRow: some View {
        // Money chips: same selected-chip language as Chat Channels / Direct,
        // but teal/cyan primary (money) — never chat magenta.
        HStack(spacing: 8) {
            ForEach(WalletPrimaryAction.allCases, id: \.self) { action in
                walletMoneyChip(
                    title: action.title,
                    enabled: action.isEnabled(
                        syncFailed: store.isSyncingFailed,
                        syncStopped: store.isSyncingStopped
                    ),
                    action: { store.send(action.walletAction) }
                )
                .accessibilityIdentifier("nighthawk.wallet.action.\(action.rawValue)")
            }
        }
    }

    func walletMoneyChip(
        title: String,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 14, relativeTo: .subheadline))
                .foregroundColor(
                    enabled
                        ? Asset.Colors.Nighthawk.textHeader.color
                        : Asset.Colors.Nighthawk.textHeader.color.opacity(0.45)
                )
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .padding(.horizontal, 10)
                .moneyChip(isEnabled: enabled)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    var customTokensSection: some View {
        let tokens = store.customTokens
        if !store.isSyncingForFirstTime && !tokens.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(L10n.Nighthawk.WalletTab.tokens)
                        .captionBold(color: Asset.Colors.Nighthawk.parmaviolet.color)
                    Spacer()
                    Text(L10n.Nighthawk.WalletTab.tapToSend)
                        .caption(color: Asset.Colors.Nighthawk.textMuted.color)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(tokens) { token in
                            tokenChip(token)
                        }
                    }
                }
            }
            .padding(.horizontal, 25)
            .padding(.bottom, 10)
            .accessibilityIdentifier("nighthawk.wallet.customTokens")
        }
    }

    func tokenChip(_ token: TokenBalanceInfo) -> some View {
        let label = token.displayLabel.flatMap { $0.isEmpty ? nil : $0 } ?? "\(token.tokenId.prefix(8))…"
        let balanceText = store.balanceViewType == .hidden
            ? "••••"
            : DrkAmount(token.balanceAtomic).decimalString()
        let sendDisabled = store.isSyncingFailed || store.isSyncingStopped
        return Button {
            store.send(.tokenTapped(token))
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .font(.custom(FontFamily.PulpDisplay.medium.name, size: 13, relativeTo: .subheadline))
                        .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                        .lineLimit(1)
                    Text(balanceText)
                        .font(.custom(FontFamily.IbmPlexMono.regular.name, size: 12, relativeTo: .caption))
                        .foregroundColor(Asset.Colors.Nighthawk.peach.color)
                        .lineLimit(1)
                }
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .nighthawkBox(
                8,
                style: .continuous,
                fill: Asset.Colors.Nighthawk.navy.color.opacity(0.75),
                line: Asset.Colors.Nighthawk.steelBorder.color
            )
        }
        .buttonStyle(.plain)
        .disabled(sendDisabled)
    }

    var latestWalletEvents: some View {
        Group {
            if !store.isSyncingForFirstTime {
                VStack(spacing: 0) {
                    HStack {
                        Text(L10n.Nighthawk.WalletTab.recentActivity)
                            .paragraphMedium()
                        Spacer()
                    }

                    if store.walletInfo.walletEvents.isEmpty {
                        Text(L10n.Nighthawk.WalletTab.noTransactions)
                            .caption(color: Asset.Colors.Nighthawk.textMuted.color)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 12)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(L10n.Nighthawk.WalletTab.noTransactions)
                            .accessibilityIdentifier("nighthawk.wallet.historyEmpty")
                    } else {
                        ForEach(store.walletInfo.walletEvents.prefix(2)) { walletEvent in
                            Button {
                                if usesCompanionPane {
                                    store.send(.transactionSelected(walletEvent))
                                } else {
                                    store.send(.viewTransactionDetailTapped(walletEvent))
                                }
                            } label: {
                                TransactionRowView(
                                    transaction: walletEvent.transaction,
                                    showAmount: store.balanceViewType != .hidden,
                                    tokenName: store.tokenName,
                                    fiatConversion: store.fiatConversion
                                )
                            }
                            .background(
                                store.selectedTransactionID == walletEvent.id
                                    ? Asset.Colors.Nighthawk.peach.color.opacity(0.12)
                                    : Color.clear
                            )

                            Divider()
                                .frame(height: 2)
                                .overlay(Asset.Colors.Nighthawk.navy.color)
                                .drawnRule()
                        }
                    }

                    Button(action: { store.send(.viewTransactionHistoryTapped) }) {
                        HStack(alignment: .center) {
                            Text(L10n.Nighthawk.WalletTab.viewTransactionHistory)
                                .foregroundColor(Asset.Colors.Nighthawk.peach.color)
                                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 16))

                            Spacer()

                            Asset.Assets.Icons.Nighthawk.chevronRight.image
                                .resizable()
                                .renderingMode(.template)
                                .frame(width: 24, height: 24)
                                .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                        }
                        .padding(.vertical)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("nighthawk.wallet.viewTransactionHistory")
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 25)
            }
        }
    }
}
