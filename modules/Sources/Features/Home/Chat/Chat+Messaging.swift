//
//  Chat+Messaging.swift
//  Home
//
//  Public channel sending, slash commands, incoming message handling, and payment receipts for Chat.
//

import ComposableArchitecture
import Security
import DarkfiCore
import Foundation
import Models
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

        let offline = !state.connectionState.isConnected
        let message = State.Message(
            id: offline ? "queued-\(UUID().uuidString)" : "local-\(UUID().uuidString)",
            sender: state.nickname,
            content: text,
            channel: channel.name,
            isOutgoing: true
        )
        state.messages.append(message)
        state.channelMessages[channel.name, default: []].append(message)
        state.seenEventIds.insert(message.id)
        ChatHistoryStore.save(channels: state.channelMessages, dms: state.dmMessages)

        let channelTarget = channel.name
        let nick = state.nickname
        let optimisticId = message.id
        if offline {
            return .run { send in
                _ = await ChatOutboxStore.shared.enqueue(id: optimisticId, channel: channelTarget, text: text)
                await send(.ircBridgeError("Queued offline — will send when DarkIRC reconnects"))
            }
        }
        return .run { send in
            do {
                try sendChatMessage(channel: channelTarget, nick: nick, message: text)
            } catch {
                _ = await ChatOutboxStore.shared.enqueue(id: optimisticId, channel: channelTarget, text: text)
                await send(.ircBridgeError("Send failed; queued for retry: \(error.localizedDescription)"))
                await send(.markOutgoingFailed(id: optimisticId, channel: channelTarget))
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
            return .none
        case "/me":
            return handleSlashMe(arg: arg, channelName: channel.name, state: &state)
        case "/msg":
            return handleSlashMsg(arg: arg, channelName: channel.name, state: &state)
        case "/help":
            let helpText = [
                "Available DarkIRC commands:",
                "  /nick <name> — Change nickname (1–24 characters)",
                "  /join <#channel> — Join or switch to channel",
                "  /part — Leave current channel",
                "  /clear — Clear messages in current view",
                "  /me <action> — Send action message (* nick action)",
                "  /msg <target> <text> — Send message to channel or nick",
                "  /help — Show this help message"
            ].joined(separator: "\n")
            appendSystemMessage(helpText, to: channel.name, state: &state)
            return .none
        default:
            appendSystemMessage("Unknown command '\(cmd)'. Type /help for DarkIRC commands.", to: channel.name, state: &state)
            return .none
        }
    }

    private func handleSlashNick(arg: String, channelName: String, state: inout State) -> Effect<Action> {
        guard !arg.isEmpty && arg.count <= DarkfiChatDefaults.maxNickLen else {
            appendSystemMessage(
                "Invalid nickname. Usage: /nick <name> (1–24 alphanumeric/underscore characters)",
                to: channelName,
                state: &state
            )
            return .none
        }
        let sanitized = DarkfiChatDefaults.sanitizeNickname(arg)
        state.nickname = sanitized
        DarkfiChatDefaults.setNickname(sanitized)
        appendSystemMessage("Your nickname is now: \(sanitized)", to: channelName, state: &state)
        return .none
    }

    private func handleSlashJoin(arg: String, channelName: String, state: inout State) -> Effect<Action> {
        guard !arg.isEmpty else {
            appendSystemMessage("Usage: /join <#channel>", to: channelName, state: &state)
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
        appendSystemMessage("Joined channel: \(targetChan)", to: targetChan, state: &state)
        return .none
    }

    private func handleSlashPart(channel: State.Channel, state: inout State) -> Effect<Action> {
        let previous = state.composerKey
        let targetChan = channel.name
        state.channels.remove(id: targetChan)
        state.channelMessages.removeValue(forKey: targetChan)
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
            appendSystemMessage("Usage: /me <action>", to: channelName, state: &state)
            return .none
        }
        let actionText = "* \(state.nickname) \(arg)"
        let message = State.Message(
            sender: state.nickname,
            content: actionText,
            channel: channelName,
            isOutgoing: true
        )
        state.messages.append(message)
        state.channelMessages[channelName, default: []].append(message)
        state.seenEventIds.insert(message.id)
        let nick = state.nickname
        let optimisticId = message.id
        return .run { send in
            do {
                try sendChatMessage(channel: channelName, nick: nick, message: actionText)
            } catch {
                await send(.ircBridgeError("Send failed: \(error.localizedDescription)"))
                await send(.removeOptimisticMessage(id: optimisticId, channel: channelName))
            }
        }
    }

    private func handleSlashMsg(arg: String, channelName: String, state: inout State) -> Effect<Action> {
        let msgParts = arg.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard msgParts.count == 2 else {
            appendSystemMessage("Usage: /msg <target> <message>", to: channelName, state: &state)
            return .none
        }
        let target = String(msgParts[0]).trimmingCharacters(in: .whitespacesAndNewlines)
        let msgContent = String(msgParts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
        let nick = state.nickname
        return .run { send in
            do {
                try sendChatMessage(channel: target, nick: nick, message: msgContent)
            } catch {
                await send(.ircBridgeError("Send /msg failed: \(error.localizedDescription)"))
            }
        }
    }

    private func appendDmSystemMessage(_ content: String, contactId: String?, peerLabel: String, state: inout State) {
        let resolvedContactId = contactId
            ?? state.dmContacts.first(where: {
                $0.contactLabel.caseInsensitiveCompare(peerLabel) == .orderedSame
            })?.id
        let sysMsg = State.Message(
            id: "system-\(UUID().uuidString)",
            sender: "System",
            content: content,
            channel: peerLabel,
            timestamp: Date(),
            isOutgoing: false
        )
        if let resolvedContactId {
            state.dmMessages[resolvedContactId, default: []].append(sysMsg)
            if state.selectedTab == .direct && state.selectedDmContact?.id == resolvedContactId {
                state.messages.append(sysMsg)
            }
        } else {
            state.channelMessages[peerLabel, default: []].append(sysMsg)
            if state.selectedTab == .direct && state.selectedDmContact?.contactLabel == peerLabel {
                state.messages.append(sysMsg)
            }
        }
    }

    private func sendCallSignalEffect(
        peer: String,
        contact: DmContact?,
        nick: String,
        wire: String,
        isConnected: Bool
    ) -> Effect<Action> {
        guard isConnected else {
            return .send(.ircBridgeError("DarkIRC is offline — connect before placing a call."))
        }
        return .run { send in
            do {
                try sendChatMessage(channel: peer, nick: nick, message: wire)
            } catch {
                let targetContact: DmContact?
                if let contact {
                    targetContact = contact
                } else {
                    targetContact = await DarkircCryptoStore.shared.findContact(byLabel: peer)
                }
                if let targetContact,
                   let skBytes = Base58.decode(targetContact.mySecretB58), skBytes.count == 32,
                   let pkBytes = Base58.decode(targetContact.theirPublicB58), pkBytes.count == 32 {
                    do {
                        try registerDmContactEx(
                            nick: targetContact.contactLabel,
                            mySecret: skBytes,
                            theirPublic: pkBytes,
                            ratchetCapable: targetContact.ratchetCapable
                        )
                        try sendChatMessage(channel: targetContact.contactLabel, nick: nick, message: wire)
                        return
                    } catch {}
                }
                await send(.ircBridgeError("Call signal failed: \(error.localizedDescription)"))
            }
        }
    }

    private func rememberTerminatedCallId(_ callId: String, state: inout State) {
        guard !callId.isEmpty else { return }
        if state.terminatedCallIds.count >= 256 {
            state.terminatedCallIds.removeFirst()
        }
        state.terminatedCallIds.insert(callId)
    }

    func placeCall(video: Bool, state: inout State) -> Effect<Action> {
        guard let contact = state.selectedDmContact else { return .none }
        let peer = contact.contactLabel
        guard state.connectionState.isConnected else {
            state.diagnosticDetail = "Connect DarkIRC before calling."
            return .none
        }
        var bytes = [UInt8](repeating: 0, count: 8)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let callId = bytes.map { String(format: "%02x", $0) }.joined()
        let unixS = UInt64(Date().timeIntervalSince1970)
        let localFp = String(repeating: "00", count: 32)
        let iceConfig = NhCallIceConfig.current(disableDirectConnection: userStoredPreferences.disableDirectConnection())
        let frame = NhCallFrame(
            kind: .offer,
            callId: callId,
            unixS: unixS,
            video: video,
            iceUfrag: "nh\(callId.prefix(6))",
            dtlsFpHex: localFp
        )
        guard let wire = NhCallSignal.encode(frame) else { return .none }
        state.callPhase = .outgoing
        state.callPeer = peer
        state.callId = callId
        state.callVideo = video
        state.callPeerRinging = false
        state.callMuted = false
        state.callVideoEnabled = video
        state.callLocalDtlsFpHex = localFp
        state.callRemoteUfrag = ""
        state.callRemoteDtlsFpHex = ""
        state.callRemoteCandidates = []
        state.callSasCode = nil
        state.callIcePolicySummary = iceConfig.policySummary()
        state.callMediaLinked = false
        appendDmSystemMessage(
            video ? "Outgoing video call" : "Outgoing audio call",
            contactId: contact.id,
            peerLabel: peer,
            state: &state
        )
        return sendCallSignalEffect(
            peer: peer,
            contact: contact,
            nick: state.nickname,
            wire: wire,
            isConnected: state.connectionState.isConnected
        )
    }

    func answerCall(withVideo: Bool? = nil, state: inout State) -> Effect<Action> {
        guard state.callPhase == .incoming, let peer = state.callPeer else { return .none }
        let acceptedVideo = state.callVideo && (withVideo ?? state.callVideo)
        let localFp = String(repeating: "00", count: 32)
        let frame = NhCallFrame(
            kind: .answer,
            callId: state.callId,
            unixS: UInt64(Date().timeIntervalSince1970),
            video: acceptedVideo,
            iceUfrag: "nh\(state.callId.prefix(6))",
            dtlsFpHex: localFp
        )
        guard let wire = NhCallSignal.encode(frame) else { return .none }
        state.callPhase = .active
        state.callVideoEnabled = acceptedVideo
        state.callLocalDtlsFpHex = localFp
        state.callSasCode = NhCallSignal.deriveSas(
            callId: state.callId,
            fpA: localFp,
            fpB: state.callRemoteDtlsFpHex
        )
        let contact = state.dmContacts.first {
            $0.contactLabel.caseInsensitiveCompare(peer) == .orderedSame
        }
        appendDmSystemMessage(
            acceptedVideo ? "Accepted video call" : "Accepted audio call",
            contactId: contact?.id,
            peerLabel: peer,
            state: &state
        )
        return sendCallSignalEffect(
            peer: peer,
            contact: contact,
            nick: state.nickname,
            wire: wire,
            isConnected: state.connectionState.isConnected
        )
    }

    func declineCall(state: inout State) -> Effect<Action> {
        guard state.callPhase == .incoming else {
            return endCall(state: &state)
        }
        return finishCall(kind: .reject, logLabel: "Call declined", state: &state)
    }

    func endCall(state: inout State) -> Effect<Action> {
        if state.callPhase == .incoming {
            return finishCall(kind: .reject, logLabel: "Call declined", state: &state)
        }
        return finishCall(kind: .hangup, logLabel: "Call ended", state: &state)
    }

    private func finishCall(kind: NhCallKind, logLabel: String, state: inout State) -> Effect<Action> {
        guard let peer = state.callPeer, !state.callId.isEmpty else {
            state.callPhase = nil
            return .none
        }
        let frame = NhCallFrame(
            kind: kind,
            callId: state.callId,
            unixS: UInt64(Date().timeIntervalSince1970),
            video: state.callVideo
        )
        let wire = NhCallSignal.encode(frame)
        rememberTerminatedCallId(state.callId, state: &state)
        state.callPhase = .ended
        let contact = state.dmContacts.first {
            $0.contactLabel.caseInsensitiveCompare(peer) == .orderedSame
        }
        appendDmSystemMessage(logLabel, contactId: contact?.id, peerLabel: peer, state: &state)
        guard let wire, state.connectionState.isConnected else { return .none }
        return sendCallSignalEffect(
            peer: peer,
            contact: contact,
            nick: state.nickname,
            wire: wire,
            isConnected: true
        )
    }

    func absorbCallFrame(
        _ message: State.Message,
        contactId: String? = nil,
        state: inout State
    ) -> (absorbed: Bool, effect: Effect<Action>) {
        guard NhCallSignal.isCall(message.content) else {
            return (false, .none)
        }
        let nowUnixS = UInt64(Date().timeIntervalSince1970)
        let iceConfig = NhCallIceConfig.current(disableDirectConnection: userStoredPreferences.disableDirectConnection())
        let peer = message.channel

        if let cand = NhCallSignal.decodeCandidate(message.content, nowUnixS: nowUnixS) {
            if !message.isOutgoing,
               state.callId == cand.callId,
               state.callPhase != nil,
               state.callPhase != .ended,
               iceConfig.allowsCandidate(cand.candidateType) {
                let duplicate = state.callRemoteCandidates.contains { existing in
                    existing.address == cand.address
                        && existing.port == cand.port
                        && existing.transport == cand.transport
                        && existing.candidateType == cand.candidateType
                }
                if !duplicate {
                    if iceConfig.prefersTurnRelay && cand.candidateType == .relay {
                        state.callRemoteCandidates.insert(cand, at: 0)
                    } else {
                        state.callRemoteCandidates.append(cand)
                    }
                }
            }
            return (true, .none)
        }

        guard let frame = NhCallSignal.decode(message.content, nowUnixS: nowUnixS) else {
            // Never allow expired or malformed NHCALL1: frames to render as chat bubbles.
            return (true, .none)
        }

        switch frame.kind {
        case .offer:
            if message.isOutgoing || state.terminatedCallIds.contains(frame.callId) {
                return (true, .none)
            }
            if state.callPhase == nil || state.callPhase == .ended {
                state.callPhase = .incoming
                state.callPeer = peer
                state.callId = frame.callId
                state.callVideo = frame.video
                state.callPeerRinging = false
                state.callMuted = false
                state.callVideoEnabled = frame.video
                state.callLocalDtlsFpHex = ""
                state.callRemoteUfrag = frame.iceUfrag
                state.callRemoteDtlsFpHex = frame.dtlsFpHex
                state.callRemoteCandidates = []
                state.callSasCode = nil
                state.callIcePolicySummary = iceConfig.policySummary()
                state.callMediaLinked = false
                appendDmSystemMessage(
                    frame.video ? "Incoming video call" : "Incoming audio call",
                    contactId: contactId,
                    peerLabel: peer,
                    state: &state
                )
                let ringing = NhCallFrame(
                    kind: .ringing,
                    callId: frame.callId,
                    unixS: nowUnixS,
                    video: frame.video
                )
                if let wire = NhCallSignal.encode(ringing), state.connectionState.isConnected {
                    let contact = state.dmContacts.first {
                        $0.id == contactId || $0.contactLabel.caseInsensitiveCompare(peer) == .orderedSame
                    }
                    return (
                        true,
                        sendCallSignalEffect(
                            peer: peer,
                            contact: contact,
                            nick: state.nickname,
                            wire: wire,
                            isConnected: true
                        )
                    )
                }
            }
        case .ringing:
            if !message.isOutgoing && state.callId == frame.callId && state.callPhase == .outgoing && !state.callPeerRinging {
                state.callPeerRinging = true
                appendDmSystemMessage("Ringing…", contactId: contactId, peerLabel: peer, state: &state)
            }
        case .answer:
            if !message.isOutgoing && state.callId == frame.callId && state.callPhase == .outgoing {
                state.callPhase = .active
                state.callVideoEnabled = state.callVideo && frame.video
                state.callRemoteUfrag = frame.iceUfrag
                state.callRemoteDtlsFpHex = frame.dtlsFpHex
                state.callSasCode = NhCallSignal.deriveSas(
                    callId: frame.callId,
                    fpA: state.callLocalDtlsFpHex,
                    fpB: frame.dtlsFpHex
                )
                appendDmSystemMessage("Call answered", contactId: contactId, peerLabel: peer, state: &state)
            }
        case .hangup:
            rememberTerminatedCallId(frame.callId, state: &state)
            if !message.isOutgoing && state.callId == frame.callId && state.callPhase != nil && state.callPhase != .ended {
                state.callPhase = .ended
                appendDmSystemMessage("Call ended", contactId: contactId, peerLabel: peer, state: &state)
            }
        case .reject:
            rememberTerminatedCallId(frame.callId, state: &state)
            if !message.isOutgoing && state.callId == frame.callId && state.callPhase != nil && state.callPhase != .ended {
                state.callPhase = .ended
                appendDmSystemMessage("Call declined", contactId: contactId, peerLabel: peer, state: &state)
            }
        }
        return (true, .none)
    }

    func handleMessageReceived(_ message: State.Message, state: inout State) -> Effect<Action> {
        guard !state.seenEventIds.contains(message.id) else {
            return .none
        }
        state.seenEventIds.insert(message.id)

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

        if state.seenEventIds.count > 10_000 {
            state.seenEventIds = []
        }

        let isOptimisticLocal: (State.Message) -> Bool = { local in
            local.isOutgoing &&
                local.sender == message.sender &&
                local.content == message.content &&
                local.id != message.id &&
                isChatDeliveryId(local.id)
        }

        var bucket = state.channelMessages[message.channel] ?? []
        let removedIds = Set(bucket.filter(isOptimisticLocal).map(\.id))
        bucket.removeAll(where: isOptimisticLocal)
        bucket.append(message)
        state.channelMessages[message.channel] = bucket
        for removed in removedIds {
            state.seenEventIds.remove(removed)
        }

        if state.selectedChannel?.name == message.channel {
            state.messages.removeAll(where: isOptimisticLocal)
            state.messages.append(message)
        } else if let idx = state.channels.firstIndex(where: { $0.name == message.channel }) {
            state.channels[idx].unreadCount += 1
        }

        state.dagSyncCount += 1
        ChatHistoryStore.save(channels: state.channelMessages, dms: state.dmMessages)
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

    func handlePostBroadcastedReceipt(_ receipt: ChatReceipt, channel: String?, state: inout State) -> Effect<Action> {
        let encoded = ChatReceiptCodec.encode(receipt)
        let target = channel?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let target, !target.isEmpty, !target.hasPrefix("#"),
           let contact = state.dmContacts.first(where: {
               $0.contactLabel.caseInsensitiveCompare(target) == .orderedSame
           }) {
            return sendDirectMessage(state: &state, text: encoded, targetContact: contact)
        }
        let targetChannel = (target?.isEmpty == false ? target : nil) ?? state.selectedChannel?.name
        guard let channelName = targetChannel, !channelName.isEmpty else { return .none }
        let offline = !state.connectionState.isConnected
        let message = State.Message(
            id: offline ? "queued-\(UUID().uuidString)" : "local-\(UUID().uuidString)",
            sender: state.nickname,
            content: encoded,
            channel: channelName,
            isOutgoing: true
        )
        state.channelMessages[channelName, default: []].append(message)
        if state.selectedTab == .channels && state.selectedChannel?.name == channelName {
            state.messages.append(message)
        }
        state.seenEventIds.insert(message.id)
        ChatHistoryStore.save(channels: state.channelMessages, dms: state.dmMessages)
        let nick = state.nickname
        let optimisticId = message.id
        if offline {
            return .run { _ in
                _ = await ChatOutboxStore.shared.enqueue(id: optimisticId, channel: channelName, text: encoded)
            }
        }
        return .run { send in
            do {
                try sendChatMessage(channel: channelName, nick: nick, message: encoded)
            } catch {
                _ = await ChatOutboxStore.shared.enqueue(id: optimisticId, channel: channelName, text: encoded)
                await send(.markOutgoingFailed(id: optimisticId, channel: channelName))
            }
        }
    }

    func handleRetryOutgoing(channel: String, text: String, state: inout State) -> Effect<Action> {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return .none }
        var removedIds: [String] = []
        if var bucket = state.channelMessages[channel] {
            for msg in bucket where msg.id.hasPrefix("failed-") && msg.content == body {
                removedIds.append(msg.id)
            }
            bucket.removeAll { msg in removedIds.contains(msg.id) }
            state.channelMessages[channel] = bucket
        }
        if let contact = state.dmContacts.first(where: {
            $0.contactLabel.caseInsensitiveCompare(channel) == .orderedSame
        }), var bucket = state.dmMessages[contact.id] {
            for msg in bucket where msg.id.hasPrefix("failed-") && msg.content == body {
                removedIds.append(msg.id)
            }
            bucket.removeAll { msg in removedIds.contains(msg.id) }
            state.dmMessages[contact.id] = bucket
        }
        for rid in removedIds {
            state.messages.remove(id: rid)
            state.seenEventIds.remove(rid)
        }
        if !removedIds.isEmpty {
            ChatHistoryStore.save(channels: state.channelMessages, dms: state.dmMessages)
        }
        let outboxIdsToClear = removedIds.map { id in
            id.hasPrefix("failed-") ? String(id.dropFirst("failed-".count)) : id
        }
        state.composedMessage = body
        return .merge(
            .run { _ in
                for oid in outboxIdsToClear {
                    await ChatOutboxStore.shared.remove(id: oid)
                }
            },
            .send(.sendMessage)
        )
    }

    func handleDmMessageReceived(contactId: String, message: State.Message, state: inout State) -> Effect<Action> {
        let callHandled = absorbCallFrame(message, contactId: contactId, state: &state)
        if callHandled.absorbed {
            return callHandled.effect
        }
        if state.dmMessages[contactId]?.contains(where: { $0.id == message.id }) == true {
            return .none
        }
        let isOptimisticLocal: (State.Message) -> Bool = { local in
            local.isOutgoing &&
                local.sender == message.sender &&
                local.content == message.content &&
                local.id != message.id &&
                isChatDeliveryId(local.id)
        }
        state.dmMessages[contactId, default: []].removeAll(where: isOptimisticLocal)
        state.dmMessages[contactId, default: []].append(message)
        let viewing = state.selectedTab == .direct && state.selectedDmContact?.id == contactId
        if viewing {
            state.messages.removeAll(where: isOptimisticLocal)
            state.messages.append(message)
        }
        if let idx = state.dmConversations.firstIndex(where: { $0.id == contactId }) {
            state.dmConversations[idx].lastMessageText = message.content
            state.dmConversations[idx].lastMessageAt = message.timestamp
            if !viewing && !message.isOutgoing {
                state.dmConversations[idx].unreadCount += 1
            }
        }
        ChatHistoryStore.save(channels: state.channelMessages, dms: state.dmMessages)
        ChatNotificationRouter.maybeNotify(
            ChatNotificationRouter.NotificationEvent(
                nick: message.sender,
                body: message.content,
                thread: message.channel.isEmpty ? contactId : message.channel,
                isOutgoing: message.isOutgoing,
                timestamp: message.timestamp,
                ownNick: state.nickname
            )
        )
        return .none
    }
}
