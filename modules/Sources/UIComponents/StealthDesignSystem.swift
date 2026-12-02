//
//  StealthDesignSystem.swift
//  stealth
//
//  Color and typography tokens.
//
//    Headings → Outfit (PulpDisplay names in generated fonts point at Outfit)
//    Body → Source Sans 3
//    Paper headings → Source Serif 4
//    Keys → IBM Plex Mono
//    Chat messages → IBM Plex Sans; nicks and timestamps → IBM Plex Mono
//

import SwiftUI
import Generated
import Models

// MARK: - StealthTheme

/// Centralized color and typography tokens.
public enum StealthTheme {
    // ── Typography ──────────────────────────────────────────────────

    /// Heading font. Outfit for Stealth and Midnight.
    public enum Heading {
        public static func bold(_ size: CGFloat) -> Font {
            .custom(FontFamily.PulpDisplay.bold.name, size: size)
        }
        public static func medium(_ size: CGFloat) -> Font {
            .custom(FontFamily.PulpDisplay.medium.name, size: size)
        }
        public static func regular(_ size: CGFloat) -> Font {
            .custom(FontFamily.PulpDisplay.regular.name, size: size)
        }

        // Named text styles.
        public static let headlineLarge = Font.custom(FontFamily.PulpDisplay.bold.name, size: 30)
        public static let headlineMedium = Font.custom(FontFamily.PulpDisplay.regular.name, size: 28)
        public static let titleLarge = Font.custom(FontFamily.PulpDisplay.regular.name, size: 21)
        public static let titleMedium = Font.custom(FontFamily.PulpDisplay.regular.name, size: 16)
        public static let titleSmall = Font.custom(FontFamily.PulpDisplay.regular.name, size: 12)
    }

    /// Body font. DejaVu Sans Mono, the face the Void terminal actually draws.
    public enum Body {
        public static func regular(_ size: CGFloat) -> Font {
            .custom(FontFamily.DejaVuSansMono.regular.name, size: size)
        }
        public static func medium(_ size: CGFloat) -> Font {
            .custom(FontFamily.DejaVuSansMono.bold.name, size: size)
        }
        public static func semiBold(_ size: CGFloat) -> Font {
            .custom(FontFamily.DejaVuSansMono.bold.name, size: size)
        }

        public static let bodyLarge = Font.custom(FontFamily.DejaVuSansMono.regular.name, size: 16)
        public static let bodyMedium = Font.custom(FontFamily.DejaVuSansMono.regular.name, size: 14)
        public static let bodySmall = Font.custom(FontFamily.DejaVuSansMono.regular.name, size: 12)
        public static let labelLarge = Font.custom(FontFamily.DejaVuSansMono.regular.name, size: 16)
    }

    /// Monospace font for addresses, hashes, keys
    public enum Mono {
        public static func regular(_ size: CGFloat) -> Font {
            .custom(FontFamily.IbmPlexMono.regular.name, size: size)
        }
    }

    /// Chat thread only. Menus stay Outfit and DejaVu Sans Mono.
    /// Message body is 16pt with about 23pt line height. Nicks are 13 semibold.
    /// Times, delivery, and addresses are 11 regular.
    public enum Chat {
        public static let message = Font.custom(FontFamily.IbmPlexSans.regular.name, size: 16)
        public static let nick = Font.custom(FontFamily.IbmPlexMono.semiBold.name, size: 13)
        public static let meta = Font.custom(FontFamily.IbmPlexMono.regular.name, size: 11)
    }

    /// Balance display font
    public static let drkBalance = Font.custom(FontFamily.PulpDisplay.regular.name, size: 30)

    // ── Colors ──────────────────────────────────────────────────────

    public enum Colors {
        private static var activeTheme: NighthawkSetting.Theme {
            NighthawkThemeController.currentTheme
        }

        // Backgrounds (gradient: moonlit → charcoalDeep)
        public static var backgroundStart: Color { Asset.Colors.Nighthawk.moonlit.color }
        public static var backgroundEnd: Color { Asset.Colors.Nighthawk.charcoalDeep.color }
        public static var surface: Color { Asset.Colors.Nighthawk.darkNavy.color }
        public static var surfaceVariant: Color { Asset.Colors.Nighthawk.navy.color }

        // Accent: Cyberpunk uses electric cyan (#5CE1FF); Stealth uses steel-blue; Paper uses graphite.
        public static var primary: Color { activeTheme.primaryAccentColor }
        public static var onPrimary: Color { activeTheme.onPrimaryAccentColor }
        public static var primaryPressed: Color { Asset.Colors.Nighthawk.accentPressed.color }
        public static var primaryDeep: Color { Asset.Colors.Nighthawk.accentDeep.color }
        public static var primaryMuted: Color { Asset.Colors.Nighthawk.accentMuted.color }

        // Secondary selection tokens (Cyberpunk magenta / Stealth slate / Paper neutral)
        public static var secondaryContainer: Color { activeTheme.secondaryContainerColor }
        public static var secondaryAccent: Color { activeTheme.secondaryAccentColor }
        public static var onSecondaryContainer: Color { activeTheme.onSecondaryContainerColor }

        // Text
        public static var textHeader: Color { Asset.Colors.Nighthawk.textHeader.color }
        public static var textBody: Color { Asset.Colors.Nighthawk.textBody.color }
        public static var textMuted: Color { Asset.Colors.Nighthawk.textMuted.color }

        // Borders
        public static var border: Color { Asset.Colors.Nighthawk.steelBorder.color }
        public static var borderMuted: Color { Asset.Colors.Nighthawk.steelBorderMuted.color }

        // Secondary fills
        public static var secondaryFill: Color { Asset.Colors.Nighthawk.secondaryFill.color }

        // Semantic Status Colors
        public static var statusSuccess: Color { activeTheme.statusSuccessColor }
        public static var statusWarning: Color { activeTheme.statusWarningColor }
        public static var statusDanger: Color { activeTheme.statusDangerColor }
        public static var onDanger: Color { .white }
        public static var dangerous: Color { Asset.Colors.Nighthawk.dangerous.color }

        // Callout
        public static var callout: Color { Asset.Colors.Nighthawk.calloutFill.color }
        public static var onCallout: Color { Asset.Colors.Nighthawk.calloutOn.color }
    }
}

// MARK: - View Modifiers

public extension View {
    /// Stealth gradient from the start color to the end color.
    func stealthBackground() -> some View {
        self.background(
            LinearGradient(
                colors: [StealthTheme.Colors.backgroundStart, StealthTheme.Colors.backgroundEnd],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        )
    }
}
