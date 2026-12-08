//
//  AdvancedView.swift
//
//
//  Created by Matthew Watt on 8/3/23.
//

import AlertToast
import ComposableArchitecture
import Generated
import Models
import DarkfiCore
import SDKSynchronizer
import SubsonicClient
import SwiftUI
import UIComponents

public struct AdvancedView: View {
    @Bindable var store: StoreOf<Advanced>
    @ObservedObject private var mesh = NighthawkMeshController.shared
    @AppStorage(NighthawkSounds.enabledKey) private var soundsEnabled = true

    public init(store: StoreOf<Advanced>) {
        self.store = store
    }

    public var body: some View {
        ScrollView([.vertical], showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                Text(L10n.Nighthawk.SettingsTab.Advanced.ScreenMode.title)
                    .subtitleMedium(color: Asset.Colors.Nighthawk.parmaviolet.color)

                Text(L10n.Nighthawk.SettingsTab.Advanced.ScreenMode.subtitle)
                    .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
                    .multilineTextAlignment(.leading)
                    .lineSpacing(6)

                RadioSelectionList(
                    options: NighthawkSetting.ScreenMode.allCases,
                    selection: $store.selectedScreenMode
                ) { option in
                    HStack {
                        switch option {
                        case .keepOn:
                            Text(L10n.Nighthawk.SettingsTab.Advanced.ScreenMode.keepOn)
                                .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
                        case .off:
                            Text(L10n.Nighthawk.SettingsTab.Advanced.ScreenMode.off)
                                .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
                        }

                        Spacer()
                    }
                    .padding(.vertical, 12)
                }

                Text(L10n.Nighthawk.SettingsTab.Advanced.Sounds.title)
                    .subtitleMedium(color: Asset.Colors.Nighthawk.parmaviolet.color)

                Text(L10n.Nighthawk.SettingsTab.Advanced.Sounds.subtitle)
                    .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
                    .multilineTextAlignment(.leading)
                    .lineSpacing(6)

                Toggle(isOn: $soundsEnabled) {
                    Text(L10n.Nighthawk.SettingsTab.Advanced.Sounds.title)
                        .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
                }
                .toggleStyle(SwitchToggleStyle(tint: Asset.Colors.Nighthawk.peach.color))

                Text(L10n.Nighthawk.SettingsTab.Advanced.Mesh.title)
                    .subtitleMedium(color: Asset.Colors.Nighthawk.parmaviolet.color)

                Text(L10n.Nighthawk.SettingsTab.Advanced.Mesh.subtitle)
                    .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
                    .multilineTextAlignment(.leading)
                    .lineSpacing(6)

                Toggle(isOn: Binding(
                    get: { mesh.enabled },
                    set: { mesh.setEnabled($0) }
                )) {
                    Text(L10n.Nighthawk.SettingsTab.Advanced.Mesh.title)
                        .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
                }
                .toggleStyle(SwitchToggleStyle(tint: Asset.Colors.Nighthawk.peach.color))

                Text(mesh.statusLine)
                    .paragraphMedium(color: Asset.Colors.Nighthawk.parmaviolet.color)
                    .lineLimit(3)

                experimentalOmrSection

                disableDirectConnectionSection

                themeSection

                banditSettings

                Text(L10n.Nighthawk.SettingsTab.Advanced.NukeLocalDatabases.title)
                    .subtitleMedium(color: Asset.Colors.Nighthawk.parmaviolet.color)

                Text(L10n.Nighthawk.SettingsTab.Advanced.NukeLocalDatabases.subtitle)
                    .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
                    .multilineTextAlignment(.leading)
                    .lineSpacing(6)

                Button(L10n.Nighthawk.SettingsTab.Advanced.NukeLocalDatabases.title) {
                    store.send(.nukeLocalDatabasesTapped)
                }
                .buttonStyle(
                    .nighthawkPrimary(
                        backgroundColor: StealthTheme.Colors.statusDanger,
                        foregroundColor: StealthTheme.Colors.onDanger
                    )
                )

                Text(L10n.Nighthawk.SettingsTab.Advanced.DeleteWallet.title)
                    .subtitleMedium(color: Asset.Colors.Nighthawk.parmaviolet.color)

                Text(L10n.Nighthawk.SettingsTab.Advanced.DeleteWallet.subtitle)
                    .paragraphBold(color: StealthTheme.Colors.statusDanger)
                    .multilineTextAlignment(.leading)
                    .lineSpacing(6)

                Button(L10n.Nighthawk.SettingsTab.Advanced.DeleteWallet.title) {
                    store.send(.deleteWalletTapped)
                }
                .buttonStyle(
                    .nighthawkPrimary(
                        backgroundColor: StealthTheme.Colors.statusDanger,
                        foregroundColor: StealthTheme.Colors.onDanger
                    )
                )
            }
            .padding(.top, 8)
            .padding(.bottom, 25)
        }
        .padding(.horizontal, 25)
        .applyNighthawkBackground()
        .onAppear { store.send(.onAppear) }
        .alert(
            $store.scope(
                state: \.alert,
                action: \.alert
            )
        )
    }
}

