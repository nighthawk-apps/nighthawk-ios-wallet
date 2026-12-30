//
//  Chat+Helpers.swift
//  Home
//
//  History restoration, outgoing delivery tracking, and E2E DM sending/decryption helpers.
//

import ComposableArchitecture
import DarkfiCore
import Foundation
import Generated
import Models

func restoreChatHistoryIfEmpty(_ state: inout Chat.State) {
    let isEmpty = state.channelMessages.isEmpty && state.dmMessages.isEmpty
    // After a start with the phone locked, new messages can be here before the old ones.
    guard isEmpty || ChatHistoryStore.isLocked else { return }
    let loaded = ChatHistoryStore.load()
    state.channelMessages = merged(loaded.channels, with: state.channelMessages)
    state.dmMessages = merged(loaded.dms, with: state.dmMessages)
    state.readMarks.merge(loaded.readMarks) { current, _ in current }
    state.seenEventIds.formUnion(loaded.ids.map(ChatWalletFrames.canonicalDedupEventId))
    state.seenEventIds.evictOldest(to: Chat.State.maxSeenEventIds)
    if state.selectedTab == .channels, let name = state.selectedChannel?.name {
        state.messages = IdentifiedArrayOf(uniqueElements: state.channelMessages[name] ?? [])
    }
}

/// The saved threads, each followed by the messages that arrived before they could be read.
private func merged(
    _ saved: [String: [Chat.State.Message]],
    with arrived: [String: [Chat.State.Message]]
) -> [String: [Chat.State.Message]] {
    saved.merging(arrived) { old, new in
        let known = Set(old.map(\.id))
        return old + new.filter { !known.contains($0.id) }
    }
}

func isChatDeliveryId(_ id: String) -> Bool {
    if UUID(uuidString: id) != nil { return true }
    return id.hasPrefix("queued-") || id.hasPrefix("local-") || id.hasPrefix("failed-")
}

func updateOutgoingDelivery(
    state: inout Chat.State,
    oldId: String,
    newId: String,
    channel: String
) -> Effect<Chat.Action> {
    var didChange = false
    if var bucket = state.channelMessages[channel],
       let idx = bucket.firstIndex(where: { $0.id == oldId }) {
        let old = bucket[idx]
        let updated = Chat.State.Message(
            id: newId,
            sender: old.sender,
            content: old.content,
            channel: old.channel,
            timestamp: old.timestamp,
            isOutgoing: true,
            failedToDecrypt: old.failedToDecrypt
        )
        bucket[idx] = updated
        state.channelMessages[channel] = bucket
        didChange = true
        if state.selectedTab == .channels && state.selectedChannel?.name == channel,
           let msgIdx = state.messages.index(id: oldId) {
            state.messages[msgIdx] = updated
        }
    }
    if let contact = state.dmContacts.first(where: {
        $0.contactLabel.caseInsensitiveCompare(channel) == .orderedSame
    }), var bucket = state.dmMessages[contact.id],
       let idx = bucket.firstIndex(where: { $0.id == oldId }) {
        let old = bucket[idx]
        let updated = Chat.State.Message(
            id: newId,
            sender: old.sender,
            content: old.content,
            channel: old.channel,
            timestamp: old.timestamp,
            isOutgoing: true,
            failedToDecrypt: old.failedToDecrypt
        )
        bucket[idx] = updated
        state.dmMessages[contact.id] = bucket
        didChange = true
        if state.selectedTab == .direct && state.selectedDmContact?.id == contact.id,
           let msgIdx = state.messages.index(id: oldId) {
            state.messages[msgIdx] = updated
        }
    }
    guard didChange else { return .none }
    state.seenEventIds.remove(ChatWalletFrames.canonicalDedupEventId(oldId))
    state.seenEventIds.insert(ChatWalletFrames.canonicalDedupEventId(newId), maxCount: Chat.State.maxSeenEventIds)
    ChatHistoryStore.save(channels: state.channelMessages, dms: state.dmMessages, readMarks: state.readMarks)
    return .none
}

