//
//  App.swift
//
//
//  Created by Matthew Watt on 9/11/23.
//

import ComposableArchitecture
import DarkfiCore
import Utils
import DatabaseFiles
import DerivationTool
import FileManager
import Generated
import Home
import ImportWallet
import ImportWalletSuccess
import MnemonicClient
import Models
import RecoveryPhraseDisplay
import SDKSynchronizer
import Splash
import SwiftUI
import TransactionDetail
import UserPreferencesStorage
import WalletCreated
import WalletStorage
import Welcome

@Reducer
public struct AppReducer {
    enum CancelId { case timer }

    @ObservableState
    public struct State: Equatable {
        @Presents public var alert: AlertState<Action.Alert>?
        public var path = StackState<Path.State>()
        public var splash = Splash.State()
        public var synchronizerStopped = false
        /// Last seen `hasOngoingCall`, so a call ending in the foreground can restart a stopped sync.
        var callWasLive = false
        public var receiveAddress: DarkfiAddress?
        public var latestFiatPrice: Double?
        public var nighthawkColorScheme: ColorScheme? {
            NighthawkThemeController.currentTheme.colorScheme
        }

        var isWelcomeScreenShown: Bool {
            if let currentScreen = path.last {
                return currentScreen[case: \.welcome] != nil
            }

            return false
        }

        var hasOngoingCall: Bool {
            for id in path.ids {
                guard let home = path[id: id, case: \.home] else { continue }
                switch home.chat.callPhase {
                case .outgoing, .active:
                    return true
                // Ringing must not hold the lock off: whoever has the phone would be in the wallet.
                case .incoming, .ended, nil:
                    break
                }
            }
            return false
        }

        public init() {}

        /// Keep App and the live Home wallet info on the same address so
        /// transaction history can load after the address arrives.
        mutating func propagateDarkfiAddress(_ receiveAddress: DarkfiAddress) {
            self.receiveAddress = receiveAddress
            for id in path.ids {
                guard let home = path[id: id, case: \.home] else { continue }
                home.$walletInfo.withLock { $0.receiveAddress = receiveAddress }
                path[id: id, case: \.home] = home
            }
        }
    }

    public enum Action {
        case alert(PresentationAction<Alert>)
        case createWalletFailed(DarkfiError)
        case createWalletSucceeded
        case initializeSDKFailed(DarkfiError)
        case initializeSDKSuccess(shouldResetStack: Bool)
        case deleteWalletSuccess
        case deleteWalletFailed
        case nukeLocalDatabasesSuccess
        case nukeLocalDatabasesFailed
        case path(StackActionOf<Path>)
        case scenePhaseChanged(ScenePhase)
        case splash(Splash.Action)
        case receiveAddressResponse(DarkfiAddress?)

        public enum Alert: Equatable {}
    }

    @Reducer
    public enum Path {
        case about(About)
        case advanced(Advanced)
        case backup(RecoveryPhraseDisplay)
        case chatSettings(ChatSettings)
        case daoHub(DaoHub)
        case display(Display)
        case home(Home)
        case importWallet(ImportWallet)
        case importWalletSuccess(ImportWalletSuccess)
        case notifications(Notifications)
        case recoveryPhraseDisplay(RecoveryPhraseDisplay)
        case security(Security)
        case torNetwork(TorNetwork)
        case transactionDetail(TransactionDetail)
        case transactionHistory(TransactionHistory)
        case walletCreated(WalletCreated)
        case welcome(Welcome)
    }

    @Dependency(\.continuousClock) var clock
    @Dependency(\.databaseFiles) var databaseFiles
    @Dependency(\.date) var date
    @Dependency(\.derivationTool) var derivationTool
    @Dependency(\.fileManager) var fileManager
    @Dependency(\.mainQueue) var mainQueue
    @Dependency(\.mnemonic) var mnemonic
    @Dependency(\.sdkSynchronizer) var sdkSynchronizer
    @Dependency(\.userStoredPreferences) var userStoredPreferences
    @Dependency(\.walletStorage) var walletStorage

