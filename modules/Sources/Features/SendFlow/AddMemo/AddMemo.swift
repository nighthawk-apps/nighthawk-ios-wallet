//
//  AddMemo.swift
//
//
//  Created by Matthew Watt on 7/22/23.
//

import ComposableArchitecture
import Generated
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
        /// Current-language reply-to line, plus every other shipped translation
        /// so a memo saved under another locale still restores.
        static func replyToSuffixes(for address: String) -> [String] {
            ReplyToMemo.suffixes(for: address)
        }

        private var replyTo: String? {
            receiveAddress.map { ReplyToMemo.suffix(for: $0.stringEncoded) }
        }

        public init(receiveAddress: DarkfiAddress?) {
            self.receiveAddress = receiveAddress
        }

        /// Show `memo` for editing, with the reply address as the checkbox and not as text.
        mutating func restore(memo: String) {
            if let address = receiveAddress?.stringEncoded,
               let suffix = Self.replyToSuffixes(for: address).first(where: { memo.hasSuffix($0) }) {
                self.memo = String(memo.dropLast(suffix.count))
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
