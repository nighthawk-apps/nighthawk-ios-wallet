//
//  NighthawkSetting.swift
//
//
//  Created by Matthew Watt on 8/3/23.
//

import Foundation
import Generated
import SwiftUI
import UIKit

public enum NighthawkSetting {
    /// Network for wallet traffic (lightwalletd sync and broadcast). Chat P2P keeps its own Tor
    /// Network for the whole app: wallet, chat, and node traffic.
    public enum PrivacyNetwork: String, CaseIterable, Identifiable, Hashable, Sendable {
        case nym
        case tor
        case direct

        public static let `default`: PrivacyNetwork = .nym
        public static let nymSocksPort: UInt16 = 1080

        public var id: String { rawValue }

        public var chatLabel: String {
            switch self {
            case .nym: return "Nym"
            case .tor: return "Tor"
            case .direct: return "Direct"
            }
        }
    }

    public enum ScreenMode: String, CaseIterable, Identifiable, Hashable {
        case keepOn
        case off

        public var id: String { rawValue }
    }

    public enum SyncNotificationFrequency: String, CaseIterable, Identifiable, Hashable {
        case weekly
        case monthly
        case off

        public var id: String { rawValue }
    }

    public enum FiatCurrency: String, CaseIterable, Equatable, Identifiable, Hashable {
        case usd
        case eur
        case inr
        case jpy
        case gbp
        case cad
        case aud
        case hkd
        case sgd
        case chf
        case cny
        case krw
        case off

        public var id: String { rawValue }

        public var label: String {
            switch self {
            case .usd:
                L10n.Nighthawk.SettingsTab.FiatCurrency.usd
            case .eur:
                L10n.Nighthawk.SettingsTab.FiatCurrency.eur
            case .inr:
                L10n.Nighthawk.SettingsTab.FiatCurrency.inr
            case .jpy:
                L10n.Nighthawk.SettingsTab.FiatCurrency.jpy
            case .gbp:
                L10n.Nighthawk.SettingsTab.FiatCurrency.gbp
            case .cad:
                L10n.Nighthawk.SettingsTab.FiatCurrency.cad
            case .aud:
                L10n.Nighthawk.SettingsTab.FiatCurrency.aud
            case .hkd:
                L10n.Nighthawk.SettingsTab.FiatCurrency.hkd
            case .sgd:
                L10n.Nighthawk.SettingsTab.FiatCurrency.sgd
            case .chf:
                L10n.Nighthawk.SettingsTab.FiatCurrency.chf
            case .cny:
                L10n.Nighthawk.SettingsTab.FiatCurrency.cny
            case .krw:
                L10n.Nighthawk.SettingsTab.FiatCurrency.krw
            case .off:
                L10n.Nighthawk.SettingsTab.FiatCurrency.off
            }
        }
    }

    public enum AppIcon: String, CaseIterable, Equatable, Identifiable, Hashable {
        case `default` = "AppIcon"
        case retro = "RetroAppIcon"

        public var id: String { rawValue }

        public var label: String {
            switch self {
            case .`default`:
                L10n.Nighthawk.SettingsTab.Advanced.AppIcon.default
            case .retro:
                L10n.Nighthawk.SettingsTab.Advanced.AppIcon.retro
            }
        }

        public var preview: Image {
            switch self {
            case .`default`:
                Asset.Assets.Icons.Nighthawk.defaultIconPreview.image
            case .retro:
                Asset.Assets.Icons.Nighthawk.retroIconPreview.image
            }
        }
    }

    public enum Theme: String, CaseIterable, Equatable, Identifiable, Hashable {
        case `default`
        case dark
        case light
        case paper
        case midnight
        case cyberpunk

        public static var allCases: [Theme] {
            [.default, .cyberpunk, .dark, .midnight, .light, .paper]
        }

        /// `default` follows the system appearance: Cyberpunk when dark, Paper when light.
        public func resolved(systemIsDark: Bool) -> Theme {
            guard self == .default else { return self }
            return systemIsDark ? .cyberpunk : .paper
        }

        public var id: String { rawValue }

        public var label: String {
            switch self {
            case .`default`:
                L10n.Nighthawk.SettingsTab.Display.Theme.default
            case .cyberpunk:
                L10n.Nighthawk.SettingsTab.Display.Theme.cyberpunk
            case .dark:
                L10n.Nighthawk.SettingsTab.Display.Theme.dark
            case .light:
                L10n.Nighthawk.SettingsTab.Display.Theme.light
            case .paper:
                L10n.Nighthawk.SettingsTab.Display.Theme.paper
            case .midnight:
                L10n.Nighthawk.SettingsTab.Display.Theme.midnight
            }
        }

