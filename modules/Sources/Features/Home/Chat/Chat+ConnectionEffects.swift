//
//  Chat+ConnectionEffects.swift
//  Home
//
//  DAG poll and reconnect flush. Transport never falls back to clearnet on its own.
//

import ComposableArchitecture
import DarkfiCore
import Foundation
import Generated
import Models
import SubsonicClient

extension Chat {
    private enum DagWait {
        case pending
        case connected
        case failed
    }

    private struct DagSnapshot {
        var status: String
        var phase: String
        var peerWait: Int
        var peerWaitSeconds: Int
        var pollCount: Int
    }

    func awaitDagConnected(
        send: Send<Action>,
        relay: ChatEventRelay,
        peerWaitSeconds: Int
    ) async -> Bool {
        var pollCount = 0
        var peerWait = 0
        while pollCount < 180 {
            if await dagWaitInterrupted(relay) {
                return false
            }
            pollCount += 1
            var snapshot = DagSnapshot(
                status: darkircStatus(),
                phase: darkircConnectionPhase(),
                peerWait: peerWait,
                peerWaitSeconds: peerWaitSeconds,
                pollCount: pollCount
            )
            let step = await observeDagPoll(send: send, relay: relay, snapshot: &snapshot)
            peerWait = snapshot.peerWait
            switch step {
            case .connected:
                return true
            case .failed:
                return false
            case .pending:
                break
            }
        }
        let status = darkircStatus()
        let phase = darkircConnectionPhase()
        let diag = "darkirc did not finish DAG sync (status: \(status), phase: \(phase))"
        await reportDagFailure(send: send, relay: relay, message: diag)
        return false
    }

    private func dagWaitInterrupted(_ relay: ChatEventRelay) async -> Bool {
        if Task.isCancelled {
            relay.finish()
            return true
        }
        do {
            try await Task.sleep(for: .seconds(1))
        } catch {
            relay.finish()
            return true
        }
        if Task.isCancelled {
            relay.finish()
            return true
        }
        return false
    }

    private func observeDagPoll(
        send: Send<Action>,
        relay: ChatEventRelay,
        snapshot: inout DagSnapshot
    ) async -> DagWait {
        switch snapshot.status {
        case "failed":
            await reportDagFailure(send: send, relay: relay, message: L10n.Nighthawk.Chat.Status.failed)
            return .failed
        case "running":
            return await observeRunning(send: send, relay: relay, snapshot: &snapshot)
        case "starting":
            await send(.embeddedNodeStatusChanged(.starting))
            await send(.dagSyncStatusUpdate(phaseLabel(snapshot)))
            return .pending
        default:
            return .pending
        }
    }

    private func observeRunning(
        send: Send<Action>,
        relay: ChatEventRelay,
        snapshot: inout DagSnapshot
    ) async -> DagWait {
        if snapshot.phase == "connected" {
            await send(.embeddedNodeStatusChanged(.ready))
            return .connected
        }
        if snapshot.phase == "waiting_for_peers" {
            return await observePeerWait(send: send, relay: relay, snapshot: &snapshot)
        }
        snapshot.peerWait = 0
        await send(.embeddedNodeStatusChanged(.syncingDag))
        await send(.dagSyncStatusUpdate(phaseLabel(snapshot)))
        return .pending
    }

    private func observePeerWait(
        send: Send<Action>,
        relay: ChatEventRelay,
        snapshot: inout DagSnapshot
    ) async -> DagWait {
        snapshot.peerWait += 1
        if snapshot.peerWait % 25 == 0 {
            darkircNudgePeers()
        }
        await send(.embeddedNodeStatusChanged(.waitingForPeers))
        await send(.dagSyncStatusUpdate(phaseLabel(snapshot)))
        if snapshot.peerWait >= snapshot.peerWaitSeconds {
            let diag = "darkirc did not finish DAG sync (status: \(snapshot.status), phase: \(snapshot.phase))"
            await reportDagFailure(send: send, relay: relay, message: diag)
            return .failed
        }
        return .pending
    }

    private func phaseLabel(_ snapshot: DagSnapshot) -> String {
        DarkircPhaseLabels.pollStatus(phase: snapshot.phase, elapsedSeconds: snapshot.pollCount)
    }

