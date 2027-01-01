//
//  ReceiveAddressResolution.swift
//  SDKSynchronizer
//
//  `generate_new_address` imports the next HD key with `is_default = 0`, so
//  `primaryDepositAddress()` keeps returning the original default. The receive
//  address the user just derived has to win over that primary on later reloads
//  and after the process is killed and launched again.
//

import Foundation

public enum ReceiveAddressResolution {
    /// Prefer a user-selected generated address over the wallet default.
    public static func current(pinned: String?, primary: String?) -> String? {
        if let pinned = normalized(pinned) {
            return pinned
        }
        return normalized(primary)
    }

    public static func normalized(_ address: String?) -> String? {
        guard let address else { return nil }
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
