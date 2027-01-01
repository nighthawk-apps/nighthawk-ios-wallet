//
//  HdReceiveLookahead.swift
//  SDKSynchronizer
//
//  blackhawk restore scans `HD_LOOKAHEAD` unused HD indices past the last
//  known address (`bootstrap.rs`). Deriving past that window makes funds
//  sent to the extra address unrecoverable from the seed phrase.
//

import DarkfiCore
import Foundation
import Utils

/// Restore-safe HD receive-address window. Matches blackhawk `HD_LOOKAHEAD`.
public enum HdReceiveLookahead {
    /// How many extra HD addresses a seed restore can find past the default.
    public static let window = 5

    /// HD addresses already derived, excluding the default deposit address.
    public static func extraHdAddresses(listed: [String], primary: String?) -> [String] {
        let normalized = uniqueNormalized(listed)
        let primaryNorm = ReceiveAddressResolution.normalized(primary) ?? normalized.first
        guard let primaryNorm else { return [] }
        return normalized.filter { $0 != primaryNorm }
    }

    /// True when another HD index can be derived and still sit inside the restore window.
    public static func canDeriveNewAddress(listed: [String], primary: String?) -> Bool {
        extraHdAddresses(listed: listed, primary: primary).count < window
    }

    /// Next address inside the recoverable HD window. Never returns an index past `window`.
    public static func reuseAddress(
        listed: [String],
        primary: String?,
        current: String?
    ) -> String? {
        let extras = extraHdAddresses(listed: listed, primary: primary)
        let recoverable = Array(extras.prefix(window))
        guard !recoverable.isEmpty else {
            return ReceiveAddressResolution.normalized(primary) ?? uniqueNormalized(listed).first
        }
        let currentNorm = ReceiveAddressResolution.normalized(current)
        if let currentNorm, let index = recoverable.firstIndex(of: currentNorm) {
            return recoverable[(index + 1) % recoverable.count]
        }
        return recoverable.first
    }

    private static func uniqueNormalized(_ listed: [String]) -> [String] {
        var seen = Set<String>()
        var unique: [String] = []
        for address in listed {
            guard let normalized = ReceiveAddressResolution.normalized(address) else { continue }
            if seen.insert(normalized).inserted {
                unique.append(normalized)
            }
        }
        return unique
    }
}

extension WalletHandleManager {
    /// Money addresses currently held by the wallet.
    func listedReceiveAddresses() throws -> [String] {
        guard let handle else {
            throw DarkfiError(message: "Wallet not initialized")
        }
        return try handle.listAddresses()
    }

    /// Derive the next HD address, or reuse one inside the restore lookahead window.
    func generateOrReuseReceiveAddress() throws -> String {
        guard let handle else {
            throw DarkfiError(message: "Wallet not initialized")
        }
        let listed = try handle.listAddresses()
        let primary = try? handle.primaryDepositAddress()
        if !HdReceiveLookahead.canDeriveNewAddress(listed: listed, primary: primary) {
            let current = currentReceiveAddress(primary: primary)
            guard let reused = HdReceiveLookahead.reuseAddress(
                listed: listed,
                primary: primary,
                current: current
            ) else {
                throw DarkfiError(message: "HD lookahead window is full")
            }
            pinReceiveAddress(reused)
            return reused
        }
        let address = try handle.generateNewAddress()
        pinReceiveAddress(address)
        return address
    }
}
