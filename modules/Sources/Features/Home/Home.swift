//
//  Home.swift
//  stealth
//
//  Created by Matthew Watt on 5/5/23.
//

import Addresses
import ComposableArchitecture
import DataManager
import DiskSpaceChecker
import FiatPriceClient
import FileManager
import Foundation
import Models
import ProcessInfoClient
import SDKSynchronizer
import SubsonicClient
import UIKit
import UserPreferencesStorage
import Utils

@Reducer
public struct Home {
    enum CancelId { case timer, autoRetry, rescan, receiveAddressGeneration }

    @ObservableState
    public struct State: Equatable {
        public enum Tab: Equatable, Hashable {
            case chat
            case wallet
            case dex
            case daoHub
            case settings
        }

        @CasePathable
        public enum Toast {
            case expectingFunds
        }

        public struct WalletInfo: Equatable {
            public var requiredTransactionConfirmations = 0
            public var latestMinedHeight: BlockHeight?
            public var latestFiatPrice: Double?
            public var balance: DrkAmount = .init()
            public var totalBalance: DrkAmount = .init()
            public var expectingAmount: DrkAmount = .zero
            public var synchronizerState: SynchronizerState = .zero
            public var synchronizerStatusSnapshot: SyncStatusSnapshot = .default
            public var receiveAddress: DarkfiAddress?
            public var walletEvents: IdentifiedArrayOf<WalletEvent>
            public var tokenBalances: [TokenBalanceInfo] = []

            public init(
                receiveAddress: DarkfiAddress? = nil,
                walletEvents: IdentifiedArrayOf<WalletEvent> = IdentifiedArrayOf<WalletEvent>(),
                tokenBalances: [TokenBalanceInfo] = []
            ) {
                self.receiveAddress = receiveAddress
                self.walletEvents = walletEvents
                self.tokenBalances = tokenBalances
            }
        }

        @Presents public var alert: AlertState<Action.Alert>?
        /// The failed send that `alert` is about.
        var failedSendInAlert: WalletEvent.ID?
        @Presents public var destination: Destination.State?
        public var selectedTab = Tab.chat
        public var toast: Toast?

        /// Set while Send is open for a private chat: who gets a receipt or payment notice, and for which address.
        var chatPayment: ChatPayment?
        struct ChatPayment: Equatable {
            let address: String
            let contactLabel: String
            let supportsWalletFrames: Bool
        }

        public var synchronizerFailedToStart = false
        public var isAutoRetryingConnection = false
        /// Home-owned New Address work. Survives Receive sheet dismissal.
        var isGeneratingReceiveAddress = false
        var pendingReceiveAddressReload = false
        public var synchronizerFailed: Bool {
            synchronizerFailedToStart || walletInfo.synchronizerStatusSnapshot.isSyncFailed
        }

        public var preferredCurrency: NighthawkSetting.FiatCurrency = .off

        public var tokenName: String {
            return "DRK"
        }

        // Shared state
        @Shared public var walletInfo: WalletInfo

        // Tab states
        public var wallet: Wallet.State = .init()
        public var transfer: Transfer.State = .init()
        public var chat: Chat.State = .init()
        public var daoHub: DaoHub.State = .init()
        public var settings: NighthawkSettings.State = .init()

        public init(receiveAddress: DarkfiAddress?, selectedTab: Tab = .chat) {
            self.selectedTab = selectedTab
            self._walletInfo = Shared(wrappedValue: WalletInfo(), .walletInfo)
            let events = loadCachedEvents()
            let walletInfo = WalletInfo(receiveAddress: receiveAddress, walletEvents: events)
            self.$walletInfo.withLock { $0 = walletInfo }
        }

        func loadCachedEvents() -> IdentifiedArrayOf<WalletEvent> {
            if let cacheUrl = URL.latestEventsCache(for: DarkfiNetwork.activeLabel),
               let cachedData = ChatEncryptedFileStore.load(encryptedURL: cacheUrl),
               let events = try? JSONDecoder().decode([WalletEvent].self, from: cachedData) {
                return IdentifiedArray(uniqueElements: events)
            }

            return []
        }
    }

