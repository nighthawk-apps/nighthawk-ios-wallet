//
//  DisplayView.swift
//  stealth
//
//  Settings → Display: app theme and the fiat currency shown next to balances.
//

import ComposableArchitecture
import Generated
import Models
import SwiftUI
import UIComponents

public struct DisplayView: View {
    @Bindable var store: StoreOf<Display>

    public init(store: StoreOf<Display>) {
        self.store = store
    }

    public var body: some View {
        ScrollView([.vertical], showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                appearanceSection

                themeSection

                defaultHomeTabSection

                Divider()
                    .frame(height: 1)
                    .overlay(Asset.Colors.Nighthawk.steelBorder.color)
                    .drawnRule()
                    .padding(.vertical, 8)

                fiatSection
            }
            .padding(.top, 8)
            .padding(.bottom, 25)
        }
        .contentMargins(.horizontal, 25, for: .scrollContent)
        .applyNighthawkBackground()
        .onAppear { store.send(.onAppear) }
    }
}

// MARK: - Sections
private extension DisplayView {
    @ViewBuilder
    var defaultHomeTabSection: some View {
        Text(L10n.Nighthawk.SettingsTab.Display.DefaultHomeTab.title)
            .subtitleMedium(color: Asset.Colors.Nighthawk.parmaviolet.color)

        RadioSelectionList(
            options: NighthawkSetting.DefaultHomeTab.allCases,
            selection: $store.defaultHomeTab
        ) { option in
            HStack {
                Text(option.label)
                    .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
                Spacer()
            }
            .padding(.vertical, 12)
        }
    }

    @ViewBuilder
    var appearanceSection: some View {
        Text(L10n.Nighthawk.SettingsTab.Display.Appearance.title)
            .subtitleMedium(color: Asset.Colors.Nighthawk.parmaviolet.color)

        RadioSelectionList(
            options: NighthawkSetting.Appearance.allCases,
            selection: $store.appearance
        ) { option in
            HStack {
                Text(option.label)
                    .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
                Spacer()
            }
            .padding(.vertical, 12)
        }
    }

    @ViewBuilder
    var themeSection: some View {
        Text(L10n.Nighthawk.SettingsTab.Display.Theme.title)
            .subtitleMedium(color: Asset.Colors.Nighthawk.parmaviolet.color)

        RadioSelectionList(
            options: NighthawkSetting.Theme.allCases,
            selection: $store.theme
        ) { option in
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.label)
                        .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
                    if let detail = option.displayDetail {
                        Text(detail)
                            .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                    }
                    ThemeSwatch(theme: option)
                }

                Spacer()
            }
            .padding(.vertical, 12)
        }
    }

    @ViewBuilder
    var fiatSection: some View {
        Text(L10n.Nighthawk.SettingsTab.fiatTitle)
            .subtitleMedium(color: Asset.Colors.Nighthawk.parmaviolet.color)

        Text(L10n.Nighthawk.SettingsTab.FiatCurrency.description(store.tokenName))
            .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
            .multilineTextAlignment(.leading)
            .lineSpacing(6)

        RadioSelectionList(
            options: NighthawkSetting.FiatCurrency.allCases,
            selection: $store.selectedFiatCurrency.animation(.none)
        ) { option in
            HStack {
                Text(option.label)
                    .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)

                Spacer()
            }
            .padding(.vertical, 12)
        }
    }
}

private extension NighthawkSetting.Theme {
    var displayDetail: String? {
        switch self {
        case .`default`: L10n.Nighthawk.SettingsTab.Display.Theme.defaultDetail
        case .cyberpunk: L10n.Nighthawk.SettingsTab.Display.Theme.cyberpunkDetail
        case .light: L10n.Nighthawk.SettingsTab.Display.Theme.lightDetail
        case .midnight: L10n.Nighthawk.SettingsTab.Display.Theme.midnightDetail
        case .paper: L10n.Nighthawk.SettingsTab.Display.Theme.paperDetail
        case .dark: nil
        }
    }
}
