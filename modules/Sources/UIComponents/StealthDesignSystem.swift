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

        // Sync flow grid rows (network, decrypt, Merkle tree, UnifOMR): distinct and readable in
        // every theme. Same sets as desktop's --color-flow-* and Android's ExtendedColors.
        public static var flowNetwork: Color { flowPalette.network }
        public static var flowDecrypt: Color { flowPalette.decrypt }
        public static var flowTree: Color { flowPalette.tree }
        public static var flowOmr: Color { flowPalette.omr }

        /// Hex colors for the four sync flow rows.
        private struct FlowPalette {
            let network: Color
            let decrypt: Color
            let tree: Color
            let omr: Color

            init(_ network: UInt32, _ decrypt: UInt32, _ tree: UInt32, _ omr: UInt32) {
                self.network = StealthTheme.Colors.rgb(network)
                self.decrypt = StealthTheme.Colors.rgb(decrypt)
                self.tree = StealthTheme.Colors.rgb(tree)
                self.omr = StealthTheme.Colors.rgb(omr)
            }
        }

        private static var flowPalette: FlowPalette {
            switch activeTheme {
            case .dark: return FlowPalette(0x5E9BAF, 0xB48EAD, 0x7FC4A0, 0xE6C07B)
            case .light: return FlowPalette(0x1F6F8B, 0x8E3B8C, 0x2F7D4F, 0xA86A00)
            case .paper: return FlowPalette(0x00667F, 0xA8107A, 0x0B6E3D, 0x5236C4)
            case .midnight: return FlowPalette(0x9B87F5, 0xF58AC7, 0x6FD3C1, 0xFFD37A)
            case .cyberpunk, .default: return FlowPalette(0x5CE1FF, 0xFF6AD5, 0x5CFF9D, 0xA992FF)
            }
        }

        private static func rgb(_ hex: UInt32) -> Color {
            Color(
                red: Double((hex >> 16) & 0xFF) / 255,
                green: Double((hex >> 8) & 0xFF) / 255,
                blue: Double(hex & 0xFF) / 255
            )
        }

        // Accent: Cyberpunk uses cyan chalk (#5CE1FF); Stealth uses steel-blue; Paper uses a petrol pencil.
        public static var primary: Color { activeTheme.primaryAccentColor }
        public static var onPrimary: Color { activeTheme.onPrimaryAccentColor }
        public static var primaryPressed: Color { Asset.Colors.Nighthawk.accentPressed.color }
        public static var primaryDeep: Color { Asset.Colors.Nighthawk.accentDeep.color }
        public static var primaryMuted: Color { Asset.Colors.Nighthawk.accentMuted.color }

        // Secondary selection tokens (Cyberpunk and Paper magenta / Stealth slate)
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
        public static var onDanger: Color { activeTheme.onDangerColor }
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