    public enum Action: BindableAction, Equatable {
        case alert(PresentationAction<Alert>)
        case autoRetryCompleted
        case binding(BindingAction<State>)
        case cancelSynchronizerUpdates
        case cantStartSync(DarkfiError)
        case delegate(Delegate)
        case destination(PresentationAction<Destination.Action>)
        case fetchLatestFiatPrice
        case latestFiatResponse(Double?)
        case listenForSynchronizerUpdates
        case onAppear
        case rescanDone(DarkfiError? = nil)
        case chat(Chat.Action)
        case daoHub(DaoHub.Action)
        case settings(NighthawkSettings.Action)
        case synchronizerStateChanged(SynchronizerState)
        case tabSelected(State.Tab)
        case transfer(Transfer.Action)
        case updateWalletEvents([WalletEvent])
        case tokenBalancesLoaded([TokenBalanceInfo])
        case receiveAddressLoaded(DarkfiAddress?)
        case receiveAddressGenerated(String)
        case receiveAddressGenerationFailed
        case wallet(Wallet.Action)

        public enum Alert: Equatable {}

        @CasePathable
        public enum Delegate: Equatable {
            case setLatestFiatPrice(Double?)
            case receiveAddressResponse(DarkfiAddress?)
            case openDaoHub
            case openChatSettings
        }
    }

    @Reducer
    public enum Destination {
        case addresses(Addresses)
    }

    @Dependency(\.continuousClock) var clock
    @Dependency(\.dataManager) var dataManager
    @Dependency(\.diskSpaceChecker) var diskSpaceChecker
    @Dependency(\.fiatPriceClient) var fiatPriceClient
    @Dependency(\.fileManager) var fileManager
    @Dependency(\.mainQueue) var mainQueue
    @Dependency(\.processInfo) var processInfo
    @Dependency(\.userStoredPreferences) var userStoredPreferences
    @Dependency(\.sdkSynchronizer) var sdkSynchronizer

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Scope(state: \.wallet, action: \.wallet) { Wallet() }
        Scope(state: \.transfer, action: \.transfer) { Transfer() }
        Scope(state: \.chat, action: \.chat) { Chat() }
        Scope(state: \.daoHub, action: \.daoHub) { DaoHub() }
        Scope(state: \.settings, action: \.settings) { NighthawkSettings() }

        Reduce { state, action in
            switch action {
            case .alert(.dismiss):
                return handleAlertDismissed(state: &state)
            case .autoRetryCompleted:
                state.isAutoRetryingConnection = false
                return .none
            case .cancelSynchronizerUpdates:
                return .cancel(id: CancelId.timer)
            case let .cantStartSync(error):
                state.alert = .cantStartSync(error)
                return .none
            case .fetchLatestFiatPrice:
                return handleFetchLatestFiatPrice(state: &state)
            case let .latestFiatResponse(price):
                state.$walletInfo.withLock { $0.latestFiatPrice = price }
                return .none
            case .onAppear:
                return handleOnAppear(state: &state)
            case let .rescanDone(error):
                return handleRescanDone(error, state: &state)
            case .listenForSynchronizerUpdates:
                return handleListenForSynchronizerUpdates(state: &state)
            case let .synchronizerStateChanged(latestState):
                return handleSynchronizerStateChanged(latestState, state: &state)
            case let .tokenBalancesLoaded(tokens):
                state.$walletInfo.withLock { $0.tokenBalances = tokens }
                return .none
            case let .receiveAddressLoaded(receiveAddress):
                // `getAddress()` returns the pinned New Address when one exists.
                // Apply that source of truth even if Home never observed
                // `.newAddressGenerated` (Receive dismissed while generation ran).
                if let loaded = Self.normalizedReceiveAddress(receiveAddress) {
                    state.$walletInfo.withLock { $0.receiveAddress = loaded }
                    state.chat.receiveAddress = loaded.stringEncoded
                    return .send(.delegate(.receiveAddressResponse(loaded)))
                }
                if let current = Self.normalizedReceiveAddress(state.walletInfo.receiveAddress) {
                    state.chat.receiveAddress = current.stringEncoded
                    return .send(.delegate(.receiveAddressResponse(current)))
                }
                return .send(.delegate(.receiveAddressResponse(receiveAddress)))
            case let .receiveAddressGenerated(address):
                return handleReceiveAddressGenerated(address, state: &state)
            case .receiveAddressGenerationFailed:
                return handleReceiveAddressGenerationFailed(state: &state)
            case let .tabSelected(tab):
                state.selectedTab = tab
                return tab == .daoHub ? .send(.daoHub(.onAppear)) : .none
            case let .updateWalletEvents(walletEvents):
                return handleUpdateWalletEvents(walletEvents, state: &state)
            case .alert, .binding, .chat, .delegate, .destination, .daoHub, .settings, .transfer, .wallet:
                return .none
            }
        }
        .ifLet(\.$destination, action: \.destination)

