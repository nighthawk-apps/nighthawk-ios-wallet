//
//  Home+Transfer.swift
//
//
//  Created by Matthew Watt on 9/14/23.
//

import ComposableArchitecture
import Utils

extension Home {
    @ReducerBuilder<State, Action>
    func transferReducer() -> some ReducerOf<Home> {
        receiveDelegateReducer()
        daoHubDelegateReducer()
    }

    private func daoHubDelegateReducer() -> Reduce<Home.State, Home.Action> {
        Reduce { state, action in
            switch action {
            case .transfer(.delegate(.openDaoHub)):
                state.selectedTab = .daoHub
                return .send(.daoHub(.onAppear))
            case .alert,
                .autoRetryCompleted,
                .binding,
                .cancelSynchronizerUpdates,
                .cantStartSync,
                .chat,
                .delegate,
                .destination,
                .fetchLatestFiatPrice,
                .daoHub,
                .latestFiatResponse,
                .listenForSynchronizerUpdates,
                .onAppear,
                .rescanDone,
                .settings,
                .synchronizerStateChanged,
                .tabSelected,
                .transfer,
                .updateWalletEvents,
                .tokenBalancesLoaded,
                .receiveAddressLoaded,
                .receiveAddressGenerated,
                .receiveAddressGenerationFailed,
                .wallet:
                return .none
            }
        }
    }

    private func receiveDelegateReducer() -> Reduce<Home.State, Home.Action> {
        Reduce { state, action in
            switch action {
            case let .transfer(.destination(.presented(.receive(.newAddressGenerated(address))))):
                let darkfiAddress = DarkfiAddress(stringEncoded: address)
                state.$walletInfo.withLock { $0.receiveAddress = darkfiAddress }
                state.chat.receiveAddress = address
                return .none
            case .transfer(.destination(.dismiss)):
                // Generation is owned by Home. If the sheet closed mid-derive,
                // wait for the pin instead of reloading the previous primary.
                if state.isGeneratingReceiveAddress {
                    state.pendingReceiveAddressReload = true
                    return .none
                }
                return .run { send in
                    let address = try? await sdkSynchronizer.getAddress()
                    await send(.receiveAddressLoaded(address))
                }
            case let .transfer(.destination(.presented(.receive(.delegate(delegateAction))))):
                switch delegateAction {
                case .generateNewAddress:
                    guard !state.isGeneratingReceiveAddress else { return .none }
                    state.isGeneratingReceiveAddress = true
                    return .run { send in
                        do {
                            let newAddr = try await sdkSynchronizer.generateNewAddress()
                            let trimmed = newAddr.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else {
                                await send(.receiveAddressGenerationFailed)
                                return
                            }
                            await send(.receiveAddressGenerated(trimmed))
                        } catch {
                            await send(.receiveAddressGenerationFailed)
                        }
                    }
                    .cancellable(id: CancelId.receiveAddressGeneration, cancelInFlight: true)
                case .showAddresses:
                    guard !state.isGeneratingReceiveAddress else { return .none }
                    state.transfer.destination = nil
                    return .run { send in
                        // Slight delay to allow previous sheet to dismiss before presenting
                        try await clock.sleep(for: .seconds(0.005))
                        let address = try? await sdkSynchronizer.getAddress()
                        await send(.receiveAddressLoaded(address))
                        await send(.wallet(.viewAddressesTapped))
                    }
                }
            case .alert,
                .autoRetryCompleted,
                .binding,
                .cancelSynchronizerUpdates,
                .cantStartSync,
                .chat,
                .delegate,
                .destination,
                .fetchLatestFiatPrice,
                .daoHub,
                .latestFiatResponse,
                .listenForSynchronizerUpdates,
                .onAppear,
                .rescanDone,
                .settings,
                .synchronizerStateChanged,
                .tabSelected,
                .transfer,
                .updateWalletEvents,
                .tokenBalancesLoaded,
                .receiveAddressLoaded,
                .receiveAddressGenerated,
                .receiveAddressGenerationFailed,
                .wallet:
                return .none
            }
        }
    }
}
