//
//  SpendCheck.swift
//  SendFlow
//

import ComposableArchitecture
import Generated
import LocalAuthenticationClient
import UserPreferencesStorage

/// The lock in front of everything that takes coins out of the wallet: Send, and what the DAO
/// screens broadcast.
public struct SpendCheck {
    @Dependency(\.localAuthenticationContext) private var localAuthenticationContext
    @Dependency(\.ownerPin) private var ownerPin
    @Dependency(\.userStoredPreferences) private var userStoredPreferences

    public init() {}

    public var isNeeded: Bool {
        userStoredPreferences.areBiometricsEnabled() || ownerPin.isSet()
    }

    public func passes() async -> Bool {
        let asksDevice = userStoredPreferences.areBiometricsEnabled()
        return await OwnerCheck.passes(
            reason: L10n.Nighthawk.LocalAuthentication.sendFundsReason,
            asksDevice: asksDevice,
            opensWithoutLock: !asksDevice,
            device: localAuthenticationContext,
            pin: ownerPin
        )
    }
}
