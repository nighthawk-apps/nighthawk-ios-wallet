//
//  Chat+Connection.swift
//  Home
//
//  Connection lifecycle, tunnel polling, and FUD offer policy handling for Chat.
//

import ComposableArchitecture
import DarkfiCore
import Foundation
import Models
import SubsonicClient
import SwiftUI

extension Chat {
    /// What the DarkIRC daemon reports: a message, or a contact's delivery acknowledgement.
    enum RelayEvent {
        case message(State.Message)
        case delivered(messageId: String)
    }

    /// Adapts UniFFI `DarkircEventCallback` into an `AsyncStream`.
    final class ChatEventRelay: DarkircEventCallback, @unchecked Sendable {
        let continuation: AsyncStream<RelayEvent>.Continuation
        let myNickname: String

        init(continuation: AsyncStream<RelayEvent>.Continuation, myNickname: String = "anon") {
            self.continuation = continuation
            self.myNickname = myNickname
        }

        deinit {
            continuation.finish()
        }

        func finish() {
            continuation.finish()
        }

        static func makeStream(myNickname: String) -> (AsyncStream<RelayEvent>, ChatEventRelay) {
            let (stream, continuation) = AsyncStream<RelayEvent>.makeStream()
            return (stream, ChatEventRelay(continuation: continuation, myNickname: myNickname))
        }

        // Signature fixed by generated UniFFI `DarkircEventCallback` protocol.
        // swiftlint:disable:next function_parameter_count
        func onMessage(
            eventId: String,
            channel: String,
            nick: String,
            message: String,
            timestamp: UInt64,
            isOutgoing: Bool
        ) {
            let msg = State.Message(
                id: eventId,
                sender: nick,
                content: message,
                channel: channel,
                timestamp: Date(timeIntervalSince1970: TimeInterval(timestamp) / 1000),
                isOutgoing: isOutgoing
            )
            continuation.yield(.message(msg))
        }

        func onDelivered(channel: String, messageId: String) {
            continuation.yield(.delivered(messageId: messageId))
        }
    }

    func handleConnect(state: inout State) -> Effect<Action> {
        state.connectionState = .startingDaemon
        state.diagnosticDetail = nil
        state.dagSyncCount = 0
        restoreChatHistoryIfEmpty(&state)
        state.privacyNetwork = SessionPrivacyOverride.resolved(
            stored: userStoredPreferences.walletPrivacyNetwork()
        )
        let config = DaemonConnectionConfig(
            nickname: state.nickname,
            network: state.privacyNetwork,
            torPort: UInt16(userStoredPreferences.torSocksPort() ?? "") ?? 9050,
            useEmbeddedTor: userStoredPreferences.useEmbeddedTor(),
            dagsCount: UInt32(max(1, userStoredPreferences.darkircDagsCount())),
            fastMode: userStoredPreferences.darkircFastMode(),
            directAllowed: !userStoredPreferences.disableDirectConnection()
        )

        return .run { send in
            await runDaemonConnection(send: send, config: config)
        }
        .cancellable(id: CancelID.connection, cancelInFlight: true)
    }

    private struct DaemonConnectionConfig: Sendable {
        let nickname: String
        let network: NighthawkSetting.PrivacyNetwork
        let torPort: UInt16
        let useEmbeddedTor: Bool
        let dagsCount: UInt32
        let fastMode: Bool
        let directAllowed: Bool
    }

