//
//  Home+FailedSends.swift
//  stealth
//
//  A payment can fail long after it was sent: the wallet gives up on it once the
//  network does not know it for some time. The user is told once, in an alert.
//

import ComposableArchitecture
import Models

extension Home {
    private static let maxSeenFailedSends = 200

    /// Show the oldest failed send the user has not seen. An alert cannot open
    /// over a sheet, so with one open this waits for the next block.
    func showNextFailedSend(state: inout State) {
        guard state.alert == nil, state.destination == nil, state.transfer.destination == nil else { return }
        let seen = Set(userStoredPreferences.seenFailedSends())
        guard let event = state.walletInfo.walletEvents.last(where: {
            $0.transaction.status == .failed && !seen.contains($0.id)
        }) else { return }
        state.failedSendInAlert = event.id
        state.alert = .sendFailed(event.transaction)
    }

    func handleAlertDismissed(state: inout State) -> Effect<Action> {
        state.alert = nil
        if let id = state.failedSendInAlert {
            state.failedSendInAlert = nil
            let seen = userStoredPreferences.seenFailedSends() + [id]
            userStoredPreferences.setSeenFailedSends(Array(seen.suffix(Self.maxSeenFailedSends)))
            showNextFailedSend(state: &state)
        }
        return .none
    }
}
