//
//  Welcome.swift
//  stealth
//
//  Created by Matthew Watt on 9/11/23.
//

import ComposableArchitecture
import ImportWarning

@Reducer
public struct Welcome {
    @ObservableState
    public struct State: Equatable {
        @Presents public var destination: Destination.State?
        /// True while AppReducer reads the chain tip and stores the new phrase.
        /// The first tip read waits for the Nym or Tor route, which can take a minute.
        public var isCreatingWallet = false

        public init() {}
    }

    public enum Action: Equatable {
        case createNewWalletTapped
        case delegate(Delegate)
        case destination(PresentationAction<Destination.Action>)
        case importExistingWalletTapped

        public enum Delegate: Equatable {
            case createNewWallet
            case importExistingWallet
        }
    }

    @Reducer
    public enum Destination {
        case importSeedWarningAlert(ImportWarning)
    }

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .createNewWalletTapped:
                // AppReducer creates the wallet and clears the flag if that fails.
                guard !state.isCreatingWallet else { return .none }
                state.isCreatingWallet = true
                return .send(.delegate(.createNewWallet))
            case .delegate:
                return .none
            case .destination:
                return .none
            case .importExistingWalletTapped:
                state.destination = .importSeedWarningAlert(.init())
                return .none
            }
        }
        .ifLet(\.$destination, action: \.destination)

        importWarningDelegateReducer()
    }

    public init() {}
}

extension Welcome.Destination.State: Equatable {}
extension Welcome.Destination.Action: Equatable {}

// MARK: - Import warning delegate
extension Welcome {
    func importWarningDelegateReducer() -> Reduce<Welcome.State, Welcome.Action> {
        Reduce { state, action in
            switch action {
            case let .destination(.presented(.importSeedWarningAlert(.delegate(delegateAction)))):
                switch delegateAction {
                case .goToImport:
                    state.destination = nil
                    return .send(.delegate(.importExistingWallet))
                }
            case .createNewWalletTapped,
                .delegate,
                .destination,
                .importExistingWalletTapped:
                return .none
            }
        }
    }
}
