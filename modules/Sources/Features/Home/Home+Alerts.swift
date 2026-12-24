//
//  Home+Alerts.swift
//
//
//  Created by Matthew Watt on 9/23/23.
//

import ComposableArchitecture
import Generated
import Models
import Utils

extension AlertState where Action == Home.Action.Alert {
    public static func cantStartSync(_ error: DarkfiError) -> AlertState {
        AlertState {
            TextState(L10n.Nighthawk.SettingsTab.Alert.Rescan.CantStartSync.title)
        } message: {
            TextState(L10n.Nighthawk.SettingsTab.Alert.Rescan.CantStartSync.message(error.message, 0))
        }
    }

    public static func notEnoughFreeDiskSpace() -> AlertState {
        AlertState {
            TextState(L10n.Nefs.message)
        }
    }

    /// A send that never reached a block. `Transfer` is in the summary of a
    /// payment; a vote or another DAO transaction is none.
    static func sendFailed(_ transaction: TransactionState) -> AlertState {
        let isPayment = transaction.contractSummary?.contains("Transfer") ?? true
        let recipient = transaction.address.map { "\n\n\($0)" } ?? ""
        return AlertState {
            TextState(isPayment ? L10n.Nighthawk.Chat.paymentFailed : L10n.Nighthawk.DaoHub.failedTitle)
        } actions: {
            ButtonState(role: .cancel) {
                TextState(L10n.General.close)
            }
        } message: {
            TextState(L10n.Nighthawk.DaoHub.failedHint + recipient)
        }
    }

    public static func rescanFailed(_ error: DarkfiError) -> AlertState {
        AlertState {
            TextState(L10n.Nighthawk.SettingsTab.Alert.Rescan.Failed.title)
        } message: {
            TextState(L10n.Nighthawk.SettingsTab.Alert.Rescan.Failed.message(error.message, 0))
        }
    }
}
