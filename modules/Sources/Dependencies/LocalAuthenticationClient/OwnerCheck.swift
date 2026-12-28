//
//  OwnerCheck.swift
//  LocalAuthenticationClient
//

import Dependencies
import Models

/// Asks for the owner of the wallet before coins leave it or the recovery phrase is shown: Face ID,
/// Touch ID or the passcode, and the app PIN where the device has none of them or refused.
public enum OwnerCheck {
    /// - Parameters:
    ///   - asksDevice: whether the device check is tried before the app PIN.
    ///   - opensWithoutLock: the answer when there is neither a device check nor an app PIN.
    public static func passes(
        reason: String,
        asksDevice: Bool,
        opensWithoutLock: Bool,
        device: LocalAuthContextClientGenerator,
        pin: OwnerPinClient
    ) async -> Bool {
        let context = device()
        if asksDevice, (try? context.canEvaluatePolicy(.deviceOwnerAuthentication)) == true {
            if (try? await context.evaluatePolicy(.deviceOwnerAuthentication, reason)) == true { return true }
            return pin.isSet() ? await pin.ask(reason) : false
        }
        return pin.isSet() ? await pin.ask(reason) : opensWithoutLock
    }
}

public struct OwnerPinClient: Sendable {
    public var isSet: @Sendable () -> Bool
    /// Shows the PIN prompt. True only for the right PIN.
    public var ask: @Sendable (_ reason: String) async -> Bool

    public init(isSet: @escaping @Sendable () -> Bool, ask: @escaping @Sendable (_ reason: String) async -> Bool) {
        self.isSet = isSet
        self.ask = ask
    }
}

extension DependencyValues {
    public var ownerPin: OwnerPinClient {
        get { self[OwnerPinKey.self] }
        set { self[OwnerPinKey.self] = newValue }
    }

    private enum OwnerPinKey: DependencyKey {
        static let liveValue = OwnerPinClient(
            isSet: { SecurityPinStore.isPinSet() },
            ask: { await OwnerPinPrompt.ask(reason: $0) }
        )
        static let testValue = OwnerPinClient(isSet: { false }, ask: { _ in false })
    }
}
