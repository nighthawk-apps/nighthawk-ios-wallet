//
//  CallRelayServerSection.swift
//  Nighthawk
//

import Generated
import SwiftUI
import UIComponents

/// Optional TURN relay for 1:1 calls. Saved with `NhCallIceConfig.setStoredServers`, which every
/// call reads when it starts.
struct CallRelayServerSection: View {
    @State private var saved = NhCallIceConfig.storedServers()
    @State private var draft = NhCallIceConfig.storedServers().joined(separator: "\n")
    @State private var notice: String?

    private var entries: [String] { NhCallIceConfig.parseServerList(draft) }
    private var isValid: Bool { entries.allSatisfy(NhCallIceConfig.isSupportedServerUri) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.Nighthawk.SettingsTab.ChatSettings.callRelayBody)
                .font(.custom(FontFamily.PulpDisplay.regular.name, size: 13))
                .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                .fixedSize(horizontal: false, vertical: true)

            TextField(L10n.Nighthawk.SettingsTab.ChatSettings.callRelayPlaceholder, text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .font(.custom(FontFamily.DejaVuSansMono.regular.name, size: 12))
                .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(10)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(
                            isValid ? Asset.Colors.Nighthawk.steelBorder.color : Asset.Colors.Nighthawk.error.color,
                            lineWidth: 1
                        )
                )
                .onChange(of: draft) { _, _ in
                    if entries != saved { notice = nil }
                }
                .accessibilityLabel(L10n.Nighthawk.SettingsTab.ChatSettings.callRelaySection)

            Text(isValid ? coverageText(NhCallIceConfig.relayCoverage(entries)) : L10n.Nighthawk.SettingsTab.ChatSettings.callRelayInvalid)
                .font(.custom(FontFamily.PulpDisplay.regular.name, size: 12))
                .foregroundColor(isValid ? Asset.Colors.Nighthawk.parmaviolet.color : Asset.Colors.Nighthawk.error.color)
                .fixedSize(horizontal: false, vertical: true)

            Button(L10n.Nighthawk.SettingsTab.ChatSettings.callRelaySave) {
                let servers = entries
                NhCallIceConfig.setStoredServers(servers)
                saved = servers
                draft = servers.joined(separator: "\n")
                notice = servers.isEmpty
                    ? L10n.Nighthawk.SettingsTab.ChatSettings.callRelayCleared
                    : L10n.Nighthawk.SettingsTab.ChatSettings.callRelaySaved
            }
            .buttonStyle(.nighthawkPrimary())
            .disabled(!isValid || entries == saved)

            if let notice {
                Text(notice)
                    .font(.custom(FontFamily.PulpDisplay.regular.name, size: 12))
                    .foregroundColor(Asset.Colors.Nighthawk.peach.color)
            }
        }
    }

    private func coverageText(_ coverage: NhCallIceConfig.RelayCoverage) -> String {
        switch coverage {
        case .noServer: return L10n.Nighthawk.SettingsTab.ChatSettings.callRelayNone
        case .stunOnly: return L10n.Nighthawk.SettingsTab.ChatSettings.callRelayStunOnly
        case .directOnly: return L10n.Nighthawk.SettingsTab.ChatSettings.callRelayDirectOnly
        case .privacyNetworkOnly: return L10n.Nighthawk.SettingsTab.ChatSettings.callRelayNetworkOnly
        case .both: return L10n.Nighthawk.SettingsTab.ChatSettings.callRelayBoth
        }
    }
}
