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
        var status = ""
        var phase = ""
        var peerWait = 0
        let peerWaitSeconds: Int
        var pollCount = 0
        var isSyncing = false
        var failedSyncs = 0

        static let syncPhases: Set<String> = ["static_sync", "syncing_dag", "loading_history"]

        /// The first sync over Nym takes minutes, so a sync that runs has no time limit. What ends the wait
        /// after three minutes is a daemon that still has not started, or whose sync failed again and again.
        /// The wait for peers has its own limit.
        var isStuck: Bool {
            pollCount >= 180 && !isSyncing
                && (status == "starting" || phase != "waiting_for_peers" || failedSyncs >= 5)
        }
    }

    func awaitDagConnected(
        send: Send<Action>,
        relay: ChatEventRelay,
        peerWaitSeconds: Int
    ) async -> Bool {
        var snapshot = DagSnapshot(peerWaitSeconds: peerWaitSeconds)
        while !(await dagWaitInterrupted(relay)) {
            snapshot.pollCount += 1
            snapshot.status = darkircRuntime.status()
            snapshot.phase = darkircRuntime.connectionPhase()
            switch await observeDagPoll(send: send, relay: relay, snapshot: &snapshot) {
            case .connected:
                return true
            case .failed:
                return false
            case .pending where snapshot.isStuck:
                await reportDagFailure(send: send, relay: relay)
                return false
            case .pending:
                break
            }
        }
        return false
    }

    private func dagWaitInterrupted(_ relay: ChatEventRelay) async -> Bool {
        if Task.isCancelled {
            relay.finish()
            return true
        }
        do {
            try await clock.sleep(for: .seconds(1))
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
        case "running":
            return await observeRunning(send: send, relay: relay, snapshot: &snapshot)
        case "starting":
            await send(.embeddedNodeStatusChanged(.starting))
            await send(.dagSyncStatusUpdate(phaseLabel(snapshot)))
            return .pending
        default:
            await reportDagFailure(send: send, relay: relay)
            return .failed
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
        if snapshot.phase == "failed" {
            await reportDagFailure(send: send, relay: relay)
            return .failed
        }
        snapshot.peerWait = 0
        snapshot.isSyncing = DagSnapshot.syncPhases.contains(snapshot.phase)
        await send(.embeddedNodeStatusChanged(snapshot.isSyncing ? .syncingDag : .starting))
        await send(.dagSyncStatusUpdate(phaseLabel(snapshot)))
        return .pending
    }

    private func observePeerWait(
        send: Send<Action>,
        relay: ChatEventRelay,
        snapshot: inout DagSnapshot
    ) async -> DagWait {
        if snapshot.isSyncing {
            // The daemon goes back to waiting when a sync failed, and then tries again.
            snapshot.isSyncing = false
            snapshot.failedSyncs += 1
        }
        snapshot.peerWait += 1
        if snapshot.peerWait % 25 == 0 {
            darkircRuntime.nudgePeers()
        }
        await send(.embeddedNodeStatusChanged(.waitingForPeers))
        await send(.dagSyncStatusUpdate(phaseLabel(snapshot)))
        if snapshot.peerWait >= snapshot.peerWaitSeconds {
            await reportDagFailure(send: send, relay: relay)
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
        let outboxFx = connectedOutboxEffect(nick: nick)
        guard !wasConnected else { return outboxFx }
        if isInCall(state) {
            // The network may have changed. New candidates follow as call events.
            callMedia.regatherIce()
        }
        let callFx = queuedCallWires(state: &state).map {
            sendCallSignalsEffect(peer: $0.peer, contact: callContact($0.peer, state: state), nick: nick, wires: $0.wires)
        }
        return .merge([outboxFx] + callFx)
    }

    /// What had to wait while chat was offline, in order, by peer.
    private func queuedCallWires(state: inout State) -> [(peer: String, wires: [String])] {
        let queued = state.pendingCallSignals
        state.pendingCallSignals = []
        var byPeer: [(peer: String, wires: [String])] = []
        for item in queued where currentCallFrame(item.wire) != nil && stillMatters(item, state: state) {
            if let index = byPeer.firstIndex(where: { $0.peer == item.peer }) {
                byPeer[index].wires.append(item.wire)
            } else {
                byPeer.append((item.peer, [item.wire]))
            }
        }
        return byPeer
    }

    private func stillMatters(_ item: State.PendingCallSignal, state: State) -> Bool {
        item.isTerminal || state.callId.isEmpty || item.callId == state.callId || item.callId == state.incomingOffer?.callId
    }

    private func connectedOutboxEffect(nick: String) -> Effect<Action> {
        .run { send in
            await DarkircCryptoStore.shared.registerAllWithRust()
            while !Task.isCancelled {
                await Self.flushOutbox(nick: nick, send: send)
                guard !Task.isCancelled else { break }
                try await Task.sleep(nanoseconds: Self.resendTickNanos)
            }
        }
        .cancellable(id: CancelID.outboxResend, cancelInFlight: true)
    }
}
