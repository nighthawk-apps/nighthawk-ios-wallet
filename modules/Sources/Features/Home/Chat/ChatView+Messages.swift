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

/// Empty-channel copy under the message list. The DAG wave already prints sync progress.
enum ChatSyncIndicator {
    static func showsEmptyListStatus(messagesAreEmpty: Bool, dagSyncing: Bool) -> Bool {
        messagesAreEmpty && !dagSyncing
    }
}

// MARK: - Messages, Compose Bar & Pay Sheet
extension ChatView {
    /// Channel or DM catch-up since this connect, including the live DAG poll.
    var chatDagSyncing: Bool {
        dagStreamActive
    }

    var messagesList: some View {
        let firstNewId = store.firstNewMessageId
        return ScrollViewReader { proxy in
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
                            .padding(.vertical, 8)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("nighthawk.chat.syncCaption")
                    }
                    if ChatSyncIndicator.showsEmptyListStatus(
                        messagesAreEmpty: store.messages.isEmpty,
                        dagSyncing: chatDagSyncing
                    ) {
                        VStack(spacing: 12) {
                            Spacer().frame(height: 60)
                            if store.connectionState.isConnected {
                                Text(L10n.Nighthawk.Chat.noMessages)
                                    .font(.custom(FontFamily.PulpDisplay.regular.name, size: 14))
                                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                            } else {
                                Text(store.connectionState.label)
                                    .font(.custom(FontFamily.PulpDisplay.regular.name, size: 14))
                                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                                    .lineLimit(2)
                                    .padding(.vertical, 4)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    } else {
                        ForEach(store.messages) { message in
                            VStack(spacing: 8) {
                                if message.id == firstNewId {
                                    newMessagesLine
                                }
                                messageBubble(message)
                            }
                            .background(messagePosition(message.id))
                            .id(message.id)
                        }
                    }
                }
                .padding(.horizontal, 4)
                .padding(.top, 8)
                .padding(.bottom, 16)
            }
            .coordinateSpace(.named(ChatListScroll.space))
            .background {
                GeometryReader { geometry in
                    Color.clear.onChange(of: geometry.size.height, initial: true) { _, height in
                        // The keyboard makes the list shorter.
                        let wasNearBottom = listScroll.isNearBottom(store.messages.last?.id)
                        listScroll.height = height
                        keepScrollPosition(proxy, wasNearBottom: wasNearBottom)
                    }
                }
            }
            .onPreferenceChange(MessagePositions.self) { positions in
                listScroll.bottoms = positions
                reportMessageSeen()
            }
            .modifier(HandScrollDetector { listScroll.userScrolled() })
            .onChange(of: store.messages.count) { old, new in
                messagesAdded(new - old, proxy)
            }
            .onChange(of: chatDagSyncing) {
                keepScrollPosition(proxy, wasNearBottom: listScroll.isNearBottom(store.messages.last?.id))
            }
            .onChange(of: canReadMessages) { reportMessageSeen() }
            .task(id: store.visit) { await openVisit(proxy) }
        }
    }

    var newMessagesLine: some View {
        HStack(spacing: 10) {
            newMessagesRule
            Text(L10n.Nighthawk.Chat.newMessages)
                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 12))
                .foregroundColor(Asset.Colors.Nighthawk.peach.color)
                .lineLimit(1)
                .layoutPriority(1)
            newMessagesRule
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.Nighthawk.Chat.newMessages)
    }

    private var newMessagesRule: some View {
        Rectangle()
            .fill(Asset.Colors.Nighthawk.peach.color.opacity(0.4))
            .frame(height: 1)
            .drawnRule(Asset.Colors.Nighthawk.peach.color)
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
        let isNoticeFrame = ChatWalletFrames.isPaymentNoticeFrame(message.content)
        return HStack(alignment: .top, spacing: 4) {
            nickGutter(message)
            VStack(alignment: .leading, spacing: 3) {
                if isNoticeFrame {
                    paymentNoticeCard(for: message)
                } else {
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
        .nighthawkBox(
            0,
            fill: Asset.Colors.Nighthawk.navy.color.opacity(0.55),
            drawnCorner: 8,
            drawnLine: Asset.Colors.Nighthawk.peach.color
        )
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
            Text(L10n.Nighthawk.Chat.receiptUnverifiedBadge)
                .font(StealthTheme.Chat.meta)
                .foregroundColor(Asset.Colors.Nighthawk.textMuted.color)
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
        .nighthawkBox(
            0,
            fill: Asset.Colors.Nighthawk.navy.color.opacity(0.55),
            drawnCorner: 8,
            drawnLine: Asset.Colors.Nighthawk.steelBorder.color
        )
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
                .nighthawkBox(
                    22,
                    fill: Asset.Colors.Nighthawk.navy.color,
                    drawnCorner: 18,
                    drawnLine: Asset.Colors.Nighthawk.steelBorder.color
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
        let isAmountValid = amount.isEmpty || (DrkAmount.fromDecimalString(amount) ?? 0) > 0
        let hasAddress = !payAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    NighthawkTextField(placeholder: L10n.Nighthawk.Chat.amountDrkPlaceholder, text: $payAmount)
                        .keyboardType(.decimalPad)
                    NighthawkTextField(placeholder: L10n.Nighthawk.RequestMoney.memo, text: $payMemo)
                    Button(L10n.Nighthawk.WalletTab.actionRequest) {
                        if store.selectedTab == .direct {
                            postRequest()
                        } else {
                            confirmsPublicRequest = true
                        }
                    }
                    .buttonStyle(.nighthawkPrimary())
                    .disabled(!isAmountValid)
                    // A request shows the wallet address to everybody who reads the channel.
                    .alert(L10n.Nighthawk.Chat.request, isPresented: $confirmsPublicRequest) {
                        Button(L10n.Nighthawk.Chat.publicRequestConfirm, action: postRequest)
                        Button(L10n.General.cancel, role: .cancel) {}
                    } message: {
                        Text(L10n.Nighthawk.Chat.publicRequestWarning)
                    }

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
            .drawnGround()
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

    private func postRequest() {
        showPaySheet = false
        store.send(.walletRequest(amount: payAmount, memo: payMemo))
    }

    private func payButton(_ title: String, tip: Bool) -> some View {
        Button(title) {
            showPaySheet = false
            store.send(.walletSend(address: payAddress, amount: payAmount, memo: payMemo, tip: tip))
        }
        .buttonStyle(.nighthawkSecondary())
    }
}

// MARK: - Reading position
/// Where the message list is. Not observed: it changes on every scroll tick.
final class ChatListScroll {
    static let space = "chatMessages"

    /// Bottom edges of the loaded rows, by message id.
    var bottoms: [String: CGFloat] = [:]
    var height: CGFloat = 0
    var visit: Chat.State.Visit?
    /// The visit's opening position is set. Rows that pass by before that are not read.
    var isPlaced = false
    /// True until the user scrolls by hand or the view follows a live message.
    var isHeld = true
    var followsBottom = false
    var lastSeenId: String?

    func userScrolled() {
        isHeld = false
        followsBottom = false
    }

    func isNearBottom(_ lastId: String?) -> Bool {
        followsBottom || lastId.flatMap { bottoms[$0] }.map { $0 <= height + 80 } ?? false
    }

    func isVisible(_ id: String) -> Bool {
        bottoms[id].map { $0 > 0 && $0 <= height + 4 } ?? false
    }

    /// The lowest row whose end is on screen.
    var newestVisibleId: String? {
        bottoms.filter { isVisible($0.key) }.max { $0.value < $1.value }?.key
    }
}

private struct HandScrollDetector: ViewModifier {
    let onScroll: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollPhaseChange { _, phase in
                if phase == .interacting { onScroll() }
            }
        } else {
            content.simultaneousGesture(DragGesture().onChanged { _ in onScroll() })
        }
    }
}

private struct MessagePositions: PreferenceKey {
    static let defaultValue: [String: CGFloat] = [:]

    static func reduce(value: inout [String: CGFloat], nextValue: () -> [String: CGFloat]) {
        value.merge(nextValue()) { $1 }
    }
}

extension ChatView {
    /// Leaving the active state for a moment (Face ID, Control Center) does not end the visit.
    func reportThreadShown() {
        let isShown = isPageVisible && isTabSelected
        if isShown && scenePhase == .inactive { return }
        store.send(.threadShown(isShown && scenePhase == .active))
    }

    /// False while anything is over the messages.
    var canReadMessages: Bool {
        store.isThreadShown && scenePhase == .active && !isCovered && !showPeers && !showPaySheet
            && !showContactInfo && store.newDmConversation == nil
    }

    private func messagePosition(_ id: String) -> some View {
        GeometryReader { geometry in
            Color.clear.preference(
                key: MessagePositions.self,
                value: [id: geometry.frame(in: .named(ChatListScroll.space)).maxY]
            )
        }
    }

    private func reportMessageSeen() {
        guard canReadMessages, listScroll.isPlaced, listScroll.visit == store.visit,
              let id = listScroll.newestVisibleId, id != listScroll.lastSeenId else { return }
        listScroll.lastSeenId = id
        store.send(.messageSeen(id))
    }

    private func openVisit(_ proxy: ScrollViewProxy) async {
        guard let visit = store.visit else { return }
        listScroll.visit = visit
        listScroll.isPlaced = false
        listScroll.isHeld = true
        listScroll.lastSeenId = nil
        if !visit.isReturn { listScroll.followsBottom = false }
        // A scroll before the first layout does nothing, and the next one goes by estimated heights
        // of rows that were not loaded, so it is repeated until the row is on screen twice.
        var arrivals = 0
        for _ in 0..<40 where arrivals < 2 {
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled else { return }
            guard listScroll.isHeld, let target = openingMessageId else { break }
            if listScroll.isVisible(target) { arrivals += 1 }
            scrollToOpeningPosition(proxy)
        }
        try? await Task.sleep(for: .milliseconds(50))
        guard !Task.isCancelled else { return }
        listScroll.isPlaced = true
        reportMessageSeen()
    }

    private var openingMessageId: String? {
        store.firstNewMessageId ?? (store.visit?.isReturn == false ? store.messages.last?.id : nil)
    }

    /// The line with the last read messages above it. Without a line a thread opens at the newest
    /// message, and one that was already open stays where it is.
    private func scrollToOpeningPosition(_ proxy: ScrollViewProxy) {
        if let id = store.firstNewMessageId {
            listScroll.followsBottom = false
            proxy.scrollTo(id, anchor: UnitPoint(x: 0.5, y: 0.2))
        } else if store.visit?.isReturn == false {
            scrollToBottom(proxy)
        }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        guard let last = store.messages.last else { return }
        listScroll.followsBottom = true
        proxy.scrollTo(last.id, anchor: .bottom)
    }

    private func messagesAdded(_ count: Int, _ proxy: ScrollViewProxy) {
        guard count > 0, store.isThreadShown, let visit = store.visit, visit == listScroll.visit else { return }
        let move = ChatReadRule.scroll(
            for: Array(store.messages.suffix(count)),
            visit: visit,
            hasLine: store.firstNewMessageId != nil,
            isHeld: listScroll.isHeld,
            isNearBottom: listScroll.isNearBottom(store.messages.dropLast(count).last?.id)
        )
        switch move {
        case .stay:
            break
        case .openingPosition:
            scrollToOpeningPosition(proxy)
        case .bottom:
            listScroll.isHeld = false
            withAnimation { scrollToBottom(proxy) }
        }
    }

    /// The list or the space above the messages changed its height.
    private func keepScrollPosition(_ proxy: ScrollViewProxy, wasNearBottom: Bool) {
        guard listScroll.isPlaced, store.isThreadShown else { return }
        if listScroll.isHeld, store.firstNewMessageId != nil {
            scrollToOpeningPosition(proxy)
        } else if wasNearBottom {
            scrollToBottom(proxy)
        }
    }
}