    private func runDaemonConnection(
        send: Send<Action>,
        config: DaemonConnectionConfig
    ) async {
        await send(.embeddedNodeStatusChanged(.starting))
        await send(.dagSyncStatusUpdate("Starting chat…"))

        var network = config.network
        #if targetEnvironment(simulator)
        // The in-process Nym proxy listens on Duo, then closes the seed
        // dials. The lilith seeds answer on clearnet, so the simulator DAG
        // uses direct for this session. The stored privacy setting stays Nym.
        if network == .nym, config.directAllowed {
            network = .direct
            await send(.privacyNetworkChanged(.direct))
            await send(.dagSyncStatusUpdate("Connecting directly on the simulator…"))
        }
        #endif
        let first = ChatEventRelay.makeStream(myNickname: config.nickname)
        var stream = first.0
        var relay = first.1

        let canFallBack = network == .nym && config.directAllowed
        let tunnelReady = await ensurePrivacyTunnel(
            send: send,
            relay: relay,
            config: config,
            network: network,
            reportFailure: !canFallBack
        )
        var synced = false
        if tunnelReady {
            synced = await startDagSync(
                send: send,
                relay: relay,
                config: config,
                network: network,
                reportFailure: !canFallBack,
                peerWaitSeconds: canFallBack ? 25 : 90
            )
        }
        if !synced {
            relay.finish()
            guard network == .nym, config.directAllowed else { return }
            // Nym's SOCKS proxy can be up while mixnet DNS never reaches the
            // lilith seeds, so `is_connected()` stays false. Direct TCP to
            // those seeds still works. This session only — the stored privacy
            // preference is unchanged.
            network = .direct
            await send(.privacyNetworkChanged(.direct))
            await send(.dagSyncStatusUpdate("Nym could not reach chat peers. Connecting directly for this session…"))
            let retry = ChatEventRelay.makeStream(myNickname: config.nickname)
            stream = retry.0
            relay = retry.1
            if !(await startDagSync(
                send: send,
                relay: relay,
                config: config,
                network: network,
                reportFailure: true,
                peerWaitSeconds: 90
            )) {
                relay.finish()
                return
            }
        }

        await send(.embeddedNodeStatusChanged(.ready))
        let connected: State.ConnectionState = switch network {
        case .nym: .connectedViaNym
        case .tor: .connectedViaTor
        case .direct: .connectedDirect
        }
        await send(.connectionStateChanged(connected))
        await send(.dagSyncStatusUpdate(nil))

        for await event in stream {
            switch event {
            case let .message(msg):
                await send(.messageReceived(msg))
            case let .delivered(messageId):
                await send(.messageDelivered(messageId))
            }
        }

        await send(.connectionStateChanged(.disconnected))
        await send(.embeddedNodeStatusChanged(.notUsed))
    }

    private func startDagSync(
        send: Send<Action>,
        relay: ChatEventRelay,
        config: DaemonConnectionConfig,
        network: NighthawkSetting.PrivacyNetwork,
        reportFailure: Bool,
        peerWaitSeconds: Int
    ) async -> Bool {
        let daemon = DarkircDaemonManager.shared
        let transport: DarkircTransport = switch network {
        case .nym: .nym
        case .tor: .tor
        case .direct: .direct
        }
        let socksPort: UInt16 = network == .tor
            ? config.torPort
            : NighthawkSetting.PrivacyNetwork.nymSocksPort
        do {
            configureDarkirc(dagsCount: config.dagsCount, fastMode: config.fastMode)
            try await daemon.restartForChat(callback: relay, transport: transport, socksPort: socksPort)
        } catch {
            if reportFailure {
                await send(.ircBridgeError(error.localizedDescription))
                await send(.connectionStateChanged(.error))
                await send(.embeddedNodeStatusChanged(.failed))
            }
            return false
        }
        await send(.connectionStateChanged(.waitingForDagSync))
        await send(.dagSyncStatusUpdate("Looking for peers…"))
        return await awaitDagConnected(
            send: send,
            relay: relay,
            reportFailure: reportFailure,
            peerWaitSeconds: peerWaitSeconds
        )
    }

    private func ensurePrivacyTunnel(
        send: Send<Action>,
        relay: ChatEventRelay,
        config: DaemonConnectionConfig,
        network: NighthawkSetting.PrivacyNetwork,
        reportFailure: Bool
    ) async -> Bool {
        if network == .nym {
            await send(.dagSyncStatusUpdate("Waiting for Nym…"))
            let ready = await waitForNymTunnel()
            if !ready {
                if reportFailure {
                    relay.finish()
                    await send(.ircBridgeError("Nym is not connected. Check Nym in Settings, then tap Retry."))
                    await send(.connectionStateChanged(.error))
                    await send(.embeddedNodeStatusChanged(.failed))
                }
                return false
            }
        } else if network == .tor, config.useEmbeddedTor {
            await send(.dagSyncStatusUpdate("Waiting for Tor…"))
            let ready = await waitForArtiTunnel(port: config.torPort)
            if !ready {
                relay.finish()
                await send(.ircBridgeError("Tor is not reachable. Check Tor in Settings, then tap Retry."))
                await send(.connectionStateChanged(.error))
                await send(.embeddedNodeStatusChanged(.failed))
                return false
            }
        }
        return true
    }

