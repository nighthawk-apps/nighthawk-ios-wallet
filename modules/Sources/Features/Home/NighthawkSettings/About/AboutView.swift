//
//  AboutView.swift
//  stealth
//
//  Created by Matthew Watt on 5/22/23.
//

import ComposableArchitecture
import Generated
import SwiftUI
import UIComponents

public struct AboutView: View {
    let store: StoreOf<About>

    public var body: some View {
        ScrollView([.vertical], showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                nighthawkAppsCredit

                if !store.versionDisplay.isEmpty {
                    Text(store.versionDisplay)
                        .captionBold(color: Asset.Colors.Nighthawk.peach.color)
                }

                Text(L10n.Nighthawk.About.message)
                    .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
                    .multilineTextAlignment(.leading)
                    .lineSpacing(6)

                Button(L10n.Nighthawk.About.viewSource) {
                    store.send(.viewSourceTapped)
                }
                .buttonStyle(.nighthawkLink())

                Spacer()

                VStack(alignment: .leading, spacing: 0) {
                    Text(L10n.Nighthawk.About.openSourceLicenses)
                        .subtitleMedium(color: Asset.Colors.Nighthawk.textHeader.color)
                        .padding(.bottom, 12)

                    Divider()
                        .frame(height: 1)
                        .overlay(Asset.Colors.Nighthawk.steelBorder.color)
                        .drawnRule()

                    licenseRow(name: "DarkFi", license: "AGPL-3.0")
                    licenseRow(name: "Nym (nym-smolmix)", license: "Apache-2.0")
                    licenseRow(name: "Arti (Tor)", license: "MIT / Apache-2.0")
                    licenseRow(name: "The Composable Architecture", license: "MIT")
                    licenseRow(name: "SwiftUI Navigation", license: "MIT")
                    licenseRow(name: "DarkIRC", license: "AGPL-3.0")
                    licenseRow(name: "SQLCipher", license: "BSD-3-Clause")
                    licenseRow(name: "libsecp256k1", license: "MIT")
                }
                .padding(.top, 8)

                VStack(alignment: .leading, spacing: 12) {
                    Text(L10n.Nighthawk.About.legalHeader)
                        .subtitleMedium(color: Asset.Colors.Nighthawk.textHeader.color)

                    Text(L10n.Nighthawk.About.legalInfo)
                        .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
                        .multilineTextAlignment(.leading)
                        .lineSpacing(6)
                }
                .padding(.top, 8)
            }
            .padding(.top, 8)
            .padding(.bottom, 25)
        }
        .contentMargins(.horizontal, 25, for: .scrollContent)
        .onAppear { store.send(.onAppear) }
        .applyNighthawkBackground()
    }

    /// The Nighthawk Apps mark beside its name. The asset is chalk in the dark
    /// themes and pencil in the light ones.
    private var nighthawkAppsCredit: some View {
        HStack(spacing: 12) {
            Asset.Assets.Icons.Nighthawk.nighthawkApps.image
                .resizable()
                .frame(width: 48, height: 48)
                .accessibilityHidden(true)

            Text(verbatim: "Nighthawk Apps")
                .subtitleMedium()
        }
    }

    @ViewBuilder
    private func licenseRow(name: String, license: String) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(name)
                    .paragraphMedium(color: Asset.Colors.Nighthawk.textHeader.color)
                Spacer()
                Text(license)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
            }
            .padding(.vertical, 12)

            Divider()
                .frame(height: 1)
                .overlay(Asset.Colors.Nighthawk.steelBorder.color)
                .drawnRule()
        }
    }

    public init(store: StoreOf<About>) {
        self.store = store
    }
}
