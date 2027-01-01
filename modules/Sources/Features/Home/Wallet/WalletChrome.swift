//
//  WalletChrome.swift
//
//  Wallet hub chrome shared with tests: primary action order and the
//  testnet-only header pill.
//

import Foundation
import Generated
import Utils

/// Primary wallet actions, left to right: Send, Receive, Request.
public enum WalletPrimaryAction: String, CaseIterable, Hashable, Sendable {
    case send
    case receive
    case request

    public var title: String {
        switch self {
        case .send:
            L10n.Nighthawk.WalletTab.actionSend
        case .receive:
            L10n.Nighthawk.WalletTab.actionReceive
        case .request:
            L10n.Nighthawk.WalletTab.actionRequest
        }
    }

    public var walletAction: Wallet.Action {
        switch self {
        case .send:
            .sendMoneyTapped
        case .receive:
            .receiveMoneyTapped
        case .request:
            .requestMoneyTapped
        }
    }

    public func isEnabled(syncFailed: Bool, syncStopped: Bool) -> Bool {
        switch self {
        case .send:
            !syncFailed && !syncStopped
        case .receive, .request:
            true
        }
    }
}

/// Subtle Testnet pill on the wallet header. Mainnet builds never show it.
public enum WalletNetworkBadge {
    public static func showsTestnetPill(network: DarkfiNetwork) -> Bool {
        network == .testnet
    }
}
