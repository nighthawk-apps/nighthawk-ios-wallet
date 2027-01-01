// swiftlint:disable all
// Generated using SwiftGen — https://github.com/SwiftGen/SwiftGen

import SwiftUI
#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#elseif os(tvOS) || os(watchOS)
import UIKit
#endif

// Deprecated typealiases
@available(*, deprecated, renamed: "ColorAsset.SystemColor", message: "This typealias will be removed in SwiftGen 7.0")
public typealias AssetColorTypeAlias = ColorAsset.SystemColor
@available(*, deprecated, renamed: "ImageAsset.UniversalImage", message: "This typealias will be removed in SwiftGen 7.0")
public typealias AssetImageTypeAlias = ImageAsset.UniversalImage

// swiftlint:disable superfluous_disable_command file_length implicit_return

// MARK: - Asset Catalogs

// swiftlint:disable identifier_name line_length nesting type_body_length type_name
public enum Asset {
    public enum Assets {
        public enum Backgrounds {
            public static let callout0 = ImageAsset(name: "callout0")
            public static let callout1 = ImageAsset(name: "callout1")
            public static let callout2 = ImageAsset(name: "callout2")
            public static let callout3 = ImageAsset(name: "callout3")
            public static let callout4 = ImageAsset(name: "callout4")
            public static let calloutBackupFailed = ImageAsset(name: "calloutBackupFailed")
            public static let calloutBackupFlow1 = ImageAsset(name: "calloutBackupFlow1")
            public static let calloutBackupSucceeded = ImageAsset(name: "calloutBackupSucceeded")
        }
        public enum Icons {
            public enum Nighthawk {
                public static let about = ImageAsset(name: "about")
                public static let backup = ImageAsset(name: "backup")
                public static let boxedQrCode = ImageAsset(name: "boxed_qr_code")
                public static let check = ImageAsset(name: "check")
                public static let checked = ImageAsset(name: "checked")
                public static let chevronLeft = ImageAsset(name: "chevron_left")
                public static let chevronRight = ImageAsset(name: "chevron_right")
                public static let connecting = ImageAsset(name: "connecting")
                public static let copy = ImageAsset(name: "copy")
                public static let defaultIconPreview = ImageAsset(name: "default_icon_preview")
                public static let doubleCheck = ImageAsset(name: "double_check")
                public static let error = ImageAsset(name: "error")
                public static let failed = ImageAsset(name: "failed")
                public static let fiat = ImageAsset(name: "fiat")
                public static let hidden = ImageAsset(name: "hidden")
                public static let memo = ImageAsset(name: "memo")
                public static let nhQrCode = ImageAsset(name: "nhQrCode")
                public static let nighthawkApps = ImageAsset(name: "nighthawk_apps")
                public static let nighthawkSymbol = ImageAsset(name: "nighthawk_symbol")
                public static let nighthawkSymbolPeach = ImageAsset(name: "nighthawk_symbol_peach")
                public static let notifications = ImageAsset(name: "notifications")
                public static let piggy = ImageAsset(name: "piggy")
                public static let preparing = ImageAsset(name: "preparing")
                public static let receive = ImageAsset(name: "receive")
                public static let received = ImageAsset(name: "received")
                public static let rescan = ImageAsset(name: "rescan")
                public static let retroIconPreview = ImageAsset(name: "retro_icon_preview")
                public static let addressBadge = ImageAsset(name: "address_badge")
                public static let security = ImageAsset(name: "security")
                public static let send = ImageAsset(name: "send")
                public static let sent = ImageAsset(name: "sent")
                public static let server = ImageAsset(name: "server")
                public static let services = ImageAsset(name: "services")
                public static let settings = ImageAsset(name: "settings")
                public static let shielded = ImageAsset(name: "shielded")
                public static let stealthex = ImageAsset(name: "stealthex")
                public static let swipe = ImageAsset(name: "swipe")
                public static let syncing = ImageAsset(name: "syncing")
                public static let topUp = ImageAsset(name: "topUp")
                public static let transfer = ImageAsset(name: "transfer")
                public static let transparentBadge = ImageAsset(name: "transparent_badge")
                public static let unchecked = ImageAsset(name: "unchecked")
                public static let unshielded = ImageAsset(name: "unshielded")
                public static let visible = ImageAsset(name: "visible")
                public static let wallet = ImageAsset(name: "wallet")
            }
            public enum Sketch {
                public static let chat = ImageAsset(name: "sketch_chat")
                public static let dao = ImageAsset(name: "sketch_dao")
            }
        }
    }
    public enum Colors {
        public enum Nighthawk {
            public static let accent = ColorAsset(name: "accent")
            public static let accentDeep = ColorAsset(name: "accentDeep")
            public static let accentMuted = ColorAsset(name: "accentMuted")
            public static let accentPressed = ColorAsset(name: "accentPressed")
            public static let calloutFill = ColorAsset(name: "calloutFill")
            public static let calloutOn = ColorAsset(name: "calloutOn")
            public static let charcoalDeep = ColorAsset(name: "charcoalDeep")
            public static let charcoalRaised = ColorAsset(name: "charcoalRaised")
            public static let dangerous = ColorAsset(name: "dangerous")
            public static let darkNavy = ColorAsset(name: "darkNavy")
            public static let elevated = ColorAsset(name: "elevated")
            public static let error = ColorAsset(name: "error")
            public static let moonlit = ColorAsset(name: "moonlit")
            public static let navy = ColorAsset(name: "navy")
            public static let parmaviolet = ColorAsset(name: "parmaviolet")
            public static let peach = ColorAsset(name: "peach")
            public static let richBlack = ColorAsset(name: "richBlack")
            public static let secondaryFill = ColorAsset(name: "secondaryFill")
            public static let steelBorder = ColorAsset(name: "steelBorder")
            public static let steelBorderMuted = ColorAsset(name: "steelBorderMuted")
            public static let textBody = ColorAsset(name: "textBody")
            public static let textHeader = ColorAsset(name: "textHeader")
            public static let textMuted = ColorAsset(name: "textMuted")
        }
    }
}
// swiftlint:enable identifier_name line_length nesting type_body_length type_name