    public var body: some ReducerOf<Self> {
        Scope(state: \.splash, action: \.splash) {
            Splash()
        }

        Reduce { state, action in
            switch action {
            case .alert:
                return .none
            case let .createWalletFailed(error):
                state.alert = .cantCreateNewWallet(error)
                for id in state.path.ids {
                    state.path[id: id, case: \.welcome]?.isCreatingWallet = false
                }
                return .none
            case .createWalletSucceeded:
                state.path = StackState([
                    .recoveryPhraseDisplay(.init(flow: .onboarding))
                ])
                return .none
            case let .initializeSDKFailed(error):
                // Fail closed on UX: surface the error. Still open home so chat/settings
                // remain reachable while the synchronizer stays stopped.
                state.alert = .sdkInitFailed(error)
                state.synchronizerStopped = true
                state.splash.hasCompletedInitialRoute = true
                state.path = StackState([
                    .home(
                        homeState(receiveAddress: nil)
                    )
                ])
                return .none
            case let .initializeSDKSuccess(shouldResetStack: shouldResetStack):
                state.synchronizerStopped = false
                state.splash.hasCompletedInitialRoute = true
                if shouldResetStack {
                    state.path = StackState([
                        .home(
                            homeState(receiveAddress: state.receiveAddress)
                        )
                    ])
                }
                return .none
            case .deleteWalletFailed:
                return .none
            case .deleteWalletSuccess:
                DarkircDaemonManager.shared.stopByUser()
                SessionPrivacyOverride.clear()
                TransportHooks.clearSessionOverride()
                TransportHooks.setDirectDisabled(false)
                walletStorage.deleteWallet()
                SecurityPinStore.clearPin()
                userStoredPreferences.removeAll()
                NighthawkContactStore.removeAll()
                DeviceAddressBook.removeAll()
                DarkfiChatDefaults.resetNickname()
                ChatHistoryStore.clearAll()
                let fileMgr = Foundation.FileManager.default
                if let docs = fileMgr.urls(for: .documentDirectory, in: .userDomainMask).first {
                    try? fileMgr.removeItem(at: docs.appendingPathComponent("darkirc_db", isDirectory: true))
                }
                if let appSupport = fileMgr.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
                    try? fileMgr.removeItem(at: appSupport.appendingPathComponent("nighthawk-chat", isDirectory: true))
                    try? fileMgr.removeItem(at: appSupport.appendingPathComponent("darkirc", isDirectory: true))
                }
                state.receiveAddress = nil
                state.latestFiatPrice = nil
                state.splash.hasCompletedInitialRoute = false
                if let eventsCache = URL.latestEventsCache(for: DarkfiNetwork.activeLabel) {
                    try? fileManager.removeItem(eventsCache)
                }
                ChatSessionWipe.eraseCallAndChatSecrets()

                state.path = StackState([.welcome(.init())])
                return .run { _ in
                    await MainActor.run {
                        NighthawkMeshController.shared.wipe()
                    }
                    await DarkircCryptoStore.shared.clearAll()
                    await ChatOutboxStore.shared.clearAll()
                    for _ in 0..<20 {
                        let status = darkircStatus()
                        if status == "not_running" || status == "stopped" || status == "failed" {
                            break
                        }
                        try? await Task.sleep(for: .milliseconds(100))
                    }
                    let fileMgr = Foundation.FileManager.default
                    if let docs = fileMgr.urls(for: .documentDirectory, in: .userDomainMask).first {
                        try? fileMgr.removeItem(at: docs.appendingPathComponent("darkirc_db", isDirectory: true))
                    }
                }
            case .nukeLocalDatabasesFailed:
                state.alert = .nukeLocalDatabasesFailed()
                return .none
            case .nukeLocalDatabasesSuccess:
                state.alert = .nukeLocalDatabasesSucceeded()
                state.synchronizerStopped = true
                // Re-open wallet from seed against fresh DBs (same as splash path).
                return initializeSDK(.existingWallet, shouldResetStack: false)
            case .path:
                return handleForegroundHangup(&state)
            case let .scenePhaseChanged(newPhase):
                defer { state.splash.phase = newPhase }
                switch newPhase {
                case .inactive:
                    // System prompts (Face ID, pasteboard, notifications) briefly
                    // flip to .inactive — keep syncing through those.
                    return .none
                case .active:
                    WalletSessionAuth.markForegrounded(now: date())
                    // A call defers the lock but must not clear the away timer, or answering
                    // after >10 min in background would leave the wallet unlocked after hangup.
                    if state.hasOngoingCall {
                        if !state.path.isEmpty && state.synchronizerStopped && !state.isWelcomeScreenShown {
                            state.synchronizerStopped = false
                            return initializeSDK(.existingWallet, shouldResetStack: false)
                        }
                        return .none
                    }
                    defer { state.splash.lastInactiveTime = nil }
                    if shouldResetToSplash(
                        state,
                        authLockEnabled: userStoredPreferences.areBiometricsEnabled() || SecurityPinStore.isPinSet(),
                        now: date()
                    ) {
                        applyWalletLock(&state)
                    } else if !state.path.isEmpty && state.synchronizerStopped && !state.isWelcomeScreenShown {
                        return initializeSDK(.existingWallet, shouldResetStack: false)
                    }
                    return .none
                case .background:
                    // During a call keep an earlier (pre-call) away time so the lock still
                    // applies after hangup; only stamp a fresh one if none is pending.
                    if !state.hasOngoingCall || state.splash.lastInactiveTime == nil {
                        state.splash.lastInactiveTime = date()
                    }
                    WalletSessionAuth.markBackgrounded(at: state.splash.lastInactiveTime ?? date())
                    state.synchronizerStopped = true
                    sdkSynchronizer.stop()
                    return .none
                @unknown default:
                    return .none
                }
            case .splash:
                return .none
            case let .receiveAddressResponse(receiveAddress):
                if let receiveAddress {
                    state.propagateDarkfiAddress(receiveAddress)
                }
                return .none
            }
        }
        .ifLet(\.$alert, action: \.alert)
        .forEach(\.path, action: \.path)