/// Register the contact's ChaCha keys with Rust and PRIVMSG the contact label.
/// Rust handles ChaChaBox encryption on the wire; public `selectedChannel` (#dev) is not a fallback.
func sendDirectMessage(
    state: inout Chat.State,
    text: String,
    targetContact: DmContact? = nil,
    shareClueAfterSuccess: (label: String, address: String)? = nil
) -> Effect<Chat.Action> {
    guard let contact = targetContact ?? state.selectedDmContact else { return .none }
    if targetContact == nil {
        state.composerDrafts.removeValue(forKey: state.composerKey)
        state.composedMessage = ""
    }

    if targetContact == nil && text.hasPrefix("/") {
        return handleDirectSlash(state: &state, contact: contact, text: text)
    }

    guard !ChatWalletFrames.isReservedWalletFrame(text) else {
        return .send(.ircBridgeError(L10n.Nighthawk.Chat.Errors.messageNotSent))
    }

    let offline = !state.connectionState.isConnected
    let message = Chat.State.Message(
        id: offline ? "queued-\(UUID().uuidString)" : "local-\(UUID().uuidString)",
        sender: state.nickname,
        content: text,
        channel: contact.contactLabel,
        isOutgoing: true
    )
    state.dmMessages[contact.id, default: []].append(message)
    if state.selectedTab == .direct && state.selectedDmContact?.id == contact.id {
        state.messages.append(message)
    }
    state.seenEventIds.insert(message.id, maxCount: Chat.State.maxSeenEventIds)
    ChatHistoryStore.save(channels: state.channelMessages, dms: state.dmMessages, readMarks: state.readMarks)

    let secret = contact.mySecretB58
    let theirPublic = contact.theirPublicB58
    let label = contact.contactLabel
    // A damaged stored key fails the re-register below instead of downgrading to saltbox.
    let theirPq = Result { try NighthawkIdentityBridge.pqKeyBytes(contact.pqPublicB64) }
    let nick = state.nickname
    let contactId = contact.id
    let optimisticId = message.id
    if offline {
        return .run { _ in
            _ = await ChatOutboxStore.shared.enqueue(id: optimisticId, channel: label, text: text)
        }
    }

    return .run { send in
        do {
            let deliveryId = try sendChatMessage(channel: label, nick: nick, message: text)
            if !deliveryId.isEmpty {
                await Chat.trackAwaitingAck(id: optimisticId, channel: label, text: text, deliveryId: deliveryId)
            }
            let preview = ChatWalletFrames.isPaymentNoticeFrame(text)
                ? L10n.Nighthawk.Chat.paymentNoticeOutgoing
                : text
            await DarkircCryptoStore.shared.updateConversation(
                contactId: contactId,
                lastMessage: preview,
                incrementUnread: false
            )
            if let share = shareClueAfterSuccess {
                await send(.paymentRequestDelivered(label: share.label, address: share.address))
            }
        } catch {
            let msg = error.localizedDescription.lowercased()
            let needsRegister = msg.contains("not registered") || msg.contains("unregistered")
                || msg.contains("unknown contact") || msg.contains("unknown dm")
            if needsRegister,
               let skBytes = Base58.decode(secret), skBytes.count == 32,
               let pkBytes = Base58.decode(theirPublic), pkBytes.count == 32 {
                do {
                    try registerDmContact(
                        nick: label,
                        mySecret: skBytes,
                        theirPublic: pkBytes,
                        theirPqPublic: try theirPq.get()
                    )
                    let deliveryId = try sendChatMessage(channel: label, nick: nick, message: text)
                    if !deliveryId.isEmpty {
                        await Chat.trackAwaitingAck(id: optimisticId, channel: label, text: text, deliveryId: deliveryId)
                    }
                    let preview = ChatWalletFrames.isPaymentNoticeFrame(text)
                        ? L10n.Nighthawk.Chat.paymentNoticeOutgoing
                        : text
                    await DarkircCryptoStore.shared.updateConversation(
                        contactId: contactId,
                        lastMessage: preview,
                        incrementUnread: false
                    )
                    if let share = shareClueAfterSuccess {
                        await send(.paymentRequestDelivered(label: share.label, address: share.address))
                    }
                    return
                } catch {}
            }
            _ = await ChatOutboxStore.shared.enqueue(
                id: ChatDeliveryLabel.failedOutboxId(optimisticId),
                channel: label,
                text: text
            )
            await send(.ircBridgeError(L10n.Nighthawk.Chat.Errors.messageQueued))
            await send(.markOutgoingFailed(id: optimisticId, channel: label))
        }
    }
}

