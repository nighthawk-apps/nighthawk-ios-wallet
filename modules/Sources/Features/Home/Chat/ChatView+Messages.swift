//
//  ChatView+Sections.swift
//  Home
//
//  Connected channels, DM contacts, message list, compose bar, and pay sheet for ChatView.
//

import AVFoundation
import ComposableArchitecture
import CoreImage
import DarkfiCore
import Generated
import Models
import SubsonicClient
import SwiftUI
import UIComponents
import UIKit
import Utils
import WalletStorage

// MARK: - Messages, Compose Bar & Pay Sheet
extension ChatView {
    /// Channel or DM catch-up since this connect, including the live DAG poll.
    var chatDagSyncing: Bool {
        dagStreamActive
    }

    var messagesList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 8) {
                    if chatDagSyncing {
                        // Real progress only (DAG samples, loaded history, mesh peers). Until one
                        // moves, the wave runs its startup flight; theme colors as on wallet.
                        FlowSyncWaveView(
                            scannedHeight: Int64((store.messages.count + store.dagSyncCount + store.meshPeerCount) * 8),
                            unifomr: false,
                            statusMessage: store.dagSyncProgress ?? store.connectionState.label,
                            isActive: true,
                            showRates: false
                        )
                        .padding(.horizontal, 8)
                        // Single caption; hard errors hide the wave and show in the header.
                        Text(store.dagSyncProgress ?? store.connectionState.label)
                            .font(.custom(FontFamily.PulpDisplay.regular.name, size: 14))
                            .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 12)
                    }
                    if store.messages.isEmpty {
                        VStack(spacing: 12) {
                            Spacer().frame(height: 60)
                            if store.connectionState.isConnected {
                                Text(L10n.Nighthawk.Chat.noMessages)
                                    .font(.custom(FontFamily.PulpDisplay.regular.name, size: 14))
                                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                            } else if chatDagSyncing {
                                Text(store.connectionState.label)
                                    .font(.custom(FontFamily.PulpDisplay.regular.name, size: 14))
                                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                                    .lineLimit(1)
                            } else {
                                Text(store.connectionState.label)
                                    .font(.custom(FontFamily.PulpDisplay.regular.name, size: 14))
                                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                                    .lineLimit(1)
                            }
                        }
                    } else {
                        ForEach(store.messages) { message in
                            messageBubble(message)
                                .id(message.id)
                        }
                    }
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 8)
            }
            .onChange(of: store.messages.count) {
                if let last = store.messages.last {
                    withAnimation {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
        }
    }

    func nickGutter(_ message: Chat.State.Message) -> some View {
        Text("<\(message.sender)>")
            .font(StealthTheme.Chat.nick)
            .lineLimit(1)
            .truncationMode(.tail)
            .foregroundColor(
                ChatNickColor.foreground(
                    sender: message.sender,
                    isOutgoing: message.isOutgoing,
                    theme: themes.theme
                )
            )
            .frame(width: 80, alignment: .leading)
            .accessibilityLabel(message.sender)
    }

    @ViewBuilder
    func messageBubble(_ message: Chat.State.Message) -> some View {
        if message.failedToDecrypt {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                nickGutter(message)
                Text(L10n.Nighthawk.Chat.couldNotDecrypt)
                    .font(StealthTheme.Chat.message)
                    .lineSpacing(2)
                    .tracking(0)
                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 4)
        } else {
            messageContent(message)
        }
    }

    func chatMessageText(_ content: String) -> AttributedString {
        var result = AttributedString()
        var rest = content[...]
        while let range = rest.range(of: #"https?://[^\s<>"']+"#, options: .regularExpression) {
            if range.lowerBound > rest.startIndex {
                result += AttributedString(rest[rest.startIndex..<range.lowerBound])
            }
            var raw = String(rest[range])
            let trailing = raw.reversed().prefix { ".,;)]}>\"'".contains($0) }
            if !trailing.isEmpty {
                raw.removeLast(trailing.count)
            }
            var link = AttributedString(raw)
            if let url = URL(string: raw) {
                link.link = url
                link.underlineStyle = .single
            }
            result += link
            if !trailing.isEmpty {
                result += AttributedString(String(trailing.reversed()))
            }
            rest = rest[range.upperBound...]
        }
        if !rest.isEmpty {
            result += AttributedString(rest)
        }
        return result
    }

    func messageContent(_ message: Chat.State.Message) -> some View {
        HStack(alignment: .top, spacing: 4) {
            nickGutter(message)
            VStack(alignment: .leading, spacing: 3) {
                if !ChatPaymentText.isOnlyPayment(message.content) {
                    Text(chatMessageText(message.content))
                        .font(StealthTheme.Chat.message)
                        .lineSpacing(2)
                        .tracking(0)
                        .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                        .tint(Asset.Colors.Nighthawk.peach.color)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .environment(\.openURL, OpenURLAction { url in
                            let raw = url.absoluteString
                            if ChatLinkGuard.isClearnetHttp(raw) {
                                clearnetURL = raw
                                return .handled
                            }
                            return .systemAction
                        })
                        .textSelection(.enabled)
                        .contextMenu { copyMessageButton(message) }
                }

                if let offer = FudUri.find(in: message.content) {
                    Button(L10n.Nighthawk.Chat.queueFile(offer.displayName)) {
                        store.send(.fudOfferTapped(offer.raw, meshOn: mesh.enabled))
                    }
                    .font(.custom(FontFamily.DejaVuSansMono.bold.name, size: 12))
                    .foregroundColor(Asset.Colors.Nighthawk.peach.color)
                    .padding(.vertical, 2)
                }

                if let invoice = PaymentRequestUri.find(in: message.content) {
                    invoiceCard(invoice, isOwn: message.isOutgoing)
                        .contextMenu { copyMessageButton(message) }
                }

                if let receipt = ChatReceiptCodec.parse(message.content) {
                    receiptCard(receipt)
                        .contextMenu { copyMessageButton(message) }
                }

                if let link = ChatLinkGuard.firstClearnet(in: message.content) {
                    Button(L10n.Nighthawk.Chat.link) { clearnetURL = link }
                        .font(.custom(FontFamily.DejaVuSansMono.bold.name, size: 12))
                        .foregroundColor(Asset.Colors.Nighthawk.peach.color)
                }

                if let delivery = ChatDeliveryLabel.from(
                    eventId: message.id,
                    isOutgoing: message.isOutgoing,
                    deliveredIds: store.deliveredMessageIds
                ) {
                    HStack(spacing: 8) {
                        Text(delivery.rawValue)
                            .font(StealthTheme.Chat.meta)
                            .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                        if delivery == .failed {
                            Button(L10n.Nighthawk.Chat.retry) {
                                store.send(.retryOutgoing(channel: message.channel, text: message.content))
                            }
                            .font(.custom(FontFamily.DejaVuSansMono.bold.name, size: 11))
                            .foregroundColor(Asset.Colors.Nighthawk.peach.color)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(message.timestamp, style: .time)
                .font(StealthTheme.Chat.meta)
                .foregroundColor(Asset.Colors.Nighthawk.textMuted.color)
                .lineLimit(1)
                .frame(width: 44, alignment: .trailing)
        }
        .padding(.vertical, 2)
    }

    private func copyMessageButton(_ message: Chat.State.Message) -> some View {
        Button {
            UIPasteboard.general.setItems(
                [[UIPasteboard.typeAutomatic: message.content]],
                options: [
                    .localOnly: true,
                    .expirationDate: Date().addingTimeInterval(60)
                ]
            )
        } label: {
            Label(L10n.Nighthawk.Chat.copyMessage, systemImage: "doc.on.doc")
        }
    }

    /// Nobody pays their own request, so it has no Pay button.
    func invoiceCard(_ invoice: PaymentRequestUri.Parsed, isOwn: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.Nighthawk.Chat.paymentRequest)
                .font(.custom(FontFamily.DejaVuSansMono.bold.name, size: 12))
                .foregroundColor(Asset.Colors.Nighthawk.peach.color)
            if let amount = invoice.amount, !amount.isEmpty {
                Text("\(amount) DRK")
                    .font(.custom(FontFamily.DejaVuSansMono.regular.name, size: 13))
                    .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
            }
            Text(invoice.address)
                .font(StealthTheme.Chat.meta)
                .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                .lineLimit(1)
                .truncationMode(.middle)
            if let memo = invoice.memo, !memo.isEmpty {
                Text(memo)
                    .font(.custom(FontFamily.DejaVuSansMono.regular.name, size: 11))
                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                    .lineLimit(2)
            }
            if !isOwn {
                Button(L10n.Nighthawk.Chat.pay) {
                    store.send(
                        .payInvoiceTapped(
                            address: invoice.address,
                            amount: invoice.amount,
                            memo: invoice.memo
                        )
                    )
                }
                .font(.custom(FontFamily.DejaVuSansMono.bold.name, size: 12))
                .foregroundColor(Asset.Colors.Nighthawk.peach.color)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Asset.Colors.Nighthawk.navy.color.opacity(0.55))
        .padding(.leading, 4)
        .padding(.vertical, 2)
    }

    func receiptCard(_ live: ChatReceipt) -> some View {
        let title = switch live.phase {
        case .pending: L10n.Nighthawk.Chat.paymentPending
        case .broadcasted: L10n.Nighthawk.Chat.paymentBroadcasted
        case .confirmed: L10n.Nighthawk.Chat.paymentConfirmed
        case .failed: L10n.Nighthawk.Chat.paymentFailed
        }
        return VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.custom(FontFamily.DejaVuSansMono.bold.name, size: 12))
                .foregroundColor(Asset.Colors.Nighthawk.peach.color)
            Text("\(live.amount) DRK → \(live.address)")
                .font(StealthTheme.Chat.meta)
                .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                .lineLimit(1)
                .truncationMode(.middle)
            if let tx = live.txId, !tx.isEmpty {
                Text(tx)
                    .font(StealthTheme.Chat.meta)
                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Asset.Colors.Nighthawk.navy.color.opacity(0.55))
    }

    var composeBar: some View {
        let canSend = !store.composedMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(spacing: 12) {
            Button {
                payAddress = NighthawkContactStore.findByNick(store.selectedDmContact?.contactLabel ?? "")?.walletAddress ?? ""
                payAmount = ""
                payMemo = ""
                showPaySheet = true
            } label: {
                Image(systemName: "banknote")
                    .font(.system(size: 22))
                    .foregroundColor(Asset.Colors.Nighthawk.peach.color)
            }
            .accessibilityLabel(L10n.Nighthawk.Chat.sendOrRequestDrk)
            TextField(L10n.Nighthawk.Chat.messagePlaceholder, text: $store.composedMessage)
                .font(StealthTheme.Chat.message)
                .tracking(0)
                .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 22)
                        .fill(Asset.Colors.Nighthawk.navy.color)
                )
                .onSubmit { store.send(.sendMessage) }

            Button(action: { store.send(.sendMessage) }) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 32))
                    .foregroundColor(
                        canSend
                            ? Asset.Colors.Nighthawk.peach.color
                            : Asset.Colors.Nighthawk.parmaviolet.color.opacity(0.3)
                    )
            }
            .disabled(!canSend)
            .accessibilityLabel(L10n.General.send)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(chatBackdrop)
    }

    /// The buttons work only with an amount that can be paid (or none), so a mistyped one does
    /// not turn into a request without an amount.
    var paySheet: some View {
        let amount = payAmount.trimmingCharacters(in: .whitespacesAndNewlines)
        let isAmountValid = amount.isEmpty || (DrkAmount.from(decimalString: amount) ?? 0) > 0
        let hasAddress = !payAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    NighthawkTextField(placeholder: L10n.Nighthawk.Chat.amountDrkPlaceholder, text: $payAmount)
                        .keyboardType(.decimalPad)
                    NighthawkTextField(placeholder: L10n.Nighthawk.RequestMoney.memo, text: $payMemo)
                    Button(L10n.Nighthawk.WalletTab.actionRequest) {
                        showPaySheet = false
                        store.send(.walletRequest(amount: payAmount, memo: payMemo))
                    }
                    .buttonStyle(.nighthawkPrimary())
                    .disabled(!isAmountValid)

                    NighthawkTextField(placeholder: L10n.Nighthawk.Chat.payToAddressPlaceholder, text: $payAddress)
                        .padding(.top, 10)
                    HStack(spacing: 12) {
                        payButton(L10n.General.send, tip: false)
                        payButton(L10n.Nighthawk.Chat.tip, tip: true)
                    }
                    .disabled(!isAmountValid || !hasAddress)
                }
                .padding(16)
            }
            .navigationTitle(L10n.Nighthawk.WalletTab.drk)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.General.close) { showPaySheet = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func payButton(_ title: String, tip: Bool) -> some View {
        Button(title) {
            showPaySheet = false
            store.send(.walletSend(address: payAddress, amount: payAmount, memo: payMemo, tip: tip))
        }
        .buttonStyle(.nighthawkSecondary())
    }
}