// MARK: - Subviews
private extension AdvancedView {
    @ViewBuilder
    var experimentalOmrSection: some View {
        Toggle(
            isOn: Binding(
                get: { WalletSyncPrivacy.strictOmrOnly },
                set: { WalletSyncPrivacy.setStrictOmrOnly($0) }
            )
        ) {
            Text(L10n.Nighthawk.SettingsTab.Advanced.UnifOmr.title)
                .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
        }
        .toggleStyle(SwitchToggleStyle(tint: Asset.Colors.Nighthawk.peach.color))
        .padding(.vertical, 8)

        Text(L10n.Nighthawk.SettingsTab.Advanced.UnifOmr.subtitle)
        .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    var disableDirectConnectionSection: some View {
        Toggle(
            isOn: Binding(
                get: { store.disableDirectConnection },
                set: { store.send(.disableDirectConnectionToggled($0)) }
            )
        ) {
            Text("Disable Direct Connections")
                .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
        }
        .toggleStyle(SwitchToggleStyle(tint: Asset.Colors.Nighthawk.peach.color))
        .padding(.vertical, 8)

        Text("Permanently block Direct (clearnet) fallback and \"Continue without Nym\" across wallet and chat.")
            .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
            .padding(.bottom, 8)
    }

    @ViewBuilder
    var themeSection: some View {
        Text(L10n.Nighthawk.SettingsTab.Advanced.Theme.title)
            .subtitleMedium(color: Asset.Colors.Nighthawk.parmaviolet.color)

        RadioSelectionList(
            options: NighthawkSetting.Theme.allCases,
            selection: $store.theme
        ) { option in
            HStack {
                switch option {
                case .`default`:
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.Nighthawk.SettingsTab.Advanced.Theme.default)
                            .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
                        Text(L10n.Nighthawk.SettingsTab.Advanced.Theme.defaultDetail)
                            .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                    }
                case .cyberpunk:
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.Nighthawk.SettingsTab.Advanced.Theme.cyberpunk)
                            .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
                        Text(L10n.Nighthawk.SettingsTab.Advanced.Theme.cyberpunkDetail)
                            .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                    }
                case .dark:
                    Text(L10n.Nighthawk.SettingsTab.Advanced.Theme.dark)
                        .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
                case .light:
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.Nighthawk.SettingsTab.Advanced.Theme.light)
                            .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
                        Text(L10n.Nighthawk.SettingsTab.Advanced.Theme.lightDetail)
                            .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                    }
                case .paper:
                    Text(L10n.Nighthawk.SettingsTab.Advanced.Theme.paper)
                        .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
                case .midnight:
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.Nighthawk.SettingsTab.Advanced.Theme.midnight)
                            .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
                        Text(L10n.Nighthawk.SettingsTab.Advanced.Theme.midnightDetail)
                            .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                    }
                }

                Spacer()
            }
            .padding(.vertical, 12)
        }
    }

    @ViewBuilder
    var banditSettings: some View {
        if store.showBanditSettings && store.supportsAlternateIcons {
            Text(L10n.Nighthawk.SettingsTab.Advanced.AppIcon.title)
                .subtitleMedium(color: Asset.Colors.Nighthawk.parmaviolet.color)

            RadioSelectionList(
                options: NighthawkSetting.AppIcon.allCases,
                selection: $store.selectedAppIcon
            ) { option in
                HStack(alignment: .center) {
                    option.preview
                        .resizable()
                        .scaledToFit()
                        .frame(width: 72, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(.tertiary, lineWidth: 2)
                        )

                    Text(option.label)
                        .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)

                    Spacer()
                }
                .padding(.vertical, 12)
            }
        }
    }
}
