//
//  NighthawkAppearance.swift
//
//  Dark / Light / System appearance, and backward-compatible theme raw values.
//

import Foundation
import Generated
import SwiftUI

public extension NighthawkSetting {
    /// Dark / Light / System appearance. Fresh installs stay Dark.
    enum Appearance: String, CaseIterable, Equatable, Identifiable, Hashable, Sendable {
        case dark
        case light
        case system

        public static let `default`: Appearance = .dark

        public var id: String { rawValue }

        public var label: String {
            switch self {
            case .dark:
                L10n.Nighthawk.SettingsTab.Display.Appearance.dark
            case .light:
                L10n.Nighthawk.SettingsTab.Display.Appearance.light
            case .system:
                L10n.Nighthawk.SettingsTab.Display.Appearance.system
            }
        }

        /// `nil` lets iOS follow the system appearance.
        public var preferredColorScheme: ColorScheme? {
            switch self {
            case .dark:
                .dark
            case .light:
                .light
            case .system:
                nil
            }
        }

        public var theme: Theme {
            switch self {
            case .dark:
                .dark
            case .light:
                .light
            case .system:
                .default
            }
        }

        public static func from(theme: Theme) -> Appearance {
            switch theme {
            case .light, .paper:
                .light
            case .default:
                .system
            case .dark, .midnight, .cyberpunk:
                .dark
            }
        }
    }
}

public extension NighthawkSetting.Theme {
    var appearance: NighthawkSetting.Appearance {
        NighthawkSetting.Appearance.from(theme: self)
    }

    /// Palette color scheme after System is resolved. System itself is `nil`.
    var colorScheme: ColorScheme? {
        switch self {
        case .paper, .light:
            .light
        case .dark, .midnight, .cyberpunk:
            .dark
        case .default:
            nil
        }
    }

    /// Color scheme wired to SwiftUI. System stays `nil`.
    var preferredColorScheme: ColorScheme? {
        appearance.preferredColorScheme
    }

    /// Accepts the stored `"dark"` value and the canonical `"stealth"` alias.
    init?(rawValue: String) {
        switch rawValue {
        case "default":
            self = .default
        case "dark", "stealth":
            self = .dark
        case "light":
            self = .light
        case "paper":
            self = .paper
        case "midnight":
            self = .midnight
        case "cyberpunk":
            self = .cyberpunk
        default:
            return nil
        }
    }

    var rawValue: String {
        switch self {
        case .default:
            "default"
        case .dark:
            "dark"
        case .light:
            "light"
        case .paper:
            "paper"
        case .midnight:
            "midnight"
        case .cyberpunk:
            "cyberpunk"
        }
    }
}