// MARK: - Implementation Details

public final class ColorAsset {
    public fileprivate(set) var name: String

    /// Extra palettes beyond the asset catalog. Dark stays on `Colors.xcassets`.
    public enum PaletteOverride: Equatable {
        case none
        case cyberpunk
        case light
        case midnight
        case paper
    }

    private static let paletteLock = NSLock()
    private static var _paletteOverride: PaletteOverride = {
        switch UserDefaults.standard.string(forKey: "darkfiTheme") ?? "dark" {
        case "light":
            return .light
        case "midnight":
            return .midnight
        case "paper":
            return .paper
        case "dark", "stealth":
            return .none
        case "default", "cyberpunk":
            return .cyberpunk
        default:
            return .none
        }
    }()

    /// Updated by `NighthawkThemeController`. Thread-safe for cross-actor reads.
    public static var paletteOverride: PaletteOverride {
        get {
            paletteLock.lock()
            defer { paletteLock.unlock() }
            return _paletteOverride
        }
        set {
            paletteLock.lock()
            _paletteOverride = newValue
            paletteLock.unlock()
        }
    }

    /// The palettes of the two themes that are drawn by hand.
    static var isDrawn: Bool { paletteOverride == .cyberpunk || paletteOverride == .paper }

    #if os(macOS)
    public typealias SystemColor = NSColor
    #elseif os(iOS) || os(tvOS) || os(watchOS)
    public typealias SystemColor = UIColor
    #endif

    @available(iOS 11.0, tvOS 11.0, watchOS 4.0, macOS 10.13, *)
    public private(set) lazy var systemColor: SystemColor = {
        guard let color = SystemColor(asset: self) else {
            fatalError("Unable to load color asset named \(name).")
        }
        return color
    }()

    public var color: Color {
        if let override = Self.overrideColor(for: name, palette: Self.paletteOverride) {
            return override
        }
        return Color(systemColor)
    }

    private static func overrideColor(for name: String, palette: PaletteOverride) -> Color? {
        switch palette {
        case .none:
            return nil
        case .cyberpunk:
            return cyberpunkColor(for: name)
        case .light:
            return lightColor(for: name)
        case .midnight:
            return midnightColor(for: name)
        case .paper:
            return paperColor(for: name)
        }
    }

