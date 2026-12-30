//
//  Chat+Messaging.swift
//  Home
//
//  Public channel sending, slash commands, incoming message handling, and payment receipts for Chat.
//

import ComposableArchitecture
import Generated
import Security
import DarkfiCore
import Foundation
import Models
import SubsonicClient
import UIKit

extension Chat {
    func handleSendMessage(state: inout State) -> Effect<Action> {
        let text = state.composedMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .none }
        // Direct tab always uses the open DM. Never fall through to #dev.
        if state.selectedTab == .direct {
            return sendDirectMessage(state: &state, text: text)
        }
        guard let channel = state.selectedChannel else { return .none }

        state.composerDrafts.removeValue(forKey: state.composerKey)
        state.composedMessage = ""

        if text.hasPrefix("/") {
            return handleChannelSlashCommand(text: text, channel: channel, state: &state)
        }

        return sendPublicChannelMessage(
            channelName: channel.name,
            text: text,
            notifyOffline: true,
            state: &state
        )
    }

    private func sendPublicChannelMessage(
        channelName: String,
        text: String,
        notifyOffline: Bool,
        state: inout State
    ) -> Effect<Action> {
        guard !ChatWalletFrames.isReservedWalletFrame(text) else {
            return .send(.ircBridgeError(L10n.Nighthawk.Chat.Errors.messageNotSent))
        }
        let offline = !state.connectionState.isConnected
        let message = State.Message(
            id: offline ? "queued-\(UUID().uuidString)" : "local-\(UUID().uuidString)",
            sender: state.nickname,
            content: text,
            channel: channelName,
            isOutgoing: true
        )
        state.channelMessages[channelName, default: []].append(message)
        if state.selectedTab == .channels && state.selectedChannel?.name == channelName {
            state.messages.append(message)
        }
        state.seenEventIds.insert(message.id, maxCount: State.maxSeenEventIds)
        ChatHistoryStore.save(channels: state.channelMessages, dms: state.dmMessages, readMarks: state.readMarks)

        let nick = state.nickname
        let optimisticId = message.id
        if offline {
            return .run { send in
                _ = await ChatOutboxStore.shared.enqueue(id: optimisticId, channel: channelName, text: text)
                if notifyOffline {
                    await send(.ircBridgeError(L10n.Nighthawk.Chat.Errors.offlineWillSend))
                }
            }
        }
        return .run { send in
            do {
                _ = try sendChatMessage(channel: channelName, nick: nick, message: text)
            } catch {
                _ = await ChatOutboxStore.shared.enqueue(
                    id: ChatDeliveryLabel.failedOutboxId(optimisticId),
                    channel: channelName,
                    text: text
                )
                if notifyOffline {
                    await send(.ircBridgeError(L10n.Nighthawk.Chat.Errors.messageQueued))
                }
                await send(.markOutgoingFailed(id: optimisticId, channel: channelName))
            }
        }
    }

    private func appendSystemMessage(_ content: String, to targetChannel: String, state: inout State) {
        let sysMsg = State.Message(
            id: UUID().uuidString,
            sender: "System",
            content: content,
            channel: targetChannel,
            timestamp: Date(),
            isOutgoing: false
        )
        state.messages.append(sysMsg)
        state.channelMessages[targetChannel, default: []].append(sysMsg)
    }

    private func handleChannelSlashCommand(
        text: String,
        channel: State.Channel,
        state: inout State
    ) -> Effect<Action> {
        let parts = text.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        let cmd = parts.first?.lowercased() ?? ""
        let arg = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines) : ""

        switch cmd {
        case "/nick":
            return handleSlashNick(arg: arg, channelName: channel.name, state: &state)
        case "/join":
            return handleSlashJoin(arg: arg, channelName: channel.name, state: &state)
        case "/part", "/leave":
            return handleSlashPart(channel: channel, state: &state)
        case "/clear":
            state.channelMessages[channel.name] = []
            state.messages = []
            ChatHistoryStore.save(channels: state.channelMessages, dms: state.dmMessages, readMarks: state.readMarks)
            return .none
        case "/me":
            return handleSlashMe(arg: arg, channelName: channel.name, state: &state)
        case "/msg":
            return handleSlashMsg(arg: arg, channelName: channel.name, state: &state)
        case "/help":
            let helpText = [
                L10n.Nighthawk.Chat.Slash.helpHeader,
                L10n.Nighthawk.Chat.Slash.helpNick,
                L10n.Nighthawk.Chat.Slash.helpJoin,
                L10n.Nighthawk.Chat.Slash.helpPart,
                L10n.Nighthawk.Chat.Slash.helpClear,
                L10n.Nighthawk.Chat.Slash.helpMe,
                L10n.Nighthawk.Chat.Slash.helpMsg,
                L10n.Nighthawk.Chat.Slash.helpHelp
            ].joined(separator: "\n")
            appendSystemMessage(helpText, to: channel.name, state: &state)
            return .none
        default:
            appendSystemMessage(L10n.Nighthawk.Chat.Slash.unknownCommand(cmd), to: channel.name, state: &state)
            return .none
        }
    }

    private func handleSlashNick(arg: String, channelName: String, state: inout State) -> Effect<Action> {
        guard !arg.isEmpty && arg.count <= DarkfiChatDefaults.maxNickLen else {
            appendSystemMessage(
                L10n.Nighthawk.Chat.Slash.invalidNick,
                to: channelName,
                state: &state
            )
            return .none
        }
        let sanitized = DarkfiChatDefaults.sanitizeNickname(arg)
        state.nickname = sanitized
        DarkfiChatDefaults.setNickname(sanitized)
        appendSystemMessage(L10n.Nighthawk.Chat.Errors.nicknameChanged(sanitized), to: channelName, state: &state)
        return .none
    }

    private func handleSlashJoin(arg: String, channelName: String, state: inout State) -> Effect<Action> {
        guard !arg.isEmpty else {
            appendSystemMessage(L10n.Nighthawk.Chat.Slash.usageJoin, to: channelName, state: &state)
            return .none
        }
        let previous = state.composerKey
        let targetChan = arg.hasPrefix("#") ? arg : "#\(arg)"
        if state.channels[id: targetChan] == nil {
            state.channels.append(State.Channel(name: targetChan))
        }
        if let joined = state.channels[id: targetChan] {
            state.selectedChannel = joined
            state.messages = IdentifiedArrayOf(uniqueElements: state.channelMessages[joined.name] ?? [])
        }
        state.moveComposer(from: previous)
        appendSystemMessage(L10n.Nighthawk.Chat.Errors.joinedChannel(targetChan), to: targetChan, state: &state)
        return .none
    }

    private func handleSlashPart(channel: State.Channel, state: inout State) -> Effect<Action> {
        let previous = state.composerKey
        let targetChan = channel.name
        state.channels.remove(id: targetChan)
        state.channelMessages.removeValue(forKey: targetChan)
        state.readMarks.removeValue(forKey: State.channelKey(channel.id))
        ChatHistoryStore.save(channels: state.channelMessages, dms: state.dmMessages, readMarks: state.readMarks)
        state.composerDrafts.removeValue(forKey: "ch:\(channel.id)")
        if let first = state.channels.first {
            state.selectedChannel = first
            state.messages = IdentifiedArrayOf(uniqueElements: state.channelMessages[first.name] ?? [])
        } else {
            state.selectedChannel = nil
            state.messages = []
        }
        state.moveComposer(from: previous)
        return .none
    }

    private func handleSlashMe(arg: String, channelName: String, state: inout State) -> Effect<Action> {
        guard !arg.isEmpty else {
            appendSystemMessage(L10n.Nighthawk.Chat.Slash.usageMe, to: channelName, state: &state)
            return .none
        }
        return sendPublicChannelMessage(
            channelName: channelName,
            text: "* \(state.nickname) \(arg)",
            notifyOffline: true,
            state: &state
        )
    }

    /// Goes the same way as a typed message, so it is shown, waits for the connection and is resent.
    /// The target and the text of `/msg`. A contact's name may have spaces: the longest name in
    /// `contactNames` that `arg` starts with is the target. Any other target is one word, or in quotes.
    static func splitMessageTarget(_ arg: String, contactNames: [String]) -> (target: String, text: String) {
        let input = arg.trimmingCharacters(in: .whitespacesAndNewlines)
        if input.hasPrefix("\""), let end = input.dropFirst().firstIndex(of: "\"") {
            let name = input[input.index(after: input.startIndex)..<end]
            return (String(name), input[input.index(after: end)...].trimmingCharacters(in: .whitespacesAndNewlines))
        }
        let words = input.split(maxSplits: 1, whereSeparator: \.isWhitespace)
        var target = words.first.map(String.init) ?? ""
        for name in contactNames where name.count > target.count {
            guard let match = input.range(of: name, options: [.caseInsensitive, .anchored]) else { continue }
            if match.upperBound == input.endIndex || input[match.upperBound].isWhitespace {
                target = String(input[match])
            }
        }
        return (target, input.dropFirst(target.count).trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private func handleSlashMsg(arg: String, channelName: String, state: inout State) -> Effect<Action> {
        let (target, content) = Self.splitMessageTarget(arg, contactNames: state.dmContacts.map(\.contactLabel))
        guard !target.isEmpty, !content.isEmpty else {
            appendSystemMessage(L10n.Nighthawk.Chat.Slash.usageMsg, to: channelName, state: &state)
            return .none
        }
        if target.hasPrefix("#") {
            return sendPublicChannelMessage(channelName: target, text: content, notifyOffline: true, state: &state)
        }
        guard let contact = state.dmContacts.first(where: {
            $0.contactLabel.caseInsensitiveCompare(target) == .orderedSame
        }) else {
            // Only a saved contact has a key to encrypt with.
            return .send(.ircBridgeError(L10n.Nighthawk.Chat.Errors.messageNotSent))
        }
        return sendDirectMessage(state: &state, text: content, targetContact: contact)
    }

    func handleMessageReceived(_ message: State.Message, state: inout State) -> Effect<Action> {
        if ChatWalletFrames.isClueKeyFrame(message.content) {
            return .none
        }
        if message.channel.hasPrefix("#") && ChatWalletFrames.isPaymentNoticeFrame(message.content) {
            return .none
        }
        let dedupId = ChatWalletFrames.canonicalDedupEventId(message.id)
        guard !state.seenEventIds.contains(dedupId) else {
            return .none
        }
        state.seenEventIds.insert(dedupId, maxCount: State.maxSeenEventIds)

        let callHandled = absorbCallFrame(message, contactId: nil, state: &state)
        if callHandled.absorbed {
            return callHandled.effect
        }

        if !message.channel.hasPrefix("#") {
            let viewingContactId = state.selectedTab == .direct ? state.selectedDmContact?.id : nil
            return .run { send in
                await deliverDirectMessage(
                    send: send,
                    message: message,
                    viewingContactId: viewingContactId
                )
            }
        }

        let isOptimisticLocal: (State.Message) -> Bool = { local in
            local.isOutgoing &&
                local.sender == message.sender &&
                local.content == message.content &&
                local.id != message.id &&
                isChatDeliveryId(local.id)
        }

        var bucket = state.channelMessages[message.channel] ?? []
        if ChatHistoryStore.wasTrimmed(message, from: bucket) { return .none }
        let removedId: String?
        if let idx = bucket.firstIndex(where: isOptimisticLocal) {
            removedId = bucket.remove(at: idx).id
        } else {
            removedId = nil
        }
        bucket.append(message)
        state.channelMessages[message.channel] = ChatHistoryStore.capped(bucket)
        if let removedId {
            state.seenEventIds.remove(ChatWalletFrames.canonicalDedupEventId(removedId))
        }

        if state.selectedTab == .channels && state.selectedChannel?.name == message.channel {
            if let removedId {
                state.messages.remove(id: removedId)
            } else if let msgIdx = state.messages.firstIndex(where: isOptimisticLocal) {
                state.messages.remove(at: msgIdx)
            }
            state.messages.append(message)
        } else if let idx = state.channels.firstIndex(where: { $0.name == message.channel }) {
            state.channels[idx].unreadCount += 1
        }

        state.dagSyncCount += 1
        ChatHistoryStore.save(channels: state.channelMessages, dms: state.dmMessages, readMarks: state.readMarks)
        ChatNotificationRouter.maybeNotify(
            ChatNotificationRouter.NotificationEvent(
                nick: message.sender,
                body: message.content,
                thread: message.channel,
                isOutgoing: message.isOutgoing,
                timestamp: message.timestamp,
                ownNick: state.nickname
            )
        )
        return .none
    }

    func handlePostBroadcastedReceipt(
        _ receipt: ChatReceipt,
        contactLabel: String,
        state: inout State
    ) -> Effect<Action> {
        guard let contact = state.dmContacts.first(where: {
            $0.contactLabel.caseInsensitiveCompare(contactLabel) == .orderedSame
        }) else { return .none }
        return sendDirectMessage(state: &state, text: ChatReceiptCodec.encode(receipt), targetContact: contact)
    }

    func handleRetryOutgoing(channel: String, text: String, state: inout State) -> Effect<Action> {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetChannel = channel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, !targetChannel.isEmpty else { return .none }
        let targetContact = targetChannel.hasPrefix("#") ? nil : state.dmContacts.first {
            $0.contactLabel.caseInsensitiveCompare(targetChannel) == .orderedSame
        }
        let removedIds = removeFailedBubbles(
            targetChannel: targetChannel,
            targetContact: targetContact,
            body: body,
            state: &state
        )
        let outboxIdsToClear = removedIds.flatMap { id -> [String] in
            let stripped = id.hasPrefix("failed-") ? String(id.dropFirst("failed-".count)) : id
            return id == stripped ? [id] : [id, stripped]
        }
        let clearFx: Effect<Action> = outboxIdsToClear.isEmpty
            ? .none
            : .run { _ in
                for oid in outboxIdsToClear {
                    await ChatOutboxStore.shared.remove(id: oid)
                }
            }
        let sendFx: Effect<Action>
        if let contact = targetContact {
            let trimmedBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
            let uriAddr: String = {
                guard trimmedBody.lowercased().hasPrefix("drk:") else { return "" }
                let after = trimmedBody.dropFirst(4)
                return String(after.prefix { $0 != "?" && $0 != "#" })
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }()
            let trimmedAddr = uriAddr.isEmpty
                ? state.receiveAddress.trimmingCharacters(in: .whitespacesAndNewlines)
                : uriAddr
            let share: (label: String, address: String)? =
                (trimmedBody.lowercased().hasPrefix("drk:") && contact.supportsWalletFrames && !trimmedAddr.isEmpty)
                    ? (label: contact.contactLabel, address: trimmedAddr)
                    : nil
            sendFx = sendDirectMessage(
                state: &state,
                text: body,
                targetContact: contact,
                shareClueAfterSuccess: share
            )
        } else if targetChannel.hasPrefix("#") {
            sendFx = sendPublicChannelMessage(
                channelName: targetChannel,
                text: body,
                notifyOffline: false,
                state: &state
            )
        } else {
            sendFx = .none
        }
        return .merge(clearFx, sendFx)
    }

    private func removeFailedBubbles(
        targetChannel: String,
        targetContact: DmContact?,
        body: String,
        state: inout State
    ) -> [String] {
        var removedIds: [String] = []
        if targetChannel.hasPrefix("#"), var bucket = state.channelMessages[targetChannel] {
            removedIds = bucket.filter { $0.id.hasPrefix("failed-") && $0.content == body }.map(\.id)
            bucket.removeAll { removedIds.contains($0.id) }
            state.channelMessages[targetChannel] = bucket
        } else if let contact = targetContact, var bucket = state.dmMessages[contact.id] {
            removedIds = bucket.filter { $0.id.hasPrefix("failed-") && $0.content == body }.map(\.id)
            bucket.removeAll { removedIds.contains($0.id) }
            state.dmMessages[contact.id] = bucket
        }
        for rid in removedIds {
            state.messages.remove(id: rid)
            state.seenEventIds.remove(rid)
        }
        if !removedIds.isEmpty {
            ChatHistoryStore.save(channels: state.channelMessages, dms: state.dmMessages, readMarks: state.readMarks)
        }
        return removedIds
    }

    func handleDmMessageReceived(contactId: String, message: State.Message, state: inout State) -> Effect<Action> {
        if ChatWalletFrames.isClueKeyFrame(message.content) {
            return .none
        }
        let callHandled = absorbCallFrame(message, contactId: contactId, state: &state)
        if callHandled.absorbed {
            return callHandled.effect
        }
        let dedupId = ChatWalletFrames.canonicalDedupEventId(message.id)
        if state.dmMessages[contactId]?.contains(where: { ChatWalletFrames.canonicalDedupEventId($0.id) == dedupId }) == true {
            return .none
        }
        let isOptimisticLocal: (State.Message) -> Bool = { local in
            local.isOutgoing &&
                local.sender == message.sender &&
                local.content == message.content &&
                local.id != message.id &&
                isChatDeliveryId(local.id)
        }
        var dmBucket = state.dmMessages[contactId, default: []]
        if ChatHistoryStore.wasTrimmed(message, from: dmBucket) { return .none }
        let removedId: String?
        if let idx = dmBucket.firstIndex(where: isOptimisticLocal) {
            removedId = dmBucket.remove(at: idx).id
        } else {
            removedId = nil
        }
        dmBucket.append(message)
        state.dmMessages[contactId] = ChatHistoryStore.capped(dmBucket)
        if let removedId {
            state.seenEventIds.remove(ChatWalletFrames.canonicalDedupEventId(removedId))
        }
        let viewing = state.selectedTab == .direct && state.selectedDmContact?.id == contactId
        if viewing {
            if let removedId {
                state.messages.remove(id: removedId)
            } else if let msgIdx = state.messages.firstIndex(where: isOptimisticLocal) {
                state.messages.remove(at: msgIdx)
            }
            state.messages.append(message)
        }
        let isNotice = ChatWalletFrames.isPaymentNoticeFrame(message.content)
        let previewText = isNotice
            ? (message.isOutgoing ? L10n.Nighthawk.Chat.paymentNoticeOutgoing : L10n.Nighthawk.Chat.paymentNoticeIncoming)
            : message.content
        if let idx = state.dmConversations.firstIndex(where: { $0.id == contactId }) {
            state.dmConversations[idx].lastMessageText = previewText
            state.dmConversations[idx].lastMessageAt = message.timestamp
            if !viewing && !message.isOutgoing {
                state.dmConversations[idx].unreadCount += 1
            }
        }
        ChatHistoryStore.save(channels: state.channelMessages, dms: state.dmMessages, readMarks: state.readMarks)
        ChatNotificationRouter.maybeNotify(
            ChatNotificationRouter.NotificationEvent(
                nick: message.sender,
                body: previewText,
                thread: message.channel.isEmpty ? contactId : message.channel,
                isOutgoing: message.isOutgoing,
                timestamp: message.timestamp,
                ownNick: state.nickname
            )
        )
        return isNotice ? .send(.resolvePaymentNotice(messageId: message.id, rawFrame: message.content)) : .none
    }
}
