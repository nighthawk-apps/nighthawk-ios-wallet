//
//  App+Onboarding.swift
//
//
//  Created by Matthew Watt on 9/12/23.
//

import ComposableArchitecture
import SDKSynchronizer
import Utils
import Models

extension AppReducer {
    @ReducerBuilder<State, Action>
    func onboardingReducer() -> some ReducerOf<Self> {
        welcomeDelegateReducer()
        importWalletDelegateReducer()
        importWalletSuccessDelegateReducer()
        migrateDelegateReducer()
        walletCreatedDelegateReducer()
        recoveryPhraseDisplayDelegateReducer()
    }

    func welcomeDelegateReducer() -> Reduce<AppReducer.State, AppReducer.Action> {
        Reduce { state, action in
            switch action {
            case .path(.element(id: _, action: .welcome(.createNewWalletTapped))):
                return createNewWallet()
            case let .path(.element(id: _, action: .welcome(.delegate(delegateAction)))):
                switch delegateAction {
                case .createNewWallet:
                    return createNewWallet()
                case .importExistingWallet:
                    state.path.append(.importWallet(.init()))
                    return .none
                }
            case .alert, .createWalletFailed, .createWalletSucceeded, .initializeSDKFailed, .initializeSDKSuccess,
                .deleteWalletFailed, .deleteWalletSuccess, .nukeLocalDatabasesFailed, .nukeLocalDatabasesSuccess,
                .path, .scenePhaseChanged, .splash, .receiveAddressResponse:
                return .none
            }
        }
    }

    func createNewWallet() -> Effect<AppReducer.Action> {
        let mnemonic = mnemonic
        let walletStorage = walletStorage
        let userStoredPreferences = userStoredPreferences
        return .run { send in
            do {
                // Tip is read before the phrase is stored. Birthday 0 is only
                // valid when the chain is still below 1,000. A failed tip read
                // must not save a wallet that would later scan from genesis.
                let tip = try WalletHandleManager.lightwalletChainTip()
                let birthday = WalletHandleManager.checkpointBirthday(tip)
                let newRandomPhrase = try mnemonic.randomMnemonic()
                walletStorage.deleteWallet()
                try walletStorage.importWallet(newRandomPhrase, birthday, .english)
                // Backup stays incomplete until RecoveryPhraseDisplay continue.
                userStoredPreferences.setIsUserBackupComplete(false)
                await send(.createWalletSucceeded)
            } catch {
                await send(.createWalletFailed(error.toDarkFiError()))
            }
        }
    }

    func importWalletDelegateReducer() -> Reduce<AppReducer.State, AppReducer.Action> {
        Reduce { state, action in
            switch action {
            case let .path(.element(id: _, action: .importWallet(.delegate(delegateAction)))):
                switch delegateAction {
                case .showImportSuccess:
                    state.path.append(.importWalletSuccess(.init()))
                    return .none
                }
            case .alert, .createWalletFailed, .createWalletSucceeded, .initializeSDKFailed, .initializeSDKSuccess,
                .deleteWalletFailed, .deleteWalletSuccess, .nukeLocalDatabasesFailed, .nukeLocalDatabasesSuccess,
                .path, .scenePhaseChanged, .splash, .receiveAddressResponse:
                return .none
            }
        }
    }

    func importWalletSuccessDelegateReducer() -> Reduce<AppReducer.State, AppReducer.Action> {
        Reduce { _, action in
            switch action {
            case let .path(.element(id: _, action: .importWalletSuccess(.delegate(delegateAction)))):
                switch delegateAction {
                case .initializeSDKAndLaunchWallet:
                    return initializeSDK(.restoreWallet)
                }
            case .alert, .createWalletFailed, .createWalletSucceeded, .initializeSDKFailed, .initializeSDKSuccess,
                .deleteWalletFailed, .deleteWalletSuccess, .nukeLocalDatabasesFailed, .nukeLocalDatabasesSuccess,
                .path, .scenePhaseChanged, .splash, .receiveAddressResponse:
                return .none
            }
        }
    }

    func migrateDelegateReducer() -> Reduce<AppReducer.State, AppReducer.Action> {
        Reduce { state, action in
            switch action {
            case let .path(.element(id: _, action: .migrate(.delegate(delegateAction)))):
                switch delegateAction {
                case .initializeSDKAndLaunchWallet:
                    return initializeSDK(.existingWallet)
                case .importManually:
                    state.path = StackState([.welcome(.init())])
                    return .none
                }
            case .alert, .createWalletFailed, .createWalletSucceeded, .initializeSDKFailed, .initializeSDKSuccess,
                .deleteWalletFailed, .deleteWalletSuccess, .nukeLocalDatabasesFailed, .nukeLocalDatabasesSuccess,
                .path, .scenePhaseChanged, .splash, .receiveAddressResponse:
                return .none
            }
        }
    }

    func walletCreatedDelegateReducer() -> Reduce<AppReducer.State, AppReducer.Action> {
        Reduce { state, action in
            switch action {
            case let .path(.element(id: _, action: .walletCreated(.delegate(delegateAction)))):
                switch delegateAction {
                case .backupSeedPhrase:
                    state.path.append(.recoveryPhraseDisplay(.init(flow: .onboarding)))
                    return .none
                case .initializeSDKAndLaunchWallet:
                    return initializeSDK(.newWallet)
                }
            case .alert, .createWalletFailed, .createWalletSucceeded, .initializeSDKFailed, .initializeSDKSuccess,
                .deleteWalletFailed, .deleteWalletSuccess, .nukeLocalDatabasesFailed, .nukeLocalDatabasesSuccess,
                .path, .scenePhaseChanged, .splash, .receiveAddressResponse:
                return .none
            }
        }
    }

    func recoveryPhraseDisplayDelegateReducer() -> Reduce<AppReducer.State, AppReducer.Action> {
        Reduce { _, action in
            switch action {
            case let .path(.element(id: _, action: .recoveryPhraseDisplay(.delegate(delegateAction)))):
                switch delegateAction {
                case .initializeSDKAndLaunchWallet:
                    return initializeSDK(.newWallet)
                }
            case .alert, .createWalletFailed, .createWalletSucceeded, .initializeSDKFailed, .initializeSDKSuccess,
                .deleteWalletFailed, .deleteWalletSuccess, .nukeLocalDatabasesFailed, .nukeLocalDatabasesSuccess,
                .path, .scenePhaseChanged, .splash, .receiveAddressResponse:
                return .none
            }
        }
    }
}