    private func awaitDagConnected(
        send: Send<Action>,
        relay: ChatEventRelay,
        reportFailure: Bool,
        peerWaitSeconds: Int
    ) async -> Bool {
        var pollCount = 0
        var peerWait = 0
        let maxPolls = 180
        while pollCount < maxPolls {
            guard !Task.isCancelled else {
                relay.finish()
                return false
            }
            do {
                try await Task.sleep(for: .seconds(1))
            } catch {
                relay.finish()
                return false
            }
            guard !Task.isCancelled else {
                relay.finish()
                return false
            }
            pollCount += 1
            let ffiStatus = darkircStatus()
            let ffiPhase = darkircConnectionPhase()

            switch ffiStatus {
            case "failed":
                if reportFailure {
                    relay.finish()
                    await send(.ircBridgeError("Chat could not connect. Check your network, then tap Retry."))
                    await send(.connectionStateChanged(.error))
                    await send(.embeddedNodeStatusChanged(.failed))
                }
                return false
            case "running":
                if ffiPhase == "connected" {
                    await send(.embeddedNodeStatusChanged(.ready))
                    return true
                } else if ffiPhase == "waiting_for_peers" {
                    peerWait += 1
                    if peerWait % 25 == 0 {
                        darkircNudgePeers()
                    }
                    await send(.embeddedNodeStatusChanged(.waitingForPeers))
                    await send(.dagSyncStatusUpdate(DarkircPhaseLabels.pollStatus(phase: ffiPhase, elapsedSeconds: pollCount)))
                    if peerWait >= peerWaitSeconds {
                        if reportFailure {
                            relay.finish()
                            let diag = "darkirc did not finish DAG sync (status: \(ffiStatus), phase: \(ffiPhase))"
                            await send(.ircBridgeError(diag))
                            await send(.connectionStateChanged(.error))
                            await send(.embeddedNodeStatusChanged(.failed))
                        }
                        return false
                    }
                } else {
                    peerWait = 0
                    await send(.embeddedNodeStatusChanged(.syncingDag))
                    await send(.dagSyncStatusUpdate(DarkircPhaseLabels.pollStatus(phase: ffiPhase, elapsedSeconds: pollCount)))
                }
            case "starting":
                await send(.embeddedNodeStatusChanged(.starting))
                await send(.dagSyncStatusUpdate(DarkircPhaseLabels.pollStatus(phase: ffiPhase, elapsedSeconds: pollCount)))
            default:
                break
            }
        }

        if reportFailure {
            relay.finish()
            let diag = "darkirc did not finish DAG sync (status: \(darkircStatus()), phase: \(darkircConnectionPhase()))"
            await send(.ircBridgeError(diag))
            await send(.connectionStateChanged(.error))
            await send(.embeddedNodeStatusChanged(.failed))
        }
        return false
    }

