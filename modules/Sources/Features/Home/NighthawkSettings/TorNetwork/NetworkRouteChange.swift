//
//  NetworkRouteChange.swift
//  Home
//
//  Moves chat and the wallet to the network in the settings.
//

import ComposableArchitecture
import DarkfiCore
import Foundation
import Models
import SDKSynchronizer
import UserPreferencesStorage

struct NetworkRoute: Equatable, Sendable {
    let network: NighthawkSetting.PrivacyNetwork
    let torPort: UInt16
    let usesBuiltInTor: Bool

    init(network: NighthawkSetting.PrivacyNetwork, torPort: String?, usesBuiltInTor: Bool) {
        self.network = network
        self.torPort = torPort.flatMap(UInt16.init) ?? TorDarkfidEndpoint.defaultSocksPort
        self.usesBuiltInTor = usesBuiltInTor
    }

    init(network: NighthawkSetting.PrivacyNetwork, preferences: UserPreferencesStorageClient) {
        self.init(network: network, torPort: preferences.torSocksPort(), usesBuiltInTor: preferences.useEmbeddedTor())
    }

    var transportKind: Int32 {
        switch network {
        case .nym: 0
        case .tor: 1
        case .direct: 2
        }
    }
}

/// The work belongs to the app and not to a settings page: closing the page must not stop it half way.
/// Of several quick choices the last one wins.
final class NetworkRouteChange: Sendable {
    struct Steps: Sendable {
        /// Gives the proxies a new password, stops the others and starts the one for the route.
        var applyTransport: @Sendable (NetworkRoute) -> Void
        var stopBuiltInTor: @Sendable () -> Void
        var restartChat: @Sendable () -> Void
        /// Captures chat's stop generation before the route changes, so a stop during the change wins.
        var prepareChatRestart: (@Sendable () -> (@Sendable () -> Void))?

        init(
            applyTransport: @escaping @Sendable (NetworkRoute) -> Void,
            stopBuiltInTor: @escaping @Sendable () -> Void,
            restartChat: @escaping @Sendable () -> Void,
            prepareChatRestart: (@Sendable () -> (@Sendable () -> Void))? = nil
        ) {
            self.applyTransport = applyTransport
            self.stopBuiltInTor = stopBuiltInTor
            self.restartChat = restartChat
            self.prepareChatRestart = prepareChatRestart
        }
    }

    private let steps: Steps
    /// Not the main queue: a start of Tor waits for the end of the one before.
    private let queue = DispatchQueue(label: "nh.transport.route", qos: .userInitiated)
    private let newest = LockIsolated(0)

    /// Counts the choices. For tests.
    var latestNumber: Int { newest.value }

    init(steps: Steps) {
        self.steps = steps
    }

    /// Returns when chat is off the old network. The wallet opens again after that.
    func move(to route: NetworkRoute, reopenWallet: @escaping @Sendable () async -> Void) async {
        let restartChat = steps.prepareChatRestart?() ?? steps.restartChat
        let number = newest.withValue { newest in
            newest += 1
            return newest
        }
        await withCheckedContinuation { continuation in
            queue.async {
                if self.newest.value == number { self.leaveOldNetwork(for: route, restartChat: restartChat) }
                continuation.resume()
            }
        }
        Task.detached {
            guard self.newest.value == number else { return }
            await reopenWallet()
        }
    }

    private func leaveOldNetwork(for route: NetworkRoute, restartChat: @Sendable () -> Void) {
        // A Tor that runs already would stay on its old port.
        if route.network == .tor { steps.stopBuiltInTor() }
        steps.applyTransport(route)
        // Rust starts its own Tor every time. It would take the port of the user's Tor.
        if route.network == .tor, !route.usesBuiltInTor { steps.stopBuiltInTor() }
        // Last, because chat reads the password of the proxy only when it starts.
        restartChat()
    }
}

extension NetworkRouteChange: DependencyKey {
    static let liveValue = NetworkRouteChange(steps: Steps(
        applyTransport: { route in
            WalletNetworkWarmStart.ensureNetworkStorageConfigured()
            TransportHooks.apply(
                kind: route.transportKind,
                nymPort: Int32(NighthawkSetting.PrivacyNetwork.nymSocksPort),
                torPort: Int32(route.torPort)
            )
        },
        stopBuiltInTor: { DarkfiFfiSafe.stopArtiProxy() },
        restartChat: { DarkircDaemonManager.shared.requestRestart() },
        prepareChatRestart: {
            let generation = DarkircDaemonManager.shared.stopGeneration
            return { DarkircDaemonManager.shared.requestRestart(generation: generation) }
        }
    ))
    static let testValue = NetworkRouteChange(steps: Steps(
        applyTransport: { _ in },
        stopBuiltInTor: {},
        restartChat: {}
    ))
}

extension DependencyValues {
    var networkRouteChange: NetworkRouteChange {
        get { self[NetworkRouteChange.self] }
        set { self[NetworkRouteChange.self] = newValue }
    }
}