        transferReducer()
        walletReducer()
        chatReducer()
        nighthawkSettingsReducer()
    }

    public init() {}
}

extension Home.Destination.State: Equatable {}
extension Home.Destination.Action: Equatable {}

// MARK: - Core action handlers
private extension Home {
    static func normalizedReceiveAddress(_ address: DarkfiAddress?) -> DarkfiAddress? {
        guard let address else { return nil }
        let trimmed = address.stringEncoded.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return trimmed == address.stringEncoded ? address : DarkfiAddress(stringEncoded: trimmed)
    }

    func handleReceiveAddressGenerated(_ address: String, state: inout State) -> Effect<Action> {
        state.isGeneratingReceiveAddress = false
        let darkfiAddress = DarkfiAddress(stringEncoded: address)
        state.$walletInfo.withLock { $0.receiveAddress = darkfiAddress }
        state.chat.receiveAddress = address
        var effects: [Effect<Action>] = [
            .send(.delegate(.receiveAddressResponse(darkfiAddress)))
        ]
        if state.transfer.destination?.is(\.receive) == true {
            effects.append(
                .send(.transfer(.destination(.presented(.receive(.newAddressGenerated(address))))))
            )
        }
        if state.pendingReceiveAddressReload {
            state.pendingReceiveAddressReload = false
            effects.append(.send(.receiveAddressLoaded(darkfiAddress)))
        }
        return .merge(effects)
    }

    func handleReceiveAddressGenerationFailed(state: inout State) -> Effect<Action> {
        state.isGeneratingReceiveAddress = false
        let shouldReload = state.pendingReceiveAddressReload
        state.pendingReceiveAddressReload = false
        var effects: [Effect<Action>] = []
        if state.transfer.destination?.is(\.receive) == true {
            effects.append(.send(.transfer(.destination(.presented(.receive(.generateAddressFailed))))))
        }
        if shouldReload {
            effects.append(
                .run { send in
                    let address = try? await sdkSynchronizer.getAddress()
                    await send(.receiveAddressLoaded(address))
                }
            )
        }
        return effects.isEmpty ? .none : .merge(effects)
    }

    func handleFetchLatestFiatPrice(state: inout State) -> Effect<Action> {
        state.preferredCurrency = userStoredPreferences.fiatCurrency()
        guard state.preferredCurrency != .off else { return .none }
        return .run { [preferredCurrency = state.preferredCurrency] send in
            let price = try? await fiatPriceClient.getDrkPrice(preferredCurrency)
            await send(.latestFiatResponse(price))
            await send(.delegate(.setLatestFiatPrice(price)))
        }
    }

