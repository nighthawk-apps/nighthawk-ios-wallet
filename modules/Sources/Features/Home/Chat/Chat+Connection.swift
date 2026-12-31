//
//  Chat+Connection.swift
//  Home
//
//  Connection lifecycle, tunnel polling, and FUD offer policy handling for Chat.
//

import ComposableArchitecture
import DarkfiCore
import Foundation
import Generated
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
            if ChatWalletFrames.isClueKeyFrame(message) {
                return
            }
            let resolvedNick = (isOutgoing && nick.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                ? myNickname
                : nick
            let msg = State.Message(
                id: eventId,
                sender: resolvedNick,
                content: message,
                channel: channel,
                timestamp: Date(timeIntervalSince1970: TimeInterval(timestamp) / 1000),
                isOutgoing: isOutgoing
            )
            continuation.yield(.message(msg))
        }

        func onDelivered(channel: String, messageId: String) {
            ChatDeliveryStore.markDelivered(messageId)
            continuation.yield(.delivered(messageId: messageId))
        }
    }

    func handleConnect(state: inout State, stopGeneration: UInt64? = nil) -> Effect<Action> {
        let generation = stopGeneration ?? DarkircDaemonManager.shared.stopGeneration
        state.isNodeOff = !userStoredPreferences.runEmbeddedDarkirc()
        guard !state.isNodeOff else {
            DarkircDaemonManager.shared.stopByUser()
            state.connectionState = .disconnected
            state.embeddedNodeStatus = .notUsed
            state.diagnosticDetail = nil
            restoreChatHistoryIfEmpty(&state)
            return .merge(.cancel(id: CancelID.connection), .cancel(id: CancelID.outboxResend))
        }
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
            stopGeneration: generation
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
        let stopGeneration: UInt64
    }

    private func runDaemonConnection(
        send: Send<Action>,
        config: DaemonConnectionConfig
    ) async {
        await send(.embeddedNodeStatusChanged(.starting))
        await send(.dagSyncStatusUpdate(L10n.Nighthawk.Chat.Status.starting))

        let network = config.network
        await followDaemon(send: send, nickname: config.nickname, network: network) { relay in
            // Nym stays Nym. Direct is only the user's "Continue without Nym" choice
            // or a Tor/Nym switch in Settings — never a silent timeout downgrade.
            let tunnelReady = await ensurePrivacyTunnel(
                send: send,
                relay: relay,
                config: config,
                network: network
            )
            guard tunnelReady else { return false }
            return await startDagSync(
                send: send,
                relay: relay,
                config: config,
                network: network,
                peerWaitSeconds: 90
            )
        }
    }

    /// Shows events from the first one on, while `connect` still runs. The daemon replays stored history
    /// when it starts and passes on each hour of the DAG once that hour has synced, which over Nym is
    /// minutes before the whole sync ends.
    func followDaemon(
        send: Send<Action>,
        nickname: String,
        network: NighthawkSetting.PrivacyNetwork,
        connect: (ChatEventRelay) async -> Bool
    ) async {
        let (stream, continuation) = AsyncStream<RelayEvent>.makeStream()
        async let delivery: Void = deliver(stream, send: send)
        // Nothing here keeps the relay after `connect`: the stream ends when the daemon lets go of it.
        guard await connect(ChatEventRelay(continuation: continuation, myNickname: nickname)) else {
            continuation.finish()
            await delivery
            return
        }

        await send(.embeddedNodeStatusChanged(.ready))
        let connected: State.ConnectionState = switch network {
        case .nym: .connectedViaNym
        case .tor: .connectedViaTor
        case .direct: .connectedDirect
        }
        await send(.connectionStateChanged(connected))
        await send(.dagSyncStatusUpdate(nil))

        await delivery

        await send(.connectionStateChanged(.disconnected))
        await send(.embeddedNodeStatusChanged(.notUsed))
    }

    private func deliver(_ stream: AsyncStream<RelayEvent>, send: Send<Action>) async {
        for await event in stream {
            switch event {
            case let .message(msg):
                await send(.messageReceived(msg))
            case let .delivered(messageId):
                await send(.messageDelivered(messageId))
            }
        }
    }

    private func startDagSync(
        send: Send<Action>,
        relay: ChatEventRelay,
        config: DaemonConnectionConfig,
        network: NighthawkSetting.PrivacyNetwork,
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
            try daemon.checkRestart(config.stopGeneration)
            configureDarkirc(dagsCount: config.dagsCount, fastMode: config.fastMode)
            try await daemon.restartForChat(
                callback: relay,
                transport: transport,
                socksPort: socksPort,
                stopGeneration: config.stopGeneration
            )
        } catch {
            await reportDagFailure(send: send, relay: relay, message: error.localizedDescription)
            return false
        }
        await send(.connectionStateChanged(.waitingForDagSync))
        await send(.dagSyncStatusUpdate(L10n.Nighthawk.Chat.Status.lookingForPeers))
        return await awaitDagConnected(
            send: send,
            relay: relay,
            peerWaitSeconds: peerWaitSeconds
        )
    }

    private func ensurePrivacyTunnel(
        send: Send<Action>,
        relay: ChatEventRelay,
        config: DaemonConnectionConfig,
        network: NighthawkSetting.PrivacyNetwork
    ) async -> Bool {
        if network == .nym {
            await send(.dagSyncStatusUpdate(L10n.Nighthawk.Chat.Status.waitingForNym))
            let ready = await waitForNymTunnel()
            if !ready {
                await reportDagFailure(send: send, relay: relay, message: L10n.Nighthawk.Chat.Status.nymNotConnected)
                return false
            }
        } else if network == .tor, config.useEmbeddedTor {
            await send(.dagSyncStatusUpdate(L10n.Nighthawk.Chat.Status.waitingForTor))
            let ready = await waitForArtiTunnel(port: config.torPort)
            if !ready {
                relay.finish()
                await send(.ircBridgeError(L10n.Nighthawk.Chat.Status.torUnreachable))
                await send(.connectionStateChanged(.error))
                await send(.embeddedNodeStatusChanged(.failed))
                return false
            }
        }
        return true
    }

    func reportDagFailure(
        send: Send<Action>,
        relay: ChatEventRelay,
        message: String = L10n.Nighthawk.Chat.Status.failed
    ) async {
        relay.finish()
        // After `disconnect` or a new connect the node is not ours to stop.
        guard !Task.isCancelled else { return }
        // Nothing would show what it still receives. The next connect starts it again.
        darkircRuntime.stop()
        await send(.ircBridgeError(message))
        await send(.connectionStateChanged(.error))
        await send(.embeddedNodeStatusChanged(.failed))
    }

    func handleConnectionStateChanged(_ newState: State.ConnectionState, state: inout State) -> Effect<Action> {
        let wasConnected = state.connectionState.isConnected
        recordConnectionChange(newState, wasConnected: wasConnected, state: &state)
        guard newState.isConnected else { return .cancel(id: CancelID.outboxResend) }
        return connectedResendEffect(wasConnected: wasConnected, nick: state.nickname, state: &state)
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
                    state.fudNotice = L10n.Nighthawk.Chat.Errors.fudQueued(uri.displayName)
                } catch {
                    state.fudNotice = L10n.Nighthawk.Chat.Errors.fudQueueFailed
                }
            }
        case .disabled:
            state.fudNotice = L10n.Nighthawk.Chat.Errors.fudOff
        case .needsPrivateTransport:
            state.fudNotice = L10n.Nighthawk.Chat.Errors.fudNeedsTransport
        case .invalid:
            state.fudNotice = L10n.Nighthawk.Chat.Errors.fudInvalid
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
    public var stop: @Sendable () -> Void

    public init(
        status: @escaping @Sendable () -> String,
        connectionPhase: @escaping @Sendable () -> String,
        nudgePeers: @escaping @Sendable () -> Void,
        stop: @escaping @Sendable () -> Void = {}
    ) {
        self.status = status
        self.connectionPhase = connectionPhase
        self.nudgePeers = nudgePeers
        self.stop = stop
    }
}