private func handleDirectSlash(
    state: inout Chat.State,
    contact: DmContact,
    text: String
) -> Effect<Chat.Action> {
    let parts = text.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
    let cmd = parts.first?.lowercased() ?? ""
    let arg = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines) : ""

    func local(_ content: String) {
        let sys = Chat.State.Message(
            sender: "System",
            content: content,
            channel: contact.contactLabel,
            isOutgoing: false
        )
        state.dmMessages[contact.id, default: []].append(sys)
        state.messages.append(sys)
    }

    switch cmd {
    case "/clear":
        state.dmMessages[contact.id] = []
        state.messages = []
        ChatHistoryStore.save(channels: state.channelMessages, dms: state.dmMessages, readMarks: state.readMarks)
        return .none
    case "/help":
        local(L10n.Nighthawk.Chat.Slash.dmHelp(contact.contactLabel))
        return .none
    case "/me":
        guard !arg.isEmpty else {
            local(L10n.Nighthawk.Chat.Slash.usageMe)
            return .none
        }
        return sendDirectMessage(state: &state, text: "* \(state.nickname) \(arg)")
    default:
        local(L10n.Nighthawk.Chat.Errors.commandStaysPublic(cmd, contact.contactLabel))
        return .none
    }
}

func deliverDirectMessage(
    send: Send<Chat.Action>,
    message: Chat.State.Message,
    viewingContactId: String?
) async {
    let contacts = await DarkircCryptoStore.shared.allContacts()
    let cleanChannel = message.channel.trimmingCharacters(in: .whitespacesAndNewlines)
    let labeled = contacts.first {
        $0.contactLabel.compare(cleanChannel, options: .caseInsensitive) == .orderedSame
            || $0.theirPublicB58 == cleanChannel
            || ($0.nhId?.caseInsensitiveCompare(cleanChannel) == .orderedSame)
    }
    if let labeled {
        let plain = DarkircContactManager.decryptMessage(
            mySecretB58: labeled.mySecretB58,
            theirPublicB58: labeled.theirPublicB58,
            ciphertextB58: message.content
        )
        let decoded = Chat.State.Message(
            id: message.id,
            sender: message.sender,
            content: plain ?? message.content,
            channel: labeled.contactLabel,
            timestamp: message.timestamp,
            isOutgoing: message.isOutgoing,
            failedToDecrypt: false
        )
        if ChatWalletFrames.isClueKeyFrame(decoded.content) {
            return
        }
        if !NhCallSignal.isCall(decoded.content) {
            let unread = !message.isOutgoing && viewingContactId != labeled.id
            let preview = ChatWalletFrames.isPaymentNoticeFrame(decoded.content)
                ? (message.isOutgoing ? L10n.Nighthawk.Chat.paymentNoticeOutgoing : L10n.Nighthawk.Chat.paymentNoticeIncoming)
                : decoded.content
            await DarkircCryptoStore.shared.updateConversation(
                contactId: labeled.id,
                lastMessage: preview,
                at: message.timestamp,
                incrementUnread: unread
            )
        }
        await send(.dmMessageReceived(labeled.id, decoded))
        return
    }
    if let any = DarkircContactManager.tryDecryptWithAnyContact(
        ciphertextB58: message.content,
        contacts: contacts
    ) {
        if ChatWalletFrames.isClueKeyFrame(any.plaintext) {
            return
        }
        let decoded = Chat.State.Message(
            id: message.id,
            sender: message.sender,
            content: any.plaintext,
            channel: any.contact.contactLabel,
            timestamp: message.timestamp,
            isOutgoing: message.isOutgoing
        )
        if !NhCallSignal.isCall(decoded.content) {
            let unread = !message.isOutgoing && viewingContactId != any.contact.id
            let preview = ChatWalletFrames.isPaymentNoticeFrame(any.plaintext)
                ? (message.isOutgoing ? L10n.Nighthawk.Chat.paymentNoticeOutgoing : L10n.Nighthawk.Chat.paymentNoticeIncoming)
                : any.plaintext
            await DarkircCryptoStore.shared.updateConversation(
                contactId: any.contact.id,
                lastMessage: preview,
                at: message.timestamp,
                incrementUnread: unread
            )
        }
        await send(.dmMessageReceived(any.contact.id, decoded))
    }
}