    func handleOnAppear(state: inout State) -> Effect<Action> {
        state.preferredCurrency = userStoredPreferences.fiatCurrency()
        state.wallet.isFirstSync = userStoredPreferences.isFirstSync()
        state.wallet.preferredCurrency = state.preferredCurrency
        state.wallet.showScanButton = !processInfo.isiOSAppOnMac()
        state.$walletInfo.withLock { $0.requiredTransactionConfirmations = 11 }
        UIApplication.shared.isIdleTimerDisabled = userStoredPreferences.screenMode() == .keepOn
        return .concatenate(
            .send(.fetchLatestFiatPrice),
            .send(.listenForSynchronizerUpdates),
            // Eagerly fetch address & token balances — available before sync completes
            .run { send in
                let address = try? await sdkSynchronizer.getAddress()
                await send(.receiveAddressLoaded(address))
                if let tokens = try? await sdkSynchronizer.listTokenBalances() {
                    await send(.tokenBalancesLoaded(tokens))
                }
            }
        )
    }

    func handleRescanDone(_ error: DarkfiError?, state: inout State) -> Effect<Action> {
        if let error {
            state.alert = .rescanFailed(error.toDarkFiError())
            return .none
        }
        userStoredPreferences.setIsFirstSync(true)
        if let eventsCache = URL.latestEventsCache(for: DarkfiNetwork.activeLabel) {
            ChatEncryptedFileStore.remove(encryptedURL: eventsCache)
        }
        return .run { send in
            do {
                try await sdkSynchronizer.start(false)
                await send(.cancelSynchronizerUpdates)
                await send(.listenForSynchronizerUpdates)
            } catch {
                await send(.cantStartSync(error.toDarkFiError()))
            }
        }
    }

    func handleListenForSynchronizerUpdates(state: inout State) -> Effect<Action> {
        guard diskSpaceChecker.hasEnoughFreeSpaceForSync() else {
            state.alert = .notEnoughFreeDiskSpace()
            return .none
        }
        return .publisher {
            sdkSynchronizer.stateStream()
                .throttle(for: .seconds(0.2), scheduler: mainQueue, latest: true)
                .map(Home.Action.synchronizerStateChanged)
        }
        .cancellable(id: CancelId.timer, cancelInFlight: true)
    }

    private func shouldApplySynchronizerState(
        _ latestState: SynchronizerState,
        snapshot: SyncStatusSnapshot,
        state: State
    ) -> Bool {
        if snapshot != state.walletInfo.synchronizerStatusSnapshot {
            return true
        }
        if latestState.confirmedBalance != state.walletInfo.balance
            || latestState.latestBlockHeight != state.walletInfo.latestMinedHeight
            || latestState.scannedHeight != state.walletInfo.synchronizerState.scannedHeight
            || latestState.omrOverflowHeight != state.walletInfo.synchronizerState.omrOverflowHeight
            || latestState.clueKeyStatus != state.walletInfo.synchronizerState.clueKeyStatus {
            return true
        }
        return latestState.fallbackReason != state.walletInfo.synchronizerState.fallbackReason
            || latestState.fallbackUserMessage != state.walletInfo.synchronizerState.fallbackUserMessage
    }

