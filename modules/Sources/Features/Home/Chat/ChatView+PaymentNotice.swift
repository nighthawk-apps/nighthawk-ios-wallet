//
//  ChatView+PaymentNotice.swift
//  Home
//
//  Local-only `NHPAY1:` payment notice card (never displays raw base64url bytes).
//

import Generated
import Models
import SwiftUI
import UIComponents
import Utils

// MARK: - Payment Notice Card
extension ChatView {
    @ViewBuilder
    func paymentNoticeCard(for message: Chat.State.Message) -> some View {
        ChatPaymentNoticeCardView(
            resolved: store.paymentNotices[message.id],
            onAppearResolve: {
                store.send(.resolvePaymentNotice(messageId: message.id, rawFrame: message.content))
            },
            onRescan: {
                store.send(.rescanForMissedNoticeTapped)
            }
        )
    }
}

struct ChatPaymentNoticeCardView: View {
    let resolved: Chat.State.ResolvedPaymentNotice?
    let onAppearResolve: () -> Void
    let onRescan: () -> Void

    var body: some View {
        Group {
            switch resolved {
            case .none:
                Text(L10n.Nighthawk.Chat.paymentNoticeIncoming)
                    .font(StealthTheme.Chat.meta)
                    .foregroundColor(Asset.Colors.Nighthawk.textMuted.color)
                    .onAppear(perform: onAppearResolve)
            case .unreadable:
                Text(L10n.Nighthawk.Chat.paymentNoticeUnreadable)
                    .font(StealthTheme.Chat.meta)
                    .foregroundColor(Asset.Colors.Nighthawk.textMuted.color)
            case let .loaded(notice):
                loadedBody(notice)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .nighthawkBox(
            0,
            fill: Asset.Colors.Nighthawk.navy.color.opacity(0.55),
            drawnCorner: 8,
            drawnLine: borderColor
        )
        .padding(.leading, 4)
        .padding(.vertical, 2)
    }

    private var borderColor: Color {
        guard case let .loaded(notice) = resolved else {
            return Asset.Colors.Nighthawk.steelBorder.color
        }
        switch notice.status {
        case .verified:
            return StealthTheme.Colors.statusSuccess
        case .maybeMissed:
            return StealthTheme.Colors.statusWarning
        case .sent, .pending, .expired:
            return Asset.Colors.Nighthawk.steelBorder.color
        }
    }

    private func loadedBody(_ notice: DarkfiPaymentNotice) -> some View {
        let title = notice.isOutgoing
            ? L10n.Nighthawk.Chat.paymentNoticeOutgoing
            : L10n.Nighthawk.Chat.paymentNoticeIncoming
        return VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.custom(FontFamily.DejaVuSansMono.bold.name, size: 12))
                .foregroundColor(Asset.Colors.Nighthawk.peach.color)
            Text(ChatWalletFrames.formatNoticeAmount(notice))
                .font(.custom(FontFamily.DejaVuSansMono.regular.name, size: 13))
                .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
            Text(statusText(for: notice))
                .font(StealthTheme.Chat.meta)
                .foregroundColor(statusColor(for: notice.status))
            if notice.status == .maybeMissed {
                Button(L10n.Nighthawk.WalletCompanion.overflowAction, action: onRescan)
                    .font(.custom(FontFamily.DejaVuSansMono.bold.name, size: 11))
                    .foregroundColor(Asset.Colors.Nighthawk.peach.color)
                    .padding(.top, 2)
            }
            if !notice.claimedTxHash.isEmpty {
                DisclosureGroup(L10n.Nighthawk.Chat.paymentNoticeClaimedTx) {
                    Text(notice.claimedTxHash)
                        .font(StealthTheme.Chat.meta)
                        .foregroundColor(Asset.Colors.Nighthawk.textMuted.color)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .font(StealthTheme.Chat.meta)
                .foregroundColor(Asset.Colors.Nighthawk.textMuted.color)
            }
        }
    }

    private func statusText(for notice: DarkfiPaymentNotice) -> String {
        switch notice.status {
        case .sent:
            return L10n.Nighthawk.Chat.paymentNoticeSent
        case .pending:
            return L10n.Nighthawk.Chat.paymentNoticePending
        case .maybeMissed:
            return L10n.Nighthawk.Chat.paymentNoticeMaybeMissed
        case .verified:
            return L10n.Nighthawk.Chat.paymentNoticeVerified(String(notice.verifiedHeight ?? 0))
        case .expired:
            return L10n.Nighthawk.Chat.paymentNoticeExpired
        }
    }

    private func statusColor(for status: DarkfiPaymentNoticeStatus) -> Color {
        switch status {
        case .verified:
            return StealthTheme.Colors.statusSuccess
        case .maybeMissed:
            return StealthTheme.Colors.statusWarning
        case .sent, .pending, .expired:
            return Asset.Colors.Nighthawk.parmaviolet.color
        }
    }
}
