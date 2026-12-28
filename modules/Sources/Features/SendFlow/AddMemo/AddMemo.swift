//
//  AddMemo.swift
//
//
//  Created by Matthew Watt on 7/22/23.
//

import ComposableArchitecture
import SDKSynchronizer
import SwiftUI
import Utils

@Reducer
public struct AddMemo {
    @ObservableState
    public struct State: Equatable {
        public var memo = ""
        public var isIncludeReplyToChecked = false
        public var receiveAddress: DarkfiAddress?
        public var hasEnteredMemo: Bool { !memo.isEmpty }
        public var canIncludeReplyTo: Bool {
            guard let replyTo else { return false }
            return hasEnteredMemo && "\(memo)\(replyTo)".utf8.count <= Memo.maxBytes
        }
        /// The memo that goes on chain.
        var fullMemo: String {
            isIncludeReplyToChecked ? memo + (replyTo ?? "") : memo
        }
        private var replyTo: String? {
            receiveAddress.map { "\nReply to: \($0.stringEncoded)" }
        }

        public init(receiveAddress: DarkfiAddress?) {
            self.receiveAddress = receiveAddress
        }

        /// Show `memo` for editing, with the reply address as the checkbox and not as text.
        mutating func restore(memo: String) {
            if let replyTo, memo.hasSuffix(replyTo) {
                self.memo = String(memo.dropLast(replyTo.count))
                isIncludeReplyToChecked = true
            } else {
                self.memo = Memo.fitting(memo)
            }
        }
    }

    public enum Action: BindableAction, Equatable {
        case backButtonTapped
        case binding(BindingAction<State>)
        case continueOrSkipTapped
        case delegate(Delegate)

        public enum Delegate: Equatable {
            case goBack
            case nextScreen
        }
    }

    @Dependency(\.sdkSynchronizer) var sdkSynchronizer

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .backButtonTapped:
                return .send(.delegate(.goBack))
            case .binding(\.memo):
                state.memo = Memo.fitting(state.memo)
                // No room left for the address: show that it is not sent.
                if !state.canIncludeReplyTo { state.isIncludeReplyToChecked = false }
                return .none
            case .binding:
                return .none
            case .continueOrSkipTapped:
                return .send(.delegate(.nextScreen))
            case .delegate:
                return .none
            }
        }
    }

    public init() {}
}