        splashDelegateReducer()
        onboardingReducer()
        homeDelegateReducer()
        walletReducer()
        transferReducer()
        settingsReducer()
    }

    public init() {}
}

extension AppReducer.Path.State: Equatable {}
extension AppReducer.Path.Action: Equatable {}

// MARK: - Initialize SDK
extension AppReducer {
    func initializeSDK(_ mode: WalletInitMode, shouldResetStack: Bool = true) -> Effect<Action> {
        do {
            if mode == .newWallet && !userStoredPreferences.isUserBackupComplete() {
                return .none
            }
            // Retrieve wallet
            let storedWallet = try walletStorage.exportWallet()
            // DarkFi: no checkpoint concept
            let birthday = storedWallet.birthday?.value() ?? 0
            // DarkFi wallet keys derive from the UTF-8 mnemonic phrase (not BIP-39 seed bytes).
            let seedBytes = try mnemonic.toSeed(storedWallet.seedPhrase.value())

            return .run { send in
                do {
                    // Prepare and start
                    try await sdkSynchronizer.prepareWith(seedBytes, birthday, mode)

                    // Get address. Do not write the plaintext address into Documents.
                    let address = try? await sdkSynchronizer.getAddress()
                    await send(.receiveAddressResponse(address))
                    try await sdkSynchronizer.start(false)
                    await send(.initializeSDKSuccess(shouldResetStack: shouldResetStack))
                } catch {
                    await send(.initializeSDKFailed(error.toDarkFiError()))
                }
            }
        } catch {
            return .send(.initializeSDKFailed(error.toDarkFiError()))
        }
    }
}

