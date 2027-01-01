//
//  AppearancePreferenceTests.swift
//  stealthTests
//
//  Dark default appearance, persistence, preferredColorScheme mapping, and
//  backward-compatible Stealth / "dark" theme loading.
//

@testable import Generated
@testable import Models
import SwiftUI
@testable import UIComponents
import UserDefaults
import UserPreferencesStorage
import XCTest

final class AppearancePreferenceTests: XCTestCase {
    private var defaults: UserDefaults!
    private var storage: UserPreferencesStorage!

    override func setUp() {
        super.setUp()
        let suite = "AppearancePreferenceTests"
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: suite)
        storage = UserPreferencesStorage(
            icon: .default,
            defaultTheme: .dark,
            currency: .off,
            selectedScreenMode: .keepOn,
            selectedSyncNotificationFrequency: .off,
            biometricsEnabled: false,
            bandit: false,
            firstSync: true,
            useCustomLightwalletd: false,
            selectedCustomLightwalletdServer: nil,
            userDefaults: .live(userDefaults: defaults)
        )
    }

    func testFreshInstallDefaultsToDarkAppearance() {
        XCTAssertEqual(NighthawkSetting.Appearance.default, .dark)
        XCTAssertEqual(NighthawkSetting.Theme.storedDefault, .dark)
        XCTAssertEqual(storage.theme, .dark)
        XCTAssertEqual(NighthawkSetting.Appearance.from(theme: storage.theme), .dark)
    }

    func testAppearancePersistsDarkLightAndSystem() {
        storage.setTheme(NighthawkSetting.Appearance.light.theme)
        XCTAssertEqual(storage.theme, .light)
        XCTAssertEqual(defaults.string(forKey: "darkfiTheme"), "light")

        storage.setTheme(NighthawkSetting.Appearance.system.theme)
        XCTAssertEqual(storage.theme, .default)
        XCTAssertEqual(defaults.string(forKey: "darkfiTheme"), "default")

        storage.setTheme(NighthawkSetting.Appearance.dark.theme)
        XCTAssertEqual(storage.theme, .dark)
        XCTAssertEqual(defaults.string(forKey: "darkfiTheme"), "dark")
    }

    func testAppearanceMapsToPreferredColorScheme() {
        XCTAssertEqual(NighthawkSetting.Appearance.dark.preferredColorScheme, .dark)
        XCTAssertEqual(NighthawkSetting.Appearance.light.preferredColorScheme, .light)
        XCTAssertNil(NighthawkSetting.Appearance.system.preferredColorScheme)

        XCTAssertEqual(NighthawkSetting.Theme.dark.preferredColorScheme, .dark)
        XCTAssertEqual(NighthawkSetting.Theme.light.preferredColorScheme, .light)
        XCTAssertNil(NighthawkSetting.Theme.default.preferredColorScheme)
        XCTAssertEqual(NighthawkSetting.Theme.cyberpunk.preferredColorScheme, .dark)
        XCTAssertEqual(NighthawkSetting.Theme.midnight.preferredColorScheme, .dark)
        XCTAssertEqual(NighthawkSetting.Theme.paper.preferredColorScheme, .light)
    }

    @MainActor
    func testThemeControllerPreferredColorSchemeFollowsStoredAppearance() {
        let shared = NighthawkThemeController.shared.theme
        defer { _ = NighthawkThemeController(stored: shared, systemIsDark: true) }

        let dark = NighthawkThemeController(stored: .dark, systemIsDark: false)
        XCTAssertEqual(dark.preferredColorScheme, .dark)
        XCTAssertEqual(dark.theme, .dark)

        let light = NighthawkThemeController(stored: .light, systemIsDark: true)
        XCTAssertEqual(light.preferredColorScheme, .light)
        XCTAssertEqual(light.theme, .light)

        let systemLight = NighthawkThemeController(stored: .default, systemIsDark: false)
        XCTAssertNil(systemLight.preferredColorScheme)
        XCTAssertEqual(systemLight.theme, .paper)

        let systemDark = NighthawkThemeController(stored: .default, systemIsDark: true)
        XCTAssertNil(systemDark.preferredColorScheme)
        XCTAssertEqual(systemDark.theme, .cyberpunk)
    }

    func testDarkAndStealthStoredValuesBothLoadAsStealthTheme() {
        defaults.set("dark", forKey: "darkfiTheme")
        XCTAssertEqual(storage.theme, .dark)
        XCTAssertEqual(NighthawkSetting.Theme(rawValue: "dark"), .dark)

        defaults.set("stealth", forKey: "darkfiTheme")
        XCTAssertEqual(storage.theme, .dark)
        XCTAssertEqual(NighthawkSetting.Theme(rawValue: "stealth"), .dark)
        XCTAssertEqual(NighthawkSetting.Theme.dark.rawValue, "dark")
        XCTAssertEqual(NighthawkSetting.Theme.dark.label, L10n.Nighthawk.SettingsTab.Display.Theme.dark)
        XCTAssertEqual(L10n.Nighthawk.SettingsTab.Display.Theme.dark, "Stealth")
    }

    func testUnknownStoredThemeFallsBackToDark() {
        defaults.set("neon", forKey: "darkfiTheme")
        XCTAssertEqual(storage.theme, .dark)
    }
}

@MainActor
final class LightThemeContrastTests: XCTestCase {
    private static let smallText: CGFloat = 4.5

    private var themeBefore: NighthawkSetting.Theme!

    override func setUp() async throws {
        try await super.setUp()
        themeBefore = NighthawkThemeController.currentTheme
    }

    override func tearDown() async throws {
        _ = NighthawkThemeController(stored: themeBefore, systemIsDark: true)
        try await super.tearDown()
    }

    @MainActor
    func testLightPalettePassesSmallTextContrastOnPrimarySurfaces() {
        _ = NighthawkThemeController(stored: .light, systemIsDark: false)
        typealias Colors = StealthTheme.Colors
        let grounds = [
            "ground": Colors.backgroundStart,
            "card": Colors.surface,
            "raised": Colors.surfaceVariant,
            "tab": Asset.Colors.Nighthawk.navy.color
        ]
        let texts = [
            "header": Asset.Colors.Nighthawk.textHeader.color,
            "body": Asset.Colors.Nighthawk.textBody.color,
            "muted": Colors.textMuted,
            "label": Asset.Colors.Nighthawk.parmaviolet.color,
            "accent": Colors.primary,
            "error": Asset.Colors.Nighthawk.error.color,
            "success": Colors.statusSuccess,
            "warning": Colors.statusWarning,
            "danger": Colors.statusDanger
        ]
        for (ground, fill) in grounds {
            for (name, text) in texts {
                checkContrast("\(name) on \(ground)", text, on: fill)
            }
        }
        checkContrast("main button", Colors.onPrimary, on: Colors.primary)
        checkContrast("tab selected", Asset.Colors.Nighthawk.peach.color, on: Asset.Colors.Nighthawk.navy.color)
        checkContrast("tab unselected", Asset.Colors.Nighthawk.textHeader.color, on: Asset.Colors.Nighthawk.navy.color)
    }

    private func checkContrast(_ name: String, _ text: Color, on ground: Color) {
        let levels = [SketchInk(text).luminance + 0.05, SketchInk(ground).luminance + 0.05]
        let contrast = (levels.max() ?? 0) / (levels.min() ?? 1)
        XCTAssertGreaterThanOrEqual(contrast, Self.smallText, name)
    }
}
