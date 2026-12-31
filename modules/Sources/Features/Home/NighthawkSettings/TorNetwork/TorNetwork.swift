//
//  TorNetwork.swift
//  stealth
//
//  Settings → Network reducer: the sync server, then the privacy network.
//  TorNetworkSettingsScreen. The wallet network (Nym by default, Tor, or Direct) carries
//  lightwalletd traffic; the in-process Arti SOCKS proxy also serves DarkIRC chat P2P.
//

import ComposableArchitecture
import DarkfiCore
import Foundation
import Generated
import MnemonicClient
import Models
import SDKSynchronizer
import UserPreferencesStorage
import WalletStorage

@Reducer
public struct TorNetwork {
    @ObservableState
    public struct State: Equatable {
        // ── Sync server (top of the screen) ─────────────────────────────
        public var server = ChangeServer.State()

        // ── App network ─────────────────────────────────────────────────
        public var privacyNetwork: NighthawkSetting.PrivacyNetwork = .default
        public var disableDirectConnection: Bool = false

        // ── Nym status (wallet network = .nym) ─────────────────────────
        public enum NymStatus: String, Equatable {
            case stopped = "Stopped"
            case bootstrapping = "Bootstrapping…"
            case connected = "Connected"
            case failed = "Failed"

            /// User-facing status. Raw values stay English for the FFI mapping.
            var localizedLabel: String {
                switch self {
                case .stopped: return L10n.Nighthawk.Sync.Message.stopped
                case .bootstrapping: return L10n.Nighthawk.Chat.routeBootstrapping
                case .connected: return L10n.Nighthawk.Chat.Status.connected
                case .failed: return L10n.Nighthawk.Chat.Status.failedShort
                }
            }
        }
        public var nymStatus: NymStatus = .stopped

        // ── Tor provider ────────────────────────────────────────────────
        public enum TorMode: String, Equatable, CaseIterable {
            case embeddedArti  // In-process Rust Arti SOCKS
            case externalSocks // External Tor/SOCKS5 proxy
        }
        public var torMode: TorMode = .embeddedArti

        // ── SOCKS address. The built-in Tor uses only the port. ─────────
        public var externalSocksAddress: String = TorDarkfidEndpoint.defaultSocksHost
        public var externalSocksPort: String = "9050"

        // ── Derived ────────────────────────────────────────────────────
        public var isTorEnabled: Bool { privacyNetwork == .tor }
        public var isNymEnabled: Bool { privacyNetwork == .nym }
        public var isUsingEmbedded: Bool { torMode == .embeddedArti }

        /// Descriptive text for the SOCKS section.
        public var socksDescription: String {
            if isUsingEmbedded && isTorEnabled {
                return L10n.Nighthawk.SettingsTab.TorNetwork.socksDescriptionEmbedded
            }
            return L10n.Nighthawk.SettingsTab.TorNetwork.socksDescriptionExternal
        }

        public init() {}
    }

    public enum Action: BindableAction, Equatable {
        case binding(BindingAction<State>)
        case onAppear
        case server(ChangeServer.Action)

        case privacyNetworkSelected(NighthawkSetting.PrivacyNetwork)
        case torModeChanged(State.TorMode)

        // Nym lifecycle
        case startNym
        case nymStatusChanged(State.NymStatus)

        case doneTapped

        // Delegate
        case delegate(Delegate)

        public enum Delegate: Equatable {
            case dismiss
        }
    }

    @Dependency(\.sdkSynchronizer) var sdkSynchronizer
    @Dependency(\.userStoredPreferences) var userStoredPreferences
    @Dependency(\.walletStorage) var walletStorage
    @Dependency(\.mnemonic) var mnemonic
    @Dependency(\.networkRouteChange) var networkRouteChange

    private enum CancelID { case move }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Scope(state: \.server, action: \.server) {
            ChangeServer()
        }

