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
                await send(.ircBridgeError("Offline. The message will send when chat reconnects."))
            }
        }
        return .run { send in
            do {
                _ = try sendChatMessage(channel: channelTarget, nick: nick, message: text)
            } catch {
                _ = await ChatOutboxStore.shared.enqueue(id: optimisticId, channel: channelTarget, text: text)
                await send(.ircBridgeError(L10n.Nighthawk.Chat.Errors.messageQueued))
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
        appendSystemMessage(L10n.Nighthawk.Chat.Errors.nicknameChanged(sanitized), to: channelName, state: &state)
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
        appendSystemMessage(L10n.Nighthawk.Chat.Errors.joinedChannel(targetChan), to: targetChan, state: &state)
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
                _ = try sendChatMessage(channel: channelName, nick: nick, message: actionText)
            } catch {
                await send(.ircBridgeError(L10n.Nighthawk.Chat.Errors.messageNotSent))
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
                _ = try sendChatMessage(channel: target, nick: nick, message: msgContent)
            } catch {
                await send(.ircBridgeError(L10n.Nighthawk.Chat.Errors.messageNotSent))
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

    func enqueuePendingCallSignal(peer: String, wire: String, state: inout State) {
        let trimmedPeer = peer.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedWire = wire.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPeer.isEmpty, !trimmedWire.isEmpty else { return }
        if state.pendingCallSignals.contains(where: { $0.peer == trimmedPeer && $0.wire == trimmedWire }) {
            return
        }
        let callId: String = {
            guard trimmedWire.hasPrefix(NhCallSignal.prefix) else { return "" }
            let parts = trimmedWire.dropFirst(NhCallSignal.prefix.count).split(separator: "|", omittingEmptySubsequences: false)
            return parts.count > 1 ? String(parts[1]) : ""
        }()
        let isTerminal = trimmedWire.hasPrefix("\(NhCallSignal.prefix)H|") || trimmedWire.hasPrefix("\(NhCallSignal.prefix)X|")
        if state.pendingCallSignals.count >= 32 {
            if let idx = state.pendingCallSignals.firstIndex(where: { !$0.isTerminal }) {
                state.pendingCallSignals.remove(at: idx)
            } else {
                state.pendingCallSignals.removeFirst()
            }
        }
        state.pendingCallSignals.append(
            State.PendingCallSignal(
                peer: trimmedPeer,
                wire: trimmedWire,
                callId: callId,
                isTerminal: isTerminal
            )
        )
    }

    func dispatchCallSignals(
        peer: String,
        contact: DmContact?,
        wires: [String],
        state: inout State
    ) -> Effect<Action> {
        guard !wires.isEmpty else { return .none }
        if !state.connectionState.isConnected {
            for wire in wires {
                enqueuePendingCallSignal(peer: peer, wire: wire, state: &state)
            }
            if state.callPhase == .active || state.callPhase == .outgoing || state.callPhase == .incoming {
                state.diagnosticDetail = "Reconnecting… the call continues when chat is back."
            }
            return .none
        }
        return sendCallSignalBatchEffect(
            peer: peer,
            contact: contact,
            nick: state.nickname,
            wires: wires,
            isConnected: true
        )
    }

    private func sendCallSignalEffect(
        peer: String,
        contact: DmContact?,
        nick: String,
        wire: String,
        isConnected: Bool
    ) -> Effect<Action> {
        guard isConnected else {
            return .send(.queueCallSignal(peer: peer, wire: wire))
        }
        let runtime = darkircRuntime
        return .run { send in
            do {
                _ = try sendChatMessage(channel: peer, nick: nick, message: wire)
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
                        try registerDmContact(
                            nick: targetContact.contactLabel,
                            mySecret: skBytes,
                            theirPublic: pkBytes,
                            theirPqPublic: NighthawkIdentityBridge.pqKeyBytes(targetContact.pqPublicB64)
                        )
                        _ = try sendChatMessage(channel: targetContact.contactLabel, nick: nick, message: wire)
                        return
                    } catch {}
                }
                if runtime.status() != "running" || runtime.connectionPhase() != "connected" {
                    await send(.queueCallSignal(peer: peer, wire: wire))
                } else {
                    await send(.ircBridgeError(L10n.Nighthawk.Calls.unreachable))
                }
            }
        }
    }

    func sendCallSignalBatchEffect(
        peer: String,
        contact: DmContact?,
        nick: String,
        wires: [String],
        isConnected: Bool
    ) -> Effect<Action> {
        guard isConnected, !wires.isEmpty else { return .none }
        return .merge(wires.map { wire in
            sendCallSignalEffect(
                peer: peer,
                contact: contact,
                nick: nick,
                wire: wire,
                isConnected: isConnected
            )
        })
    }

    private func callMediaPollEffect(
        peer: String,
        updates: AsyncStream<NhRtcPollUpdate>
    ) -> Effect<Action> {
        .run { send in
            for await update in updates {
                if Task.isCancelled { break }
                if !update.outgoingSignals.isEmpty {
                    await send(.sendCallSignalWires(peer: peer, wires: update.outgoingSignals))
                }
                await send(.callMediaStateUpdated(
                    callId: update.callId,
                    mediaLinked: update.mediaLinked,
                    sasCode: update.sasCode
                ))
            }
        }
        .cancellable(id: CancelID.callMedia, cancelInFlight: true)
    }

    /// Applies candidates that arrived before the offer for `callId`; returns any engine replies.
    private func applyEarlyCallCandidates(
        peer: String,
        callId: String,
        iceConfig: NhCallIceConfig,
        nowUnixS: UInt64,
        state: inout State
    ) -> [String] {
        var replies: [String] = []
        for wire in state.earlyCallCandidates.take(peer: peer, callId: callId) {
            guard let cand = NhCallSignal.decodeCandidate(wire, nowUnixS: nowUnixS),
                  iceConfig.allowsCandidate(cand.candidateType) else { continue }
            let duplicate = state.callRemoteCandidates.contains {
                $0.address == cand.address && $0.port == cand.port
                    && $0.transport == cand.transport && $0.candidateType == cand.candidateType
            }
            if !duplicate {
                if iceConfig.prefersTurnRelay && cand.candidateType == .relay {
                    state.callRemoteCandidates.insert(cand, at: 0)
                } else {
                    state.callRemoteCandidates.append(cand)
                }
            }
            replies.append(contentsOf: NhRtcMediaController.shared.applyRemoteSignal(wire: wire))
        }
        return replies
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
            state.diagnosticDetail = L10n.Nighthawk.Calls.chatOffline
            return .none
        }
        var bytes = [UInt8](repeating: 0, count: 8)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let callId = bytes.map { String(format: "%02x", $0) }.joined()
        let unixS = UInt64(Date().timeIntervalSince1970)
        let iceConfig = NhCallIceConfig.current(
            disableDirectConnection: userStoredPreferences.disableDirectConnection(),
            relaySocksPort: NhCallIceConfig.relaySocksPort(
                network: state.privacyNetwork,
                torPort: UInt16(userStoredPreferences.torSocksPort() ?? "") ?? 9050
            )
        )
        let started = NhRtcMediaController.shared.startOutgoing(
            callId: callId,
            video: video,
            iceConfig: iceConfig
        )
        let localFp = started?.result.localDtlsFpHex ?? String(repeating: "00", count: 32)
        let localUfrag = started?.result.localUfrag ?? "nh\(callId.prefix(6))"
        let wire = started?.result.offerWire ?? NhCallSignal.encode(
            NhCallFrame(
                kind: .offer,
                callId: callId,
                unixS: unixS,
                video: video,
                iceUfrag: localUfrag,
                dtlsFpHex: localFp
            )
        )
        guard let wire else { return .none }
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
            video ? L10n.Nighthawk.Calls.outgoingVideo : L10n.Nighthawk.Calls.outgoingAudio,
            contactId: contact.id,
            peerLabel: peer,
            state: &state
        )
        let sendFx = sendCallSignalEffect(
            peer: peer,
            contact: contact,
            nick: state.nickname,
            wire: wire,
            isConnected: state.connectionState.isConnected
        )
        if let updates = started?.updates {
            return .merge(sendFx, callMediaPollEffect(peer: peer, updates: updates))
        }
        return sendFx
    }

    /// Matches the offer frame TTL window: an older queued Answer belongs to a stale call.
    static let pendingNotificationAnswerTtl: TimeInterval = 45

    func answerCall(withVideo: Bool? = nil, state: inout State) -> Effect<Action> {
        guard state.callPhase == .incoming, let peer = state.callPeer else { return .none }
        let acceptedVideo = state.callVideo && (withVideo ?? state.callVideo)
        // Stop ringer and cancel alert before AVAudioEngine configures voiceChat.
        stopCallFeedback()
        let answered = NhRtcMediaController.shared.acceptIncoming(acceptVideo: acceptedVideo)
        let localFp = answered?.localDtlsFpHex ?? String(repeating: "00", count: 32)
        let localUfrag = answered?.localUfrag ?? "nh\(state.callId.prefix(6))"
        let wire = answered?.answerWire ?? NhCallSignal.encode(
            NhCallFrame(
                kind: .answer,
                callId: state.callId,
                unixS: UInt64(Date().timeIntervalSince1970),
                video: acceptedVideo,
                iceUfrag: localUfrag,
                dtlsFpHex: localFp
            )
        )
        guard let wire else { return .none }
        state.callPhase = .active
        // Audio-only answer of a video offer: the call is audio now (hides strip / cam toggle).
        state.callVideo = acceptedVideo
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
            acceptedVideo ? L10n.Nighthawk.Calls.acceptedVideo : L10n.Nighthawk.Calls.acceptedAudio,
            contactId: contact?.id,
            peerLabel: peer,
            state: &state
        )
        return dispatchCallSignals(
            peer: peer,
            contact: contact,
            wires: [wire],
            state: &state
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

    /// Unanswered incoming ring: stop the ringer, reject to the caller, log a missed call.
    static let incomingRingTimeoutSeconds = 45

    func handleIncomingRingTimeout(callId: String, state: inout State) -> Effect<Action> {
        guard state.callPhase == .incoming, state.callId == callId else { return .none }
        return finishCall(kind: .reject, logLabel: "Missed call", state: &state)
    }

    private func finishCall(kind: NhCallKind, logLabel: String, state: inout State) -> Effect<Action> {
        stopCallFeedback()
        guard let peer = state.callPeer, !state.callId.isEmpty else {
            NhRtcMediaController.shared.stop(emitEndSignal: false)
            state.callPhase = nil
            state.callPeerRinging = false
            state.callMediaLinked = false
            return .cancel(id: CancelID.callMedia)
        }
        let engineWire = NhRtcMediaController.shared.stop(emitEndSignal: true)
        let wire = engineWire ?? NhCallSignal.encode(
            NhCallFrame(
                kind: kind,
                callId: state.callId,
                unixS: UInt64(Date().timeIntervalSince1970),
                video: state.callVideo
            )
        )
        rememberTerminatedCallId(state.callId, state: &state)
        state.callPhase = .ended
        state.callPeerRinging = false
        state.callMediaLinked = false
        let contact = state.dmContacts.first {
            $0.contactLabel.caseInsensitiveCompare(peer) == .orderedSame
        }
        appendDmSystemMessage(logLabel, contactId: contact?.id, peerLabel: peer, state: &state)
        guard let wire else {
            return .cancel(id: CancelID.callMedia)
        }
        return .merge(
            .cancel(id: CancelID.callMedia),
            dispatchCallSignals(
                peer: peer,
                contact: contact,
                wires: [wire],
                state: &state
            )
        )
    }

    private func startCallFeedback(video: Bool, notify: Bool, peer: String?) {
        NighthawkSounds.ring(video: video)
        if notify {
            ChatNotificationRouter.notifyIncomingCall(video: video, peer: peer)
        }
    }

    private func stopCallFeedback() {
        NighthawkSounds.stopRing()
        ChatNotificationRouter.cancelCallAlert()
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
        let iceConfig = NhCallIceConfig.current(
            disableDirectConnection: userStoredPreferences.disableDirectConnection(),
            relaySocksPort: NhCallIceConfig.relaySocksPort(
                network: state.privacyNetwork,
                torPort: UInt16(userStoredPreferences.torSocksPort() ?? "") ?? 9050
            )
        )
        let trimmedChannel = message.channel.trimmingCharacters(in: .whitespacesAndNewlines)
        // Calls only ride a contact's encrypted DM. A public `#channel` line is
        // unauthenticated (anyone can post it), so absorb it without ringing.
        if trimmedChannel.hasPrefix("#") {
            return (true, .none)
        }
        let matchedContact = state.dmContacts.first {
            $0.id == contactId
                || $0.contactLabel.caseInsensitiveCompare(trimmedChannel) == .orderedSame
                || $0.theirPublicB58 == trimmedChannel
                || ($0.nhId?.caseInsensitiveCompare(trimmedChannel) == .orderedSame)
        }
        let peer = matchedContact?.contactLabel ?? (trimmedChannel.isEmpty ? message.channel : trimmedChannel)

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
                let extra = NhRtcMediaController.shared.applyRemoteSignal(wire: message.content)
                if !extra.isEmpty {
                    let contact = state.dmContacts.first {
                        $0.id == contactId || $0.contactLabel.caseInsensitiveCompare(peer) == .orderedSame
                    }
                    return (
                        true,
                        dispatchCallSignals(
                            peer: peer,
                            contact: contact,
                            wires: extra,
                            state: &state
                        )
                    )
                }
            } else if !message.isOutgoing,
                      state.callId != cand.callId,
                      !state.terminatedCallIds.contains(cand.callId) {
                // The DAG can hand us a trickled candidate just before its offer.
                state.earlyCallCandidates.hold(peer: peer, callId: cand.callId, wire: message.content)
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
                    frame.video ? L10n.Nighthawk.Calls.incomingVideo : L10n.Nighthawk.Calls.incomingAudio,
                    contactId: contactId,
                    peerLabel: peer,
                    state: &state
                )
                let prepared = NhRtcMediaController.shared.prepareIncomingOffer(
                    callId: frame.callId,
                    offerWire: message.content,
                    video: frame.video,
                    iceConfig: iceConfig
                )
                let contact = state.dmContacts.first {
                    $0.id == contactId || $0.contactLabel.caseInsensitiveCompare(peer) == .orderedSame
                }
                let earlyWires = applyEarlyCallCandidates(
                    peer: peer,
                    callId: frame.callId,
                    iceConfig: iceConfig,
                    nowUnixS: nowUnixS,
                    state: &state
                )
                var ringingWires: [String]
                if let prepared, !prepared.immediateSignals.isEmpty {
                    ringingWires = prepared.immediateSignals
                } else if let fallback = NhCallSignal.encode(
                    NhCallFrame(
                        kind: .ringing,
                        callId: frame.callId,
                        unixS: nowUnixS,
                        video: frame.video
                    )
                ) {
                    ringingWires = [fallback]
                } else {
                    ringingWires = []
                }
                ringingWires.append(contentsOf: earlyWires)
                let sendFx = dispatchCallSignals(
                    peer: peer,
                    contact: contact,
                    wires: ringingWires,
                    state: &state
                )
                startCallFeedback(video: frame.video, notify: true, peer: peer)
                let ringCallId = frame.callId
                let ringTimeout: Effect<Action> = .run { [clock] send in
                    try await clock.sleep(for: .seconds(Self.incomingRingTimeoutSeconds))
                    await send(.incomingRingTimedOut(callId: ringCallId))
                }
                .cancellable(id: CancelID.incomingRingTimeout, cancelInFlight: true)
                var offerFx: Effect<Action> = .merge(sendFx, ringTimeout)
                if let updates = prepared?.updates {
                    offerFx = .merge(offerFx, callMediaPollEffect(peer: peer, updates: updates))
                }
                if let queuedAt = state.pendingNotificationAnswerAt {
                    state.pendingNotificationAnswerAt = nil
                    if Date().timeIntervalSince(queuedAt) < Self.pendingNotificationAnswerTtl {
                        offerFx = .merge(offerFx, answerCall(withVideo: nil, state: &state))
                    }
                }
                return (true, offerFx)
            }
        case .ringing:
            if !message.isOutgoing && state.callId == frame.callId && state.callPhase == .outgoing && !state.callPeerRinging {
                state.callPeerRinging = true
                _ = NhRtcMediaController.shared.applyRemoteSignal(wire: message.content)
                appendDmSystemMessage("Ringing…", contactId: contactId, peerLabel: peer, state: &state)
            }
        case .answer:
            if !message.isOutgoing && state.callId == frame.callId && state.callPhase == .outgoing {
                stopCallFeedback()
                state.callPhase = .active
                state.callPeerRinging = false
                state.callVideo = state.callVideo && frame.video
                state.callVideoEnabled = state.callVideo
                state.callRemoteUfrag = frame.iceUfrag
                state.callRemoteDtlsFpHex = frame.dtlsFpHex
                state.callSasCode = NhCallSignal.deriveSas(
                    callId: frame.callId,
                    fpA: state.callLocalDtlsFpHex,
                    fpB: frame.dtlsFpHex
                )
                appendDmSystemMessage(L10n.Nighthawk.Calls.answered, contactId: contactId, peerLabel: peer, state: &state)
                let outgoing = NhRtcMediaController.shared.applyRemoteSignal(
                    wire: message.content,
                    isAnswer: true,
                    answerHasVideo: frame.video
                )
                if !outgoing.isEmpty {
                    let contact = state.dmContacts.first {
                        $0.id == contactId || $0.contactLabel.caseInsensitiveCompare(peer) == .orderedSame
                    }
                    return (
                        true,
                        dispatchCallSignals(
                            peer: peer,
                            contact: contact,
                            wires: outgoing,
                            state: &state
                        )
                    )
                }
                return (true, .none)
            }
        case .hangup:
            rememberTerminatedCallId(frame.callId, state: &state)
            if !message.isOutgoing && state.callId == frame.callId && state.callPhase != nil && state.callPhase != .ended {
                stopCallFeedback()
                NhRtcMediaController.shared.stop(emitEndSignal: false)
                state.callPhase = .ended
                state.callPeerRinging = false
                state.callMediaLinked = false
                appendDmSystemMessage(L10n.Nighthawk.Calls.ended, contactId: contactId, peerLabel: peer, state: &state)
                return (true, .cancel(id: CancelID.callMedia))
            }
        case .reject:
            rememberTerminatedCallId(frame.callId, state: &state)
            if !message.isOutgoing && state.callId == frame.callId && state.callPhase != nil && state.callPhase != .ended {
                stopCallFeedback()
                NhRtcMediaController.shared.stop(emitEndSignal: false)
                state.callPhase = .ended
                state.callPeerRinging = false
                state.callMediaLinked = false
                appendDmSystemMessage(L10n.Nighthawk.Calls.declined, contactId: contactId, peerLabel: peer, state: &state)
                return (true, .cancel(id: CancelID.callMedia))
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
                _ = try sendChatMessage(channel: channelName, nick: nick, message: encoded)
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
