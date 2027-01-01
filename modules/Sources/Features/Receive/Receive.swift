//
//  Receive.swift
//  stealth
//
//  DarkFi: Single privacy address only.
//  DarkFi has one receive address.
//  with ability to generate more derived addresses.
//

import ComposableArchitecture
import Generated
import Pasteboard
import Utils

@Reducer
public struct Receive {
    @ObservableState
    public struct State: Equatable {
        @CasePathable
        public enum Toast {
            case copiedToClipboard
            case newAddressGenerated
            case generateFailed
            case lookaheadLimitReached
        }

        public var toast: Toast?

        public var receiveAddress: DarkfiAddress?
        var showCloseButton: Bool
        /// Newly generated address (shown below primary)
        public var generatedAddress: String?
        public var isGenerating: Bool = false

        /// DarkFi privacy address — the ONLY address type.
        public var privacyAddress: String {
            receiveAddress?.stringEncoded ?? "-"
        }

        public init(receiveAddress: DarkfiAddress?, showCloseButton: Bool = false) {
            self.receiveAddress = receiveAddress
            self.showCloseButton = showCloseButton
        }
    }

    @CasePathable
    public enum Action: BindableAction, Equatable {
        case binding(BindingAction<State>)
        case closeButtonTapped
        case copyAddressTapped
        case delegate(Delegate)
        case generateNewAddressTapped
        case newAddressGenerated(String)
        case generateAddressFailed
        case showLookaheadLimit
        case showQrCodeTapped

        @CasePathable
        public enum Delegate: Equatable {
            case generateNewAddress
            case showAddresses
        }
    }

    @Dependency(\.dismiss) var dismiss
    @Dependency(\.pasteboard) var pasteboard

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .binding:
                return .none
            case .delegate:
                return .none
            case .closeButtonTapped:
                guard !state.isGenerating else { return .none }
                return .run { _ in await self.dismiss() }
            case .copyAddressTapped:
                guard !state.isGenerating else { return .none }
                let address = state.generatedAddress ?? state.privacyAddress
                pasteboard.setString(address.redacted)
                state.toast = .copiedToClipboard
                return .none
            case .generateNewAddressTapped:
                guard !state.isGenerating else { return .none }
                state.isGenerating = true
                // Home owns the derive so dismissing this sheet cannot cancel
                // the pin or drop `.newAddressGenerated` before walletInfo updates.
                return .send(.delegate(.generateNewAddress))
            case let .newAddressGenerated(address):
                state.isGenerating = false
                state.generatedAddress = address
                state.receiveAddress = DarkfiAddress(stringEncoded: address)
                state.toast = .newAddressGenerated
                return .none
            case .generateAddressFailed:
                state.isGenerating = false
                state.toast = .generateFailed
                return .none
            case .showLookaheadLimit:
                state.toast = .lookaheadLimitReached
                return .none
            case .showQrCodeTapped:
                guard !state.isGenerating else { return .none }
                return .send(.delegate(.showAddresses))
            }
        }
    }

    public init () {}
}