extension DarkircRuntimeClient: DependencyKey {
    public static let liveValue = DarkircRuntimeClient(
        status: { darkircStatus() },
        connectionPhase: { darkircConnectionPhase() },
        nudgePeers: { darkircNudgePeers() },
        stop: { DarkircDaemonManager.shared.stop() }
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

    /// The chat row of an outbox record: a sent DM is keyed by its delivery id.
    static func outboxRowId(_ record: ChatOutboxStore.Record) -> String {
        record.deliveryId.map { ChatDeliveryLabel.ackedPrefix + $0 } ?? record.id
    }

    /// Send queued messages, and resend DMs awaiting acknowledgement once due. A DM to a
    /// Nighthawk contact stays queued under blackhawk's delivery id until `onDelivered`;
    /// after a week without one it is marked failed.
    static func flushOutbox(
        nick: String,
        send: Send<Action>,
        outbox: ChatOutboxStore = .shared,
        sendMessage: (_ channel: String, _ nick: String, _ text: String) throws -> String = {
            try sendChatMessage(channel: $0, nick: $1, message: $2)
        },
        resend: (_ channel: String, _ nick: String, _ text: String, _ deliveryId: String) throws -> Void = {
            try resendChatMessage(channel: $0, nick: $1, message: $2, messageId: $3)
        }
    ) async {
        let now = Date()
        for record in await outbox.loadEvicted() {
            guard !Task.isCancelled else { return }
            await send(.markOutgoingFailed(id: record.id, channel: record.channel))
            guard !Task.isCancelled else { return }
            await outbox.remove(id: record.id)
        }
        for record in await outbox.loadAll() where record.delivery != "failed" && record.delivery != "sending" {
            guard !Task.isCancelled else { return }
            if let deliveryId = record.deliveryId, !deliveryId.isEmpty {
                await flushAwaitingAckRecord(
                    record,
                    deliveryId: deliveryId,
                    nick: nick,
                    now: now,
                    send: send,
                    outbox: outbox,
                    resend: resend
                )
            } else {
                await flushQueuedRecord(
                    record,
                    nick: nick,
                    send: send,
                    outbox: outbox,
                    sendMessage: sendMessage
                )
            }
        }
    }

    private static func isAlreadyDelivered(_ deliveryId: String, outbox: ChatOutboxStore) async -> Bool {
        if ChatDeliveryStore.isDelivered(deliveryId) { return true }
        return await outbox.isDeliveryAcknowledged(deliveryId)
    }

    // Extracted from `flushOutbox` with explicit record, clock, store, and resend hooks for deterministic testing.
    // swiftlint:disable:next function_parameter_count
    private static func flushAwaitingAckRecord(
        _ record: ChatOutboxStore.Record,
        deliveryId: String,
        nick: String,
        now: Date,
        send: Send<Action>,
        outbox: ChatOutboxStore,
        resend: (_ channel: String, _ nick: String, _ text: String, _ deliveryId: String) throws -> Void
    ) async {
        guard !Task.isCancelled else { return }
        if await isAlreadyDelivered(deliveryId, outbox: outbox) {
            await outbox.removeByDeliveryId(deliveryId)
            return
        }
        guard let claimed = await outbox.claimForResend(id: record.id, now: now) else { return }
        if Task.isCancelled {
            await outbox.updateDelivery(id: claimed.id, delivery: "awaiting_ack")
            return
        }
        let attempt = (claimed.attempts ?? 0) + 1
        do {
            try resend(claimed.channel, nick, claimed.text, deliveryId)
        } catch {
            await outbox.updateDelivery(id: claimed.id, delivery: "awaiting_ack")
            return // Try this one again on the next tick; the others still go out.
        }
        if await isAlreadyDelivered(deliveryId, outbox: outbox) {
            await outbox.removeByDeliveryId(deliveryId)
            return
        }
        if let delay = dmRetryDelaySecs(attempt: UInt32(attempt)) {
            await outbox.update(id: claimed.id) {
                $0.delivery = "awaiting_ack"
                $0.attempts = attempt
                $0.nextAttemptAt = now.addingTimeInterval(TimeInterval(delay))
            }
        } else {
            await outbox.updateDelivery(id: claimed.id, delivery: "failed")
            await send(.markOutgoingFailed(id: outboxRowId(claimed), channel: claimed.channel))
        }
    }

    private static func flushQueuedRecord(
        _ record: ChatOutboxStore.Record,
        nick: String,
        send: Send<Action>,
        outbox: ChatOutboxStore,
        sendMessage: (_ channel: String, _ nick: String, _ text: String) throws -> String
    ) async {
        guard !Task.isCancelled else { return }
        guard await outbox.claimForSend(id: record.id) else { return }
        if Task.isCancelled {
            await outbox.updateDelivery(id: record.id, delivery: "queued")
            return
        }
        do {
            let deliveryId = try sendMessage(record.channel, nick, record.text)
            if deliveryId.isEmpty {
                await outbox.remove(id: record.id)
            } else {
                await trackAwaitingAck(
                    id: record.id,
                    channel: record.channel,
                    text: record.text,
                    deliveryId: deliveryId,
                    outbox: outbox
                )
            }
            await send(.markOutgoingSent(id: record.id, channel: record.channel))
            if !record.channel.hasPrefix("#") && record.text.hasPrefix("drk:") {
                await send(.queuedPaymentRequestDelivered(channel: record.channel, text: record.text))
            }
        } catch {
            if Task.isCancelled {
                let restored = (record.deliveryId?.isEmpty == false) ? "awaiting_ack" : "queued"
                await outbox.updateDelivery(id: record.id, delivery: restored)
                return
            }
            await outbox.updateDelivery(id: record.id, delivery: "failed")
            await send(.markOutgoingFailed(id: record.id, channel: record.channel))
        }
    }

    /// Keep a sent DM until the contact acknowledges it; first resend per blackhawk's schedule.
    static func trackAwaitingAck(
        id: String,
        channel: String,
        text: String,
        deliveryId: String,
        outbox: ChatOutboxStore = .shared
    ) async {
        if await isAlreadyDelivered(deliveryId, outbox: outbox) {
            await outbox.remove(id: id)
            await outbox.removeByDeliveryId(deliveryId)
            return
        }
        let delay = TimeInterval(dmRetryDelaySecs(attempt: 0) ?? 30)
        await outbox.trackAwaitingAck(
            id: id,
            channel: channel,
            text: text,
            deliveryId: deliveryId,
            nextAttemptAt: Date().addingTimeInterval(delay)
        )
    }
}
