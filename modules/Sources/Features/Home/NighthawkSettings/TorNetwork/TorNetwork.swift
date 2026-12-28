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

        // ── Wallet network and chat routing ─────────────────────────────
        public var privacyNetwork: NighthawkSetting.PrivacyNetwork = .default
        public var disableDirectConnection: Bool = false
        public var torForChat: Bool = false

        public var torForWallet: Bool { privacyNetwork == .tor }

        // ── Nym status (wallet network = .nym) ─────────────────────────
        public var nymStatus: ArtiStatus = .stopped

        // ── Tor provider ────────────────────────────────────────────────
        public enum TorMode: String, Equatable, CaseIterable {
            case embeddedArti  // In-process Rust Arti SOCKS
            case externalSocks // External Tor/SOCKS5 proxy
        }
        public var torMode: TorMode = .embeddedArti

        // ── External SOCKS (used when torMode == .externalSocks) ───────
        public var externalSocksAddress: String = "127.0.0.1"
        public var externalSocksPort: String = "9050"

        // ── Arti status ────────────────────────────────────────────────
        public enum ArtiStatus: String, Equatable {
            case stopped = "Stopped"
            case bootstrapping = "Bootstrapping…"
            case connected = "Connected"
            case failed = "Failed"
        }
        public var artiStatus: ArtiStatus = .stopped
        public var artiBootstrapProgress: Double = 0.0
        public var pendingDismiss: Bool = false

        // ── Derived ────────────────────────────────────────────────────
        public var isTorEnabled: Bool { torForWallet }
        public var isNymEnabled: Bool { privacyNetwork == .nym }
        public var isUsingEmbedded: Bool { torMode == .embeddedArti }

        public var socksEndpoint: String {
            if isUsingEmbedded {
                return "127.0.0.1:9050"
            }
            return "\(externalSocksAddress):\(externalSocksPort)"
        }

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

        // Wallet network and chat routing
        case privacyNetworkSelected(NighthawkSetting.PrivacyNetwork)
        case torForChatToggled(Bool)

        // Nym lifecycle
        case startNym
        case stopNym
        case nymStatusChanged(State.ArtiStatus)

        // Provider
        case torModeChanged(State.TorMode)

        // Arti lifecycle
        case startArti
        case stopArti
        case artiStatusChanged(State.ArtiStatus)
        case artiBootstrapProgressUpdated(Double)

        // Apply & restart
        case applyAndReconnect
        case applyCompleted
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
                state.torForChat = userStoredPreferences.torForChatEnabled()
                state.torMode = userStoredPreferences.useEmbeddedTor()
                    ? .embeddedArti : .externalSocks
                if let host = userStoredPreferences.torSocksHost() {
                    state.externalSocksAddress = host
                }
                if let port = userStoredPreferences.torSocksPort() {
                    state.externalSocksPort = port
                }
                if DarkfiFfiSafe.isArtiRunning() {
                    state.artiStatus = .connected
                    state.artiBootstrapProgress = 1.0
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
                let kind: Int32
                switch network {
                case .tor: kind = 1
                case .direct: kind = 2
                case .nym: kind = 0
                }
                TransportHooks.apply(
                    kind: kind,
                    nymPort: Int32(NighthawkSetting.PrivacyNetwork.nymSocksPort),
                    torPort: Int32(state.externalSocksPort) ?? 9050
                )
                userStoredPreferences.setWalletPrivacyNetwork(network)
                let nymEffect: Effect<Action> = network == .nym ? .send(.startNym) : .send(.stopNym)
                return .merge(
                    nymEffect,
                    resolveArtiLifecycle(state: &state),
                    .run { [walletStorage, sdkSynchronizer, mnemonic] _ in
                        DarkircDaemonManager.shared.requestRestart()
                        // Rebuild handle so Rust installs the new SOCKS/direct route.
                        try? await WalletTransportReprepare.reprepareExisting(
                            walletStorage: walletStorage,
                            sdkSynchronizer: sdkSynchronizer,
                            mnemonic: mnemonic
                        )
                    }
                )

            case .startNym:
                guard state.nymStatus != .bootstrapping,
                      state.nymStatus != .connected else { return .none }
                state.nymStatus = .bootstrapping
                return Self.nymBootstrapEffect()

            case .stopNym:
                DarkfiFfiSafe.stopNymProxy()
                state.nymStatus = .stopped
                return .none

            case let .nymStatusChanged(status):
                state.nymStatus = status
                return .none

            case let .torForChatToggled(enabled):
                state.torForChat = enabled
                userStoredPreferences.setTorForChatEnabled(enabled)
                return resolveArtiLifecycle(state: &state)

            case let .torModeChanged(mode):
                state.torMode = mode
                userStoredPreferences.setUseEmbeddedTor(mode == .embeddedArti)
                return resolveArtiLifecycle(state: &state)

            case .startArti:
                guard state.artiStatus != .bootstrapping,
                      state.artiStatus != .connected else { return .none }
                state.artiStatus = .bootstrapping
                state.artiBootstrapProgress = 0.0
                let portString = state.externalSocksPort
                return .run { send in
                    await send(.artiBootstrapProgressUpdated(0.1))
                    let port = UInt16(portString) ?? 9050
                    _ = DarkfiFfiSafe.startArtiProxySafely(socksPort: port)
                    // Arti bootstrap is async — poll readiness instead of reporting immediately.
                    for i in 0..<60 {
                        if DarkfiFfiSafe.isArtiRunning() {
                            await send(.artiBootstrapProgressUpdated(1.0))
                            await send(.artiStatusChanged(.connected))
                            return
                        }
                        await send(.artiBootstrapProgressUpdated(min(0.95, 0.1 + Double(i) / 60.0)))
                        try await Task.sleep(nanoseconds: 500_000_000)
                    }
                    await send(.artiStatusChanged(.failed))
                }

            case .stopArti:
                DarkfiFfiSafe.stopArtiProxy()
                state.artiStatus = .stopped
                state.artiBootstrapProgress = 0.0
                return .none

            case let .artiStatusChanged(status):
                state.artiStatus = status
                return .none

            case let .artiBootstrapProgressUpdated(progress):
                state.artiBootstrapProgress = progress
                return .none

            case .applyAndReconnect:
                userStoredPreferences.setTorSocksHost(state.externalSocksAddress)
                userStoredPreferences.setTorSocksPort(state.externalSocksPort)

                let torForWallet = state.torForWallet
                let torEnabled = state.isTorEnabled
                let useEmbedded = state.isUsingEmbedded
                let socksPort = state.externalSocksPort
                let hadSessionOverride = SessionPrivacyOverride.forceDirectThisSession
                if state.privacyNetwork != .direct {
                    SessionPrivacyOverride.clear()
                    TransportHooks.clearSessionOverride()
                }

                return .run { [walletStorage, sdkSynchronizer, mnemonic] send in
                    WalletNetworkWarmStart.ensureNetworkStorageConfigured()
                    if torEnabled && useEmbedded {
                        let port = UInt16(socksPort) ?? 9050
                        _ = DarkfiFfiSafe.startArtiProxySafely(socksPort: port)
                    } else if !torEnabled || !useEmbedded {
                        DarkfiFfiSafe.stopArtiProxy()
                    }

                    if torForWallet || hadSessionOverride {
                        DarkircDaemonManager.shared.requestRestart()
                        try? await WalletTransportReprepare.reprepareExisting(
                            walletStorage: walletStorage,
                            sdkSynchronizer: sdkSynchronizer,
                            mnemonic: mnemonic
                        )
                    }

                    await send(.applyCompleted)
                }

            case .applyCompleted:
                if state.pendingDismiss {
                    state.pendingDismiss = false
                    return .send(.delegate(.dismiss))
                }
                return .none

            case .doneTapped:
                state.pendingDismiss = true
                return .send(.applyAndReconnect)

            case .delegate:
                return .none
            }
        }
    }

    // ── Arti lifecycle resolution (matches AppTorCoordinator logic) ────────
    private func resolveArtiLifecycle(state: inout State) -> Effect<Action> {
        if state.isTorEnabled && state.isUsingEmbedded {
            if state.artiStatus == .stopped || state.artiStatus == .failed {
                return .send(.startArti)
            }
        } else if !state.isTorEnabled || !state.isUsingEmbedded {
            if state.artiStatus == .connected || state.artiStatus == .bootstrapping {
                return .send(.stopArti)
            }
        }
        return .none
    }

    public init() {}
}

private extension TorNetwork {
    static func currentNymStatus() -> State.ArtiStatus {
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
