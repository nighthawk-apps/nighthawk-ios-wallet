//
//  Display.swift
//  stealth
//
//  Settings → Display: app theme and the fiat currency shown next to balances.
//

import ComposableArchitecture
import Models
import UserPreferencesStorage

@Reducer
public struct Display {
    @ObservableState
    public struct State: Equatable {
        public var appearance: NighthawkSetting.Appearance = .dark
        public var theme: NighthawkSetting.Theme = .dark
        public var defaultHomeTab: NighthawkSetting.DefaultHomeTab = .chat
        public var selectedFiatCurrency: NighthawkSetting.FiatCurrency = .off
        public var tokenName: String {
            "DRK"
        }

        public init() {}
    }

    public enum Action: BindableAction, Equatable {
        case binding(BindingAction<State>)
        case delegate(Delegate)
        case onAppear

        public enum Delegate: Equatable {
            case fetchLatestFiatCurrency
        }
    }

    @Dependency(\.userStoredPreferences) var userStoredPreferences

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .binding(\.appearance):
                state.theme = state.appearance.theme
                userStoredPreferences.setTheme(state.theme)
                return .none
            case .binding(\.theme):
                state.appearance = .from(theme: state.theme)
                userStoredPreferences.setTheme(state.theme)
                return .none
            case .binding(\.defaultHomeTab):
                userStoredPreferences.setDefaultHomeTab(state.defaultHomeTab)
                return .none
            case .binding(\.selectedFiatCurrency):
                userStoredPreferences.setFiatCurrency(state.selectedFiatCurrency)
                return .send(.delegate(.fetchLatestFiatCurrency))
            case .binding:
                return .none
            case .delegate:
                return .none
            case .onAppear:
                state.theme = userStoredPreferences.theme()
                state.appearance = .from(theme: state.theme)
                state.defaultHomeTab = userStoredPreferences.defaultHomeTab()
                state.selectedFiatCurrency = userStoredPreferences.fiatCurrency()
                return .none
            }
        }
    }

    public init() {}
}