    func handleConnectionStateChanged(_ newState: State.ConnectionState, state: inout State) -> Effect<Action> {
        let wasConnected = state.connectionState.isConnected
        state.connectionState = newState
        if newState.isConnected && !wasConnected {
            NighthawkSounds.play(.connected)
        }
        if newState.isConnected, state.selectedChannel == nil,
           let first = state.channels.first {
            let previous = state.composerKey
            state.selectedChannel = first
            state.messages = IdentifiedArrayOf(
                uniqueElements: state.channelMessages[first.name] ?? []
            )
            state.moveComposer(from: previous)
        }
        if case .error = newState {
            let existing = state.diagnosticDetail?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if existing.isEmpty {
                state.diagnosticDetail = "Chat could not connect. Check your network, then tap Retry."
            }
        } else {
            state.diagnosticDetail = nil
        }
        // The resend loop only runs while connected; it starts again on the next connect.
        guard newState.isConnected else { return .cancel(id: CancelID.outboxResend) }
        let nick = state.nickname
        var flushWires: [(peer: String, contact: DmContact?, wire: String)] = []
        if !wasConnected {
            let nowUnixS = UInt64(Date().timeIntervalSince1970)
            let queued = state.pendingCallSignals
            state.pendingCallSignals.removeAll()
            for item in queued {
                let isFresh =
                    NhCallSignal.decode(item.wire, nowUnixS: nowUnixS) != nil ||
                    NhCallSignal.decodeCandidate(item.wire, nowUnixS: nowUnixS) != nil
                guard isFresh else { continue }
                let matchesActive =
                    item.isTerminal ||
                    item.callId.isEmpty ||
                    state.callId.isEmpty ||
                    item.callId == state.callId
                guard matchesActive else { continue }
                let contact = state.dmContacts.first {
                    $0.contactLabel.caseInsensitiveCompare(item.peer) == .orderedSame
                }
                flushWires.append((peer: item.peer, contact: contact, wire: item.wire))
            }
            if let peer = state.callPeer,
               state.callPhase == .active || state.callPhase == .outgoing || state.callPhase == .incoming {
                let contact = state.dmContacts.first {
                    $0.contactLabel.caseInsensitiveCompare(peer) == .orderedSame
                }
                for wire in NhRtcMediaController.shared.regatherIce() {
                    if !flushWires.contains(where: { $0.peer == peer && $0.wire == wire }) {
                        flushWires.append((peer: peer, contact: contact, wire: wire))
                    }
                }
            }
        }
        let outboxFx: Effect<Action> = .merge(
            .run { send in
                await DarkircCryptoStore.shared.registerAllWithRust()
                await Self.flushOutbox(nick: nick, send: send)
            },
            .run { send in
                // While connected, resend unacknowledged DMs as they fall due.
                while !Task.isCancelled {
                    try await Task.sleep(nanoseconds: Self.resendTickNanos)
                    await Self.flushOutbox(nick: nick, send: send)
                }
            }
            .cancellable(id: CancelID.outboxResend, cancelInFlight: true)
        )
        guard !flushWires.isEmpty else { return outboxFx }
        var byPeer: [String: (contact: DmContact?, wires: [String])] = [:]
        var peerOrder: [String] = []
        for entry in flushWires {
            if byPeer[entry.peer] == nil {
                peerOrder.append(entry.peer)
                byPeer[entry.peer] = (contact: entry.contact, wires: [entry.wire])
            } else {
                byPeer[entry.peer]?.wires.append(entry.wire)
            }
        }
        let callFx = peerOrder.compactMap { peer -> Effect<Action>? in
            guard let group = byPeer[peer] else { return nil }
            return sendCallSignalBatchEffect(
                peer: peer,
                contact: group.contact,
                nick: nick,
                wires: group.wires,
                isConnected: true
            )
        }
        return .merge([outboxFx] + callFx)
    }

    func handleFudOffer(raw: String, meshOn: Bool, state: inout State) -> Effect<Action> {
        let uri = FudUri.parse(raw) ?? FudUri.find(in: raw)
        let privateTransport =
            state.connectionState == .connectedViaTor ||
            state.connectionState == .connectedViaNym
        switch FudTransferPolicy.decide(
            enabled: FudPreferences.isEnabled(),
            privateTransport: privateTransport,
            meshOn: meshOn,
            uri: uri
        ) {
        case .allowed:
            if let uri {
                do {
                    _ = try FudOfferInbox.queue(uri: uri)
                    state.fudNotice = "Queued \(uri.displayName). The offer is saved on this phone; the file is not downloaded yet."
                } catch {
                    state.fudNotice = "Could not queue the file offer."
                }
            }
        case .disabled:
            state.fudNotice = "File offers are off. Turn them on in Chat settings."
        case .needsPrivateTransport:
            state.fudNotice = "File offers need Nym, Tor, or nearby mesh. Clearnet is rejected."
        case .invalid:
            state.fudNotice = "That file offer is not a valid fud:// link."
        }
        return .none
    }
}

/// Poll until the in-process Nym tunnel reports ready, or the native bootstrap fails.
func waitForNymTunnel() async -> Bool {
    if DarkfiFfiSafe.isNymRunning() { return true }
    _ = DarkfiFfiSafe.startNymProxySafely(socksPort: NighthawkSetting.PrivacyNetwork.nymSocksPort)
    for _ in 0..<240 {
        guard !Task.isCancelled else { return false }
        if DarkfiFfiSafe.isNymRunning() { return true }
        if DarkfiFfiSafe.nymStatus() == "failed" { return false }
        do {
            try await Task.sleep(for: .milliseconds(500))
        } catch {
            return false
        }
    }
    return DarkfiFfiSafe.isNymRunning()
}