    private static func lightColor(for name: String) -> Color? {
        switch name {
        case "peach", "accent":
            return rgb(0x2C, 0x33, 0x3A)
        case "accentPressed":
            return rgb(0x1C, 0x22, 0x28)
        case "accentDeep", "calloutOn":
            return rgb(0x12, 0x17, 0x1C)
        case "accentMuted", "calloutFill":
            return rgb(0xE4, 0xE9, 0xEF)
        case "textHeader", "textBody":
            return rgb(0x1F, 0x28, 0x32)
        case "parmaviolet", "textMuted":
            return rgb(0x5C, 0x65, 0x70)
        case "darkNavy", "charcoalRaised":
            return rgb(0xF7, 0xF8, 0xFA)
        case "navy", "elevated", "secondaryFill":
            return rgb(0xEE, 0xF1, 0xF5)
        case "richBlack", "charcoalDeep", "moonlit":
            return rgb(0xE8, 0xEA, 0xED)
        case "steelBorder":
            return rgb(0xC5, 0xCC, 0xD4)
        case "steelBorderMuted":
            return rgb(0xAD, 0xB6, 0xBF)
        case "error", "dangerous":
            return rgb(0xB3, 0x26, 0x1E)
        default:
            return nil
        }
    }

    private static func midnightColor(for name: String) -> Color? {
        switch name {
        case "peach", "accent":
            return rgb(0x9B, 0x87, 0xF5)
        case "accentPressed":
            return rgb(0x6B, 0x55, 0xC4)
        case "accentDeep", "calloutOn":
            return rgb(0x0B, 0x08, 0x16)
        case "accentMuted", "calloutFill":
            return rgb(0x2C, 0x35, 0x45)
        case "textHeader":
            return rgb(0xEA, 0xE4, 0xFF)
        case "textBody":
            return rgb(0xC5, 0xCB, 0xD9)
        case "parmaviolet", "textMuted":
            return rgb(0x93, 0x9A, 0xAF)
        case "darkNavy", "charcoalRaised":
            return rgb(0x10, 0x18, 0x27)
        case "navy", "elevated", "secondaryFill":
            return rgb(0x17, 0x20, 0x32)
        case "richBlack", "charcoalDeep", "moonlit":
            return rgb(0x05, 0x06, 0x0B)
        case "steelBorder":
            return rgb(0x30, 0x38, 0x48)
        case "steelBorderMuted":
            return rgb(0x25, 0x2C, 0x38)
        case "error", "dangerous":
            return rgb(0xCF, 0x66, 0x79)
        default:
            return nil
        }
    }

    private static func rgb(_ red: Double, _ green: Double, _ blue: Double) -> Color {
        Color(red: red / 255, green: green / 255, blue: blue / 255)
    }

    /// Neon chalk on a blackboard.
    private static func cyberpunkColor(for name: String) -> Color? {
        switch name {
        case "peach", "accent":
            return rgb(0x5C, 0xE1, 0xFF)
        case "accentPressed":
            return rgb(0x38, 0xBE, 0xE0)
        case "accentDeep":
            return rgb(0x04, 0x10, 0x18)
        case "accentMuted", "calloutFill":
            return rgb(0x73, 0x26, 0x6A)
        case "calloutOn":
            return rgb(0xFF, 0xE3, 0xF7)
        case "textHeader":
            return rgb(0xED, 0xEF, 0xF2)
        case "textBody":
            return rgb(0xE3, 0xE7, 0xEC)
        case "parmaviolet", "textMuted":
            return rgb(0xAE, 0xB7, 0xC2)
        case "darkNavy", "charcoalRaised":
            return rgb(0x14, 0x19, 0x22)
        case "navy", "elevated", "secondaryFill":
            return rgb(0x1B, 0x22, 0x2D)
        case "richBlack", "charcoalDeep", "moonlit":
            return rgb(0x0B, 0x0D, 0x12)
        case "steelBorder":
            return rgb(0x4A, 0x56, 0x65)
        case "steelBorderMuted":
            return rgb(0x36, 0x42, 0x50)
        case "error", "dangerous":
            return rgb(0xFF, 0x6B, 0x78)
        default:
            return nil
        }
    }