        /// The chosen theme fixes the color scheme; `default` is resolved first.
        public var colorScheme: ColorScheme? {
            switch self {
            case .paper, .light:
                .light
            case .dark, .midnight, .cyberpunk, .default:
                .dark
            }
        }

        /// Cyberpunk and Paper are drawn by hand. All other themes have plain shapes.
        public var drawnLook: DrawnLook? {
            switch self {
            case .default, .cyberpunk:
                .chalk
            case .paper:
                .pencil
            case .dark, .light, .midnight:
                nil
            }
        }

        /// The Cyberpunk theme, and `default` before it is resolved.
        public var usesCyberpunkChrome: Bool {
            self == .default || self == .cyberpunk
        }

        public var usesPaperTypography: Bool {
            self == .paper
        }

        /// Dynamic token set. Dark keeps the asset catalog.
        public var paletteOverride: ColorAsset.PaletteOverride {
            switch self {
            case .default, .cyberpunk:
                .cyberpunk
            case .light:
                .light
            case .midnight:
                .midnight
            case .paper:
                .paper
            case .dark:
                .none
            }
        }

        public var primaryAccentColor: Color {
            switch self {
            case .default, .cyberpunk:
                Color(red: 0x5C / 255, green: 0xE1 / 255, blue: 0xFF / 255)
            case .midnight:
                Color(red: 0x9B / 255, green: 0x87 / 255, blue: 0xF5 / 255)
            case .light:
                Color(red: 0x2C / 255, green: 0x33 / 255, blue: 0x3A / 255)
            case .dark, .paper:
                Asset.Colors.Nighthawk.peach.color
            }
        }

        public var onPrimaryAccentColor: Color {
            switch self {
            case .default, .cyberpunk:
                return Color(red: 0x04 / 255, green: 0x10 / 255, blue: 0x18 / 255)
            case .midnight:
                return Color(red: 0x0B / 255, green: 0x08 / 255, blue: 0x16 / 255)
            case .light:
                return Color(red: 0xF7 / 255, green: 0xF8 / 255, blue: 0xFA / 255)
            case .paper:
                return .white
            case .dark:
                return Color(red: 0x08 / 255, green: 0x10 / 255, blue: 0x18 / 255)
            }
        }

        public var secondaryContainerColor: Color {
            switch self {
            case .default, .cyberpunk:
                return Color(red: 0x73 / 255, green: 0x26 / 255, blue: 0x6A / 255)
            case .midnight:
                return Color(red: 0x2C / 255, green: 0x35 / 255, blue: 0x45 / 255)
            case .light:
                return Color(red: 0xC9 / 255, green: 0xD2 / 255, blue: 0xDC / 255)
            case .paper:
                return Color(red: 0xF0 / 255, green: 0xCF / 255, blue: 0xE4 / 255)
            case .dark:
                return Color(red: 0x24 / 255, green: 0x30 / 255, blue: 0x38 / 255)
            }
        }

        public var secondaryAccentColor: Color {
            switch self {
            case .default, .cyberpunk:
                return Color(red: 0xFF / 255, green: 0x6A / 255, blue: 0xD5 / 255)
            case .midnight:
                return Color(red: 0xB8 / 255, green: 0xA8 / 255, blue: 0xFF / 255)
            case .light:
                return Color(red: 0x5C / 255, green: 0x65 / 255, blue: 0x70 / 255)
            case .paper:
                return Color(red: 0xA8 / 255, green: 0x10 / 255, blue: 0x7A / 255)
            case .dark:
                return Color(red: 0x5E / 255, green: 0x9B / 255, blue: 0xAF / 255)
            }
        }

        public var onSecondaryContainerColor: Color {
            switch self {
            case .default, .cyberpunk:
                return Color(red: 0xFF / 255, green: 0xE3 / 255, blue: 0xF7 / 255)
            case .paper:
                return Color(red: 0x5E / 255, green: 0x09 / 255, blue: 0x44 / 255)
            case .dark, .light, .midnight:
                return Asset.Colors.Nighthawk.textHeader.color
            }
        }

        public var statusSuccessColor: Color {
            switch self {
            case .default, .cyberpunk:
                Color(red: 0x5C / 255, green: 0xFF / 255, blue: 0x9D / 255)
            case .paper:
                Color(red: 0x0B / 255, green: 0x6E / 255, blue: 0x3D / 255)
            case .light:
                Color(red: 0x1E / 255, green: 0x7E / 255, blue: 0x52 / 255)
            case .dark, .midnight:
                Color(red: 0x3D / 255, green: 0xDC / 255, blue: 0x97 / 255)
            }
        }

