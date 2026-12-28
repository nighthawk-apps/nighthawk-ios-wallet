//
//  SendFailed.swift
//
//
//  Created by Matthew Watt on 8/2/23.
//

import ComposableArchitecture
import Models

@Reducer
public struct SendFailed {
    @ObservableState
    public struct State: Equatable {
        public var errorMessage: String?

        public var mayStillLand: Bool { SendOutcome.mayStillLand(errorMessage) }

        public init(errorMessage: String? = nil) {
            self.errorMessage = errorMessage
        }
    }

    public enum Action: Equatable {
        case backButtonTapped
        case cancelTapped
        case delegate(Delegate)
        case tryAgainTapped

        public enum Delegate: Equatable {
            case cancelTransaction
        }
    }

    public init() {}

    @Dependency(\.dismiss) var dismiss

    public var body: some ReducerOf<Self> {
        Reduce { _, action in
            switch action {
            case .backButtonTapped, .tryAgainTapped:
                return .run { _ in await self.dismiss() }
            case .cancelTapped:
                return .send(.delegate(.cancelTransaction))
            case .delegate:
                return .none
            }
        }
    }
}