// MARK: - Splash delegate
private extension AppReducer {
    func splashDelegateReducer() -> Reduce<AppReducer.State, AppReducer.Action> {
        Reduce { state, action in
            switch action {
            case let .splash(.delegate(action)):
                switch action {
                case .handleNewUser:
                    state.splash.hasCompletedInitialRoute = true
                    state.path.append(.welcome(.init()))
                    return .none
                case .handleNeedsBackup:
                    state.splash.hasCompletedInitialRoute = true
                    state.path = StackState([
                        .recoveryPhraseDisplay(.init(flow: .onboarding))
                    ])
                    return .none
                case .initializeSDKAndLaunchWallet:
                    state.splash.hasCompletedInitialRoute = true
                    return initializeSDK(.existingWallet)
                }
            case .alert, .createWalletFailed, .createWalletSucceeded, .initializeSDKFailed, .initializeSDKSuccess,
                .deleteWalletFailed, .deleteWalletSuccess, .nukeLocalDatabasesFailed, .nukeLocalDatabasesSuccess,
                .path, .scenePhaseChanged, .splash, .receiveAddressResponse:
                return .none
            }
        }
    }
}

private extension AppReducer {
    func homeState(receiveAddress: DarkfiAddress?) -> Home.State {
        let selectedTab: Home.State.Tab =
            switch userStoredPreferences.defaultHomeTab() {
            case .wallet: .wallet
            case .chat: .chat
            }
        return Home.State(receiveAddress: receiveAddress, selectedTab: selectedTab)
    }
}

/// Biometrics or PIN lock after 10 minutes away. Preferences and the clock are read here, not on `State`.
func shouldResetToSplash(
    _ state: AppReducer.State,
    authLockEnabled: Bool,
    now: Date
) -> Bool {
    guard !state.path.isEmpty, !state.hasOngoingCall, authLockEnabled, state.splash.lastInactiveTime != nil else { return false }

    if let lastInactiveTime = state.splash.lastInactiveTime {
        let tenMinutesAgo = now.addingTimeInterval(-(10 * 60))
        if tenMinutesAgo < lastInactiveTime {
            return false
        }
    }

    return true
}

/// Clears the unlocked session and returns the stack to splash.
func applyWalletLock(_ state: inout AppReducer.State) {
    state.splash.lastAuthenticatedTime = nil
    state.splash.hasAttemptedAuthentication = false
    state.splash.isAuthenticating = false
    state.splash.requiresPinEntry = false
    state.splash.pinInput = ""
    state.splash.pinError = nil
    state.path = StackState()
    WalletSessionAuth.setAuthenticated(false)
}

extension AppReducer {
    /// Foreground `.path` tick: a hangup in the foreground must honor the away timer that a
    /// live call deferred, then restart sync when the wallet stays unlocked.
    func handleForegroundHangup(_ state: inout State) -> Effect<Action> {
        let live = state.hasOngoingCall
        let wasLive = state.callWasLive
        state.callWasLive = live
        if Self.lockIfCallEndedPastThreshold(
            state: &state,
            wasLive: wasLive,
            live: live,
            authLockEnabled: userStoredPreferences.areBiometricsEnabled() || SecurityPinStore.isPinSet(),
            now: date()
        ) {
            state.synchronizerStopped = true
            sdkSynchronizer.stop()
            return .none
        }
        if wasLive && !live && state.splash.phase == .active
            && !state.path.isEmpty && state.synchronizerStopped && !state.isWelcomeScreenShown {
            state.synchronizerStopped = false
            return initializeSDK(.existingWallet, shouldResetStack: false)
        }
        return .none
    }

    /// Foreground hangup: the away timer is not cleared while a call is live, so apply it
    /// the moment the call ends. Returns true when the wallet was locked.
    public static func lockIfCallEndedPastThreshold(
        state: inout State,
        wasLive: Bool,
        live: Bool,
        authLockEnabled: Bool,
        now: Date
    ) -> Bool {
        guard wasLive, !live else { return false }
        guard state.splash.phase == .active, !state.path.isEmpty, !state.isWelcomeScreenShown else { return false }
        guard shouldResetToSplash(state, authLockEnabled: authLockEnabled, now: now) else { return false }
        applyWalletLock(&state)
        return true
    }
}