        public var statusWarningColor: Color {
            switch self {
            case .default, .cyberpunk:
                Color(red: 0xFF / 255, green: 0xB8 / 255, blue: 0x4D / 255)
            case .paper:
                Color(red: 0x8A / 255, green: 0x50 / 255, blue: 0x00 / 255)
            case .light:
                Color(red: 0xB2 / 255, green: 0x6A / 255, blue: 0x00 / 255)
            case .dark, .midnight:
                Color(red: 0xFF / 255, green: 0xB3 / 255, blue: 0x40 / 255)
            }
        }

        public var statusDangerColor: Color {
            Asset.Colors.Nighthawk.error.color
        }

        public var onDangerColor: Color {
            switch self {
            case .default, .cyberpunk:
                Color(red: 0x1C / 255, green: 0x05 / 255, blue: 0x09 / 255)
            case .dark, .light, .paper, .midnight:
                .white
            }
        }
    }

    /// How a theme that is drawn by hand is drawn: neon chalk on a blackboard, or
    /// colored pencil on paper.
    public enum DrawnLook: String, CaseIterable, Sendable {
        case chalk
        case pencil
    }

    /// Tab selected when the app cold-starts after the process was killed.
    public enum DefaultHomeTab: String, CaseIterable, Equatable, Identifiable, Hashable, Sendable {
        case chat
        case wallet

        public static let `default` = Self.chat

        public var id: String { rawValue }

        public var label: String {
            switch self {
            case .chat:
                L10n.Nighthawk.SettingsTab.Display.DefaultHomeTab.chat
            case .wallet:
                L10n.Nighthawk.SettingsTab.Display.DefaultHomeTab.wallet
            }
        }
    }
}

public extension Notification.Name {
    static let nighthawkThemeDidChange = Notification.Name("nighthawkThemeDidChange")
}

/// Observed by the root view so a theme change repaints without restarting.
/// `theme` is always a concrete theme: the stored `default` is resolved
/// against the system appearance, read from the screen so the app's own
/// color scheme does not feed back into it.
@MainActor
public final class NighthawkThemeController: ObservableObject {
    public static let shared = NighthawkThemeController(stored: storedTheme(), systemIsDark: systemIsDark())

    private nonisolated static let themeLock = NSLock()
    private nonisolated(unsafe) static var cachedTheme: NighthawkSetting.Theme = storedTheme()

    private nonisolated static func storedTheme() -> NighthawkSetting.Theme {
        let raw = UserDefaults.standard.string(forKey: "darkfiTheme") ?? NighthawkSetting.Theme.default.rawValue
        return NighthawkSetting.Theme(rawValue: raw) ?? .default
    }

    private static func systemIsDark() -> Bool {
        let screen = UIApplication.shared.connectedScenes.lazy.compactMap { ($0 as? UIWindowScene)?.screen }.first
        return screen?.traitCollection.userInterfaceStyle != .light
    }

    /// Thread-safe snapshot for non-`@MainActor` color/style tokens.
    public nonisolated static var currentTheme: NighthawkSetting.Theme {
        themeLock.lock()
        defer { themeLock.unlock() }
        return cachedTheme
    }

    @Published public private(set) var theme: NighthawkSetting.Theme {
        didSet { Self.publish(theme) }
    }

    /// Shares a resolved theme with nonisolated readers. `didSet` does not run
    /// during `init`, so the initializer calls this itself.
    private static func publish(_ theme: NighthawkSetting.Theme) {
        themeLock.lock()
        cachedTheme = theme
        themeLock.unlock()
        ColorAsset.paletteOverride = theme.paletteOverride
    }

    init(stored: NighthawkSetting.Theme, systemIsDark: Bool) {
        let initial = stored.resolved(systemIsDark: systemIsDark)
        theme = initial
        Self.publish(initial)
        NotificationCenter.default.addObserver(
            forName: .nighthawkThemeDidChange,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let raw = note.object as? String,
                  let stored = NighthawkSetting.Theme(rawValue: raw) else { return }
            Task { @MainActor [weak self] in
                self?.apply(stored)
            }
        }
        // The system appearance can change while the app is inactive (Control
        // Center, Settings, or the automatic light/dark schedule).
        NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.apply(Self.storedTheme())
            }
        }
    }

    private func apply(_ stored: NighthawkSetting.Theme) {
        let next = stored.resolved(systemIsDark: Self.systemIsDark())
        guard next != theme else { return }
        theme = next
    }
}