/// Poll until the in-process Tor (Arti) proxy reports ready.
func waitForArtiTunnel(port: UInt16) async -> Bool {
    if DarkfiFfiSafe.isArtiRunning() { return true }
    _ = DarkfiFfiSafe.startArtiProxySafely(socksPort: port)
    for _ in 0..<120 {
        guard !Task.isCancelled else { return false }
        if DarkfiFfiSafe.isArtiRunning() { return true }
        do {
            try await Task.sleep(for: .milliseconds(500))
        } catch {
            return false
        }
    }
    return DarkfiFfiSafe.isArtiRunning()
}

public struct DarkircRuntimeClient: Sendable {
    public var status: @Sendable () -> String
    public var connectionPhase: @Sendable () -> String
    public var nudgePeers: @Sendable () -> Void

    public init(
        status: @escaping @Sendable () -> String,
        connectionPhase: @escaping @Sendable () -> String,
        nudgePeers: @escaping @Sendable () -> Void
    ) {
        self.status = status
        self.connectionPhase = connectionPhase
        self.nudgePeers = nudgePeers
    }
}

extension DarkircRuntimeClient: DependencyKey {
    public static let liveValue = DarkircRuntimeClient(
        status: { darkircStatus() },
        connectionPhase: { darkircConnectionPhase() },
        nudgePeers: { darkircNudgePeers() }
    )

    public static let testValue = liveValue
}

public extension DependencyValues {
    var darkircRuntime: DarkircRuntimeClient {
        get { self[DarkircRuntimeClient.self] }
        set { self[DarkircRuntimeClient.self] = newValue }
    }
}

extension Chat {
    static let resendTickNanos: UInt64 = 30 * 1_000_000_000

    /// Send queued messages, and resend DMs awaiting acknowledgement once due. A DM to a
    /// Nighthawk contact stays queued under blackhawk's delivery id until `onDelivered`;
    /// after a week without one it is marked failed.
    static func flushOutbox(nick: String, send: Send<Action>) async {
        let now = Date()
        for record in await ChatOutboxStore.shared.loadAll() where record.delivery != "failed" {
            if let deliveryId = record.deliveryId {
                guard (record.nextAttemptAt ?? .distantPast) <= now else { continue }
                let attempt = (record.attempts ?? 0) + 1
                do {
                    try resendChatMessage(channel: record.channel, nick: nick, message: record.text, messageId: deliveryId)
                } catch {
                    return // Daemon refused; try again on the next tick.
                }
                if let delay = dmRetryDelaySecs(attempt: UInt32(attempt)) {
                    await ChatOutboxStore.shared.update(id: record.id) {
                        $0.attempts = attempt
                        $0.nextAttemptAt = now.addingTimeInterval(TimeInterval(delay))
                    }
                } else {
                    await ChatOutboxStore.shared.updateDelivery(id: record.id, delivery: "failed")
                    await send(.markOutgoingFailed(id: ChatDeliveryLabel.ackedPrefix + deliveryId, channel: record.channel))
                }
                continue
            }
            await ChatOutboxStore.shared.updateDelivery(id: record.id, delivery: "sending")
            do {
                let deliveryId = try sendChatMessage(channel: record.channel, nick: nick, message: record.text)
                if deliveryId.isEmpty {
                    await ChatOutboxStore.shared.remove(id: record.id)
                } else {
                    await trackAwaitingAck(id: record.id, channel: record.channel, text: record.text, deliveryId: deliveryId)
                }
                await send(.markOutgoingSent(id: record.id, channel: record.channel))
            } catch {
                await ChatOutboxStore.shared.updateDelivery(id: record.id, delivery: "failed")
                await send(.markOutgoingFailed(id: record.id, channel: record.channel))
            }
        }
    }

    /// Keep a sent DM until the contact acknowledges it; first resend per blackhawk's schedule.
    static func trackAwaitingAck(id: String, channel: String, text: String, deliveryId: String) async {
        let delay = TimeInterval(dmRetryDelaySecs(attempt: 0) ?? 30)
        await ChatOutboxStore.shared.trackAwaitingAck(
            id: id,
            channel: channel,
            text: text,
            deliveryId: deliveryId,
            nextAttemptAt: Date().addingTimeInterval(delay)
        )
    }
}