    func handleSynchronizerStateChanged(
        _ latestState: SynchronizerState,
        state: inout State
    ) -> Effect<Action> {
        let snapshot = SyncStatusSnapshot.snapshotFor(state: latestState)
        // SyncStatusSnapshot omits balance/height/fallback — still refresh when those move
        // while status stays `.upToDate`.
        guard shouldApplySynchronizerState(latestState, snapshot: snapshot, state: state) else {
            return .none
        }

        let previousScannedHeight = state.walletInfo.synchronizerState.scannedHeight
        let balance = latestState.confirmedBalance
        var showExpectingToast = false
        state.$walletInfo.withLock { info in
            info.synchronizerState = latestState
            info.synchronizerStatusSnapshot = snapshot
            info.balance = balance
            info.totalBalance = balance
            if latestState.syncStatus == .upToDate {
                info.latestMinedHeight = latestState.latestBlockHeight
                let availableBalance = info.balance
                let pendingDiff = info.totalBalance - availableBalance
                if info.totalBalance != availableBalance && pendingDiff != info.expectingAmount {
                    info.expectingAmount = pendingDiff
                    showExpectingToast = true
                }
            }
        }
        var cancelAutoRetry = false
        if latestState.syncStatus == .upToDate {
            userStoredPreferences.setIsFirstSync(false)
            if latestState.lightwalletdConnected {
                state.isAutoRetryingConnection = false
                cancelAutoRetry = true
            }
        }
        if showExpectingToast {
            state.toast = .expectingFunds
        }
        state.chat.lightStatusMessage = latestState.lightStatusMessage
        if latestState.latestBlockHeight > 0 {
            state.chat.chainTip = Int(latestState.latestBlockHeight)
        }

        // Address must land in walletInfo before history will load.
        // Refresh it whenever it is missing or the chain is up to date.
        let loadHistory = latestState.syncStatus == .upToDate
        let needsRefresh = state.walletInfo.receiveAddress == nil || loadHistory
        let refreshEffect: Effect<Action> = needsRefresh
            ? .run { send in
                let address = try? await sdkSynchronizer.getAddress()
                await send(.receiveAddressLoaded(address))
                guard loadHistory else { return }
                if let tokens = try? await sdkSynchronizer.listTokenBalances() {
                    await send(.tokenBalancesLoaded(tokens))
                }
                if let overviews = try? await sdkSynchronizer.getAllTransactions() {
                    let events = overviews.map { overview in
                        WalletEvent(transaction: TransactionState(from: overview))
                    }
                    await send(.updateWalletEvents(events))
                }
            }
            : .none
        let isReorg = latestState.fallbackReason.caseInsensitiveCompare("Reorg") == .orderedSame
        let shouldRefreshNotices = !state.chat.paymentNoticeMessagesToRefresh(includeTerminal: isReorg).isEmpty
            && (latestState.scannedHeight != previousScannedHeight || latestState.syncStatus == .upToDate || isReorg)
        var effects: [Effect<Action>] = []
        if cancelAutoRetry {
            effects.append(.cancel(id: CancelId.autoRetry))
        }
        if needsRefresh {
            effects.append(refreshEffect)
        }
        if shouldRefreshNotices {
            effects.append(.send(.chat(.refreshPaymentNotices(includeTerminal: isReorg))))
        }
        return effects.isEmpty ? .none : .merge(effects)
    }

    func handleUpdateWalletEvents(
        _ walletEvents: [WalletEvent],
        state: inout State
    ) -> Effect<Action> {
        let chainTip = sdkSynchronizer.latestState().latestBlockHeight + 1
        // Cache two latest events
        let previousIds = Set(state.walletInfo.walletEvents.map(\.id))
        let events = IdentifiedArrayOf(uniqueElements: walletEvents.sortedEvents(with: chainTip))
        if let cache = URL.latestEventsCache(for: DarkfiNetwork.activeLabel) {
            let latest = IdentifiedArray(events.prefix(2)).elements
            if let data = try? JSONEncoder().encode(latest) {
                ChatEncryptedFileStore.saveAsync(data, encryptedURL: cache)
            }
        }
        state.$walletInfo.withLock { $0.walletEvents = IdentifiedArrayOf(uniqueElements: events) }
        state.chat.chainTip = Int(chainTip)
        let now = Date().timeIntervalSince1970
        let freshReceives = events.filter { event in
            guard !previousIds.contains(event.id) else { return false }
            switch event.transaction.status {
            case .received, .receiving:
                break
            case .paid, .failed, .sending:
                return false
            }
            guard let timestamp = event.timestamp else { return false }
            let age = now - timestamp
            return age >= 0 && age <= 180
        }
        if freshReceives.count == 1 {
            NighthawkSounds.play(.receive)
        }
        showNextFailedSend(state: &state)
        return .none
    }
}

// MARK: - Shared state
extension SharedKey where Self == InMemoryKey<Home.State.WalletInfo> {
    public static var walletInfo: Self {
        inMemory(String(describing: Home.State.WalletInfo.self))
    }
}