    func recordConnectionChange(
        _ newState: State.ConnectionState,
        wasConnected: Bool,
        state: inout State
    ) {
        state.connectionState = newState
        if newState.isConnected && !wasConnected {
            NighthawkSounds.play(.connected)
        }
        selectFirstChannelIfNeeded(newState, state: &state)
        if case .error = newState {
            let existing = state.diagnosticDetail?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if existing.isEmpty {
                state.diagnosticDetail = L10n.Nighthawk.Chat.Status.failed
            }
        } else {
            state.diagnosticDetail = nil
        }
    }

    private func selectFirstChannelIfNeeded(_ newState: State.ConnectionState, state: inout State) {
        guard newState.isConnected, state.selectedChannel == nil, let first = state.channels.first else { return }
        let previous = state.composerKey
        state.selectedChannel = first
        state.messages = IdentifiedArrayOf(uniqueElements: state.channelMessages[first.name] ?? [])
        state.moveComposer(from: previous)
    }

    func connectedResendEffect(wasConnected: Bool, nick: String, state: inout State) -> Effect<Action> {
        let flushWires = reconnectCallWires(wasConnected: wasConnected, state: &state)
        let outboxFx = connectedOutboxEffect(nick: nick)
        guard !flushWires.isEmpty else { return outboxFx }
        return .merge([outboxFx] + callFlushEffects(flushWires, nick: nick))
    }

    private struct CallFlushWire {
        var peer: String
        var contact: DmContact?
        var wire: String
    }

    private func reconnectCallWires(wasConnected: Bool, state: inout State) -> [CallFlushWire] {
        guard !wasConnected else { return [] }
        var flushWires: [CallFlushWire] = []
        appendQueuedSignals(&flushWires, state: &state)
        appendRegatheredIce(&flushWires, state: state)
        return flushWires
    }

    private func appendQueuedSignals(_ flushWires: inout [CallFlushWire], state: inout State) {
        let nowUnixS = UInt64(Date().timeIntervalSince1970)
        let queued = state.pendingCallSignals
        state.pendingCallSignals.removeAll()
        for item in queued {
            guard freshCallWire(item.wire, nowUnixS: nowUnixS) else { continue }
            guard signalMatchesActiveCall(item, state: state) else { continue }
            let contact = state.dmContacts.first {
                $0.contactLabel.caseInsensitiveCompare(item.peer) == .orderedSame
            }
            flushWires.append(CallFlushWire(peer: item.peer, contact: contact, wire: item.wire))
        }
    }

    private func freshCallWire(_ wire: String, nowUnixS: UInt64) -> Bool {
        NhCallSignal.decode(wire, nowUnixS: nowUnixS) != nil
            || NhCallSignal.decodeCandidate(wire, nowUnixS: nowUnixS) != nil
    }

    private func signalMatchesActiveCall(_ item: State.PendingCallSignal, state: State) -> Bool {
        item.isTerminal
            || item.callId.isEmpty
            || state.callId.isEmpty
            || item.callId == state.callId
    }

    private func appendRegatheredIce(_ flushWires: inout [CallFlushWire], state: State) {
        guard let peer = state.callPeer else { return }
        let live = state.callPhase == .active || state.callPhase == .outgoing || state.callPhase == .incoming
        guard live else { return }
        let contact = state.dmContacts.first {
            $0.contactLabel.caseInsensitiveCompare(peer) == .orderedSame
        }
        let queued = flushWires
        for wire in NhRtcMediaController.shared.regatherIce() where !alreadyQueued(peer: peer, wire: wire, in: queued) {
            flushWires.append(CallFlushWire(peer: peer, contact: contact, wire: wire))
        }
    }

    private func alreadyQueued(peer: String, wire: String, in wires: [CallFlushWire]) -> Bool {
        wires.contains { $0.peer == peer && $0.wire == wire }
    }

    private func connectedOutboxEffect(nick: String) -> Effect<Action> {
        .merge(
            .run { send in
                await DarkircCryptoStore.shared.registerAllWithRust()
                await Self.flushOutbox(nick: nick, send: send)
            },
            .run { send in
                while !Task.isCancelled {
                    try await Task.sleep(nanoseconds: Self.resendTickNanos)
                    await Self.flushOutbox(nick: nick, send: send)
                }
            }
            .cancellable(id: CancelID.outboxResend, cancelInFlight: true)
        )
    }

    private func callFlushEffects(_ flushWires: [CallFlushWire], nick: String) -> [Effect<Action>] {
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
        return peerOrder.compactMap { peer in
            guard let group = byPeer[peer] else { return nil }
            return sendCallSignalBatchEffect(
                peer: peer,
                contact: group.contact,
                nick: nick,
                wires: group.wires,
                isConnected: true
            )
        }
    }
}