        Reduce { state, action in
            switch action {
            case .binding, .server:
                return .none

            case .onAppear:
                state.disableDirectConnection = userStoredPreferences.disableDirectConnection()
                state.privacyNetwork = SessionPrivacyOverride.resolved(
                    stored: userStoredPreferences.walletPrivacyNetwork()
                )
                state.nymStatus = Self.currentNymStatus()
                state.torMode = userStoredPreferences.useEmbeddedTor()
                    ? .embeddedArti : .externalSocks
                if let host = userStoredPreferences.torSocksHost() {
                    state.externalSocksAddress = host
                }
                if let port = userStoredPreferences.torSocksPort() {
                    state.externalSocksPort = port
                }
                return .none

            case let .privacyNetworkSelected(network):
                guard !(state.disableDirectConnection && network == .direct) else { return .none }
                guard network != state.privacyNetwork || SessionPrivacyOverride.forceDirectThisSession else {
                    return .none
                }
                state.privacyNetwork = network
                // Explicit user choice clears session-only Direct override.
                SessionPrivacyOverride.clear()
                TransportHooks.clearSessionOverride()
                userStoredPreferences.setWalletPrivacyNetwork(network)
                if network != .nym { state.nymStatus = .stopped }
                return moveEffect(state)

            case let .torModeChanged(mode):
                guard mode != state.torMode else { return .none }
                state.torMode = mode
                userStoredPreferences.setUseEmbeddedTor(mode == .embeddedArti)
                return state.isTorEnabled ? moveEffect(state) : .none

            case .startNym:
                guard state.isNymEnabled, state.nymStatus != .bootstrapping,
                      state.nymStatus != .connected else { return .none }
                state.nymStatus = .bootstrapping
                return Self.nymBootstrapEffect()

            case let .nymStatusChanged(status):
                // A late report of a Nym that the user has left.
                guard state.isNymEnabled else { return .none }
                state.nymStatus = status
                return .none

            case .doneTapped:
                let isAddressChanged = state.externalSocksAddress != userStoredPreferences.torSocksHost()
                    || state.externalSocksPort != userStoredPreferences.torSocksPort()
                userStoredPreferences.setTorSocksHost(state.externalSocksAddress)
                userStoredPreferences.setTorSocksPort(state.externalSocksPort)
                return .concatenate(
                    isAddressChanged && state.isTorEnabled ? moveEffect(state) : .none,
                    .send(.delegate(.dismiss))
                )

            case .delegate:
                return .none
            }
        }
    }

    private func moveEffect(_ state: State) -> Effect<Action> {
        let route = NetworkRoute(network: state.privacyNetwork, preferences: userStoredPreferences)
        return .run { [networkRouteChange, walletStorage, sdkSynchronizer, mnemonic] send in
            await networkRouteChange.move(to: route) {
                // Rebuild handle so Rust installs the new SOCKS/direct route.
                try? await WalletTransportReprepare.reprepareExisting(
                    walletStorage: walletStorage,
                    sdkSynchronizer: sdkSynchronizer,
                    mnemonic: mnemonic
                )
            }
            await send(.startNym)
        }
        .cancellable(id: CancelID.move, cancelInFlight: true)
    }

    public init() {}
}

private extension TorNetwork {
    static func currentNymStatus() -> State.NymStatus {
        switch DarkfiFfiSafe.nymStatus() {
        case "connected", "reconnecting":
            return .connected
        case "bootstrapping":
            return .bootstrapping
        case "failed":
            return .failed
        default:
            return DarkfiFfiSafe.isNymRunning() ? .connected : .stopped
        }
    }

    static func nymBootstrapEffect() -> Effect<Action> {
        .run { send in
            let started = await Task.detached(priority: .utility) {
                DarkfiFfiSafe.startNymProxySafely(socksPort: NighthawkSetting.PrivacyNetwork.nymSocksPort)
            }.value
            let initialStatus = DarkfiFfiSafe.nymStatus()
            guard started
                || DarkfiFfiSafe.isNymRunning()
                || initialStatus == "bootstrapping"
                || initialStatus == "connected"
                || initialStatus == "reconnecting" else {
                await send(.nymStatusChanged(.failed))
                return
            }
            // Rust reports `failed` once it has given up. Until then it is still trying, however long
            // that takes, and `stopped` means that the user chose another network.
            while true {
                let status = DarkfiFfiSafe.nymStatus()
                if DarkfiFfiSafe.isNymRunning() || status == "connected" || status == "reconnecting" {
                    await send(.nymStatusChanged(.connected))
                    return
                }
                if status == "failed" {
                    await send(.nymStatusChanged(.failed))
                    return
                }
                if status == "stopped" {
                    return
                }
                try await Task.sleep(nanoseconds: 500_000_000)
            }
        }
    }
}