    /// Colored pencil on paper.
    private static func paperColor(for name: String) -> Color? {
        switch name {
        case "peach", "accent":
            return rgb(0x00, 0x66, 0x7F)
        case "accentPressed":
            return rgb(0x0C, 0x71, 0x8C)
        case "accentDeep":
            return rgb(0x00, 0x5A, 0x70)
        case "accentMuted", "calloutFill":
            return rgb(0xF0, 0xCF, 0xE4)
        case "calloutOn":
            return rgb(0x5E, 0x09, 0x44)
        case "textHeader", "textBody":
            return rgb(0x20, 0x25, 0x2C)
        case "parmaviolet", "textMuted":
            return rgb(0x56, 0x5E, 0x68)
        case "darkNavy", "charcoalRaised":
            return rgb(0xEF, 0xEB, 0xE1)
        case "navy", "elevated", "secondaryFill":
            return rgb(0xEA, 0xE6, 0xDC)
        case "richBlack", "charcoalDeep", "moonlit":
            return rgb(0xF4, 0xF1, 0xEA)
        case "steelBorder":
            return rgb(0xA9, 0xA7, 0x9E)
        case "steelBorderMuted":
            return rgb(0xC2, 0xBE, 0xB2)
        case "error", "dangerous":
            return rgb(0xB8, 0x1C, 0x2B)
        default:
            return nil
        }
    }

    fileprivate init(name: String) {
        self.name = name
    }
}

public extension ColorAsset.SystemColor {
    @available(iOS 11.0, tvOS 11.0, watchOS 4.0, macOS 10.13, *)
    convenience init?(asset: ColorAsset) {
        let bundle = BundleToken.bundle
        #if os(iOS) || os(tvOS)
        self.init(named: asset.name, in: bundle, compatibleWith: nil)
        #elseif os(macOS)
        self.init(named: NSColor.Name(asset.name), bundle: bundle)
        #elseif os(watchOS)
        self.init(named: asset.name)
        #endif
    }
}

public struct ImageAsset {
    public fileprivate(set) var name: String

    #if os(macOS)
    public typealias UniversalImage = NSImage
    #elseif os(iOS) || os(tvOS) || os(watchOS)
    public typealias UniversalImage = UIImage
    #endif

    public var systemImage: UniversalImage {
        let bundle = BundleToken.bundle
        #if os(iOS) || os(tvOS)
        let image = UniversalImage(named: name, in: bundle, compatibleWith: nil)
        #elseif os(macOS)
        let name = NSImage.Name(self.name)
        let image = (bundle == .main) ? NSImage(named: name) : bundle.image(forResource: name)
        #elseif os(watchOS)
        let image = UniversalImage(named: name)
        #endif
        guard let result = image else {
            fatalError("Unable to load image asset named \(name).")
        }
        return result
    }

    public var image: Image {
        let bundle = BundleToken.bundle
        if ColorAsset.isDrawn, Self.unevenNames.contains(name), !Self.increasesContrast {
            return Image("sketch_\(name)", bundle: bundle)
        }
        return Image(name, bundle: bundle)
    }

    /// Icons that also come with a slightly uneven edge, for the two themes that are drawn by hand.
    static let unevenNames: Set<String> = [
        "about", "backup", "boxed_qr_code", "check", "checked", "chevron_left", "chevron_right", "copy",
        "double_check", "error", "failed", "hidden", "memo", "nhQrCode", "notifications", "piggy", "received",
        "security", "sent", "settings", "swipe", "transfer", "unchecked", "visible", "wallet"
    ]

    private static var increasesContrast: Bool {
        #if os(iOS) || os(tvOS)
        return UIAccessibility.isDarkerSystemColorsEnabled
        #else
        return false
        #endif
    }
}

public extension ImageAsset.UniversalImage {
    @available(macOS, deprecated,
    message: "This initializer is unsafe on macOS, please use the ImageAsset.image property")
    convenience init?(asset: ImageAsset) {
        #if os(iOS) || os(tvOS)
        let bundle = BundleToken.bundle
        self.init(named: asset.name, in: bundle, compatibleWith: nil)
        #elseif os(macOS)
        self.init(named: NSImage.Name(asset.name))
        #elseif os(watchOS)
        self.init(named: asset.name)
        #endif
    }
}

// swiftlint:disable convenience_type
private final class BundleToken {
    static let bundle: Bundle = {
        #if SWIFT_PACKAGE
        return Bundle.module
        #else
        return Bundle(for: BundleToken.self)
        #endif
    }()
}

// swiftlint:enable convenience_type
