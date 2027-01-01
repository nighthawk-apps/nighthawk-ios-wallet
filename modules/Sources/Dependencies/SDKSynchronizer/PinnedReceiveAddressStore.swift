//
//  PinnedReceiveAddressStore.swift
//  SDKSynchronizer
//
//  New Address pins a derived receive address that `primaryDepositAddress()`
//  will not return. The pin has to survive process death so QR, copy, chat,
//  and App startup keep advertising that address after relaunch.
//

import Foundation

enum PinnedReceiveAddressStore {
    static let defaultsKey = "nighthawk.pinnedReceiveAddress"

    static func save(_ address: String, defaults: UserDefaults = .standard) {
        guard let trimmed = ReceiveAddressResolution.normalized(address) else {
            clear(defaults: defaults)
            return
        }
        defaults.set(trimmed, forKey: defaultsKey)
    }

    static func load(defaults: UserDefaults = .standard) -> String? {
        ReceiveAddressResolution.normalized(defaults.string(forKey: defaultsKey))
    }

    static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: defaultsKey)
    }
}
