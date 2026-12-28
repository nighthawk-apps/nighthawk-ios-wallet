//
//  DrawnThemeTests.swift
//  stealthTests
//
//  Cyberpunk and Paper are drawn by hand. Their text must stay readable, and their pictures must be in the app.
//

@testable import Generated
@testable import Home
@testable import Models
import SwiftUI
@testable import UIComponents
import UIKit
import XCTest

@MainActor
final class DrawnThemeTests: XCTestCase {
    /// The least contrast for small text.
    private static let smallText: CGFloat = 4.5

    private var themeBefore: NighthawkSetting.Theme!

    override func setUp() async throws {
        try await super.setUp()
        themeBefore = NighthawkThemeController.currentTheme
    }

    override func tearDown() async throws {
        turnOn(themeBefore)
        try await super.tearDown()
    }

    func testOnlyCyberpunkAndPaperAreDrawn() {
        let drawn = NighthawkSetting.Theme.allCases.filter { $0.drawnLook != nil }
        XCTAssertEqual(drawn, [.default, .cyberpunk, .paper])
    }

    func testChalkTextIsReadable() {
        checkContrast(of: .cyberpunk, look: .chalk, nicks: ChatNickColor.chalkPeers)
    }

    func testPencilTextIsReadable() {
        checkContrast(of: .paper, look: .pencil, nicks: ChatNickColor.pencilPeers)
    }

    func testAllPicturesLoad() {
        let shared = ["grain", "fill", "hatch", "street", "street-wide", "street-top", "trail", "wing", "failed", "empty"]
        for name in shared + ["board", "dust"] {
            XCTAssertNotNil(SketchFile.image(name, look: .chalk), name)
        }
        for name in shared + ["paper"] {
            XCTAssertNotNil(SketchFile.image(name, look: .pencil), name)
        }
    }

    /// iPhone, iPhone on its side, both screens of an iPhone Duo, iPad, and iPad in a narrow split.
    func testTheStreetCoversEveryWindow() throws {
        let windows = [(402, 874), (874, 402), (590, 820), (820, 590), (744, 800), (1024, 1366), (1366, 1024), (375, 1024)]
        for (width, height) in windows {
            let window = CGRect(x: 0, y: 0, width: width, height: height)
            let fit = SketchStreetFit(window: window.size)
            let image = try XCTUnwrap(SketchFile.image(fit.drawing, look: .chalk))
            let frame = fit.frame(for: image.size)
            XCTAssertTrue(frame.insetBy(dx: -0.01, dy: -0.01).contains(window), "\(width) x \(height)")
            XCTAssertEqual(frame.width / frame.height, image.size.width / image.size.height, accuracy: 0.001)
        }
    }

    func testOnlyPhonesKeepTheStreetInACorner() {
        XCTAssertFalse(SketchStreetFit(window: CGSize(width: 402, height: 874)).isWideWindow)
        XCTAssertFalse(SketchStreetFit(window: CGSize(width: 375, height: 667)).isWideWindow)
        XCTAssertTrue(SketchStreetFit(window: CGSize(width: 744, height: 800)).isWideWindow)
        XCTAssertTrue(SketchStreetFit(window: CGSize(width: 1024, height: 1366)).isWideWindow)
        XCTAssertTrue(SketchStreetFit(window: CGSize(width: 1366, height: 1024)).isWideWindow)
    }

    func testDrawnIconsLoad() {
        for name in ImageAsset.unevenNames {
            XCTAssertNotNil(UIImage(asset: ImageAsset(name: "sketch_\(name)")), name)
        }
    }

    // MARK: - Helpers

    private func turnOn(_ theme: NighthawkSetting.Theme) {
        _ = NighthawkThemeController(stored: theme, systemIsDark: true)
    }

    /// Checks every text color of the theme on each ground it stands on.
    private func checkContrast(of theme: NighthawkSetting.Theme, look: NighthawkSetting.DrawnLook, nicks: [Color]) {
        typealias Colors = StealthTheme.Colors
        turnOn(theme)
        let grounds = [
            "ground": Colors.backgroundStart,
            "card": Colors.surface,
            "raised": Colors.surfaceVariant
        ]
        var texts = [
            "header": Asset.Colors.Nighthawk.textHeader.color,
            "body": Asset.Colors.Nighthawk.textBody.color,
            "muted": Colors.textMuted,
            "label": Asset.Colors.Nighthawk.parmaviolet.color,
            "accent": Colors.primary,
            "error": Asset.Colors.Nighthawk.error.color,
            "dangerous": Colors.dangerous,
            "success": Colors.statusSuccess,
            "warning": Colors.statusWarning,
            "danger": Colors.statusDanger
        ]
        for (index, nick) in nicks.enumerated() {
            texts["nick \(index)"] = nick
        }
        for (ground, fill) in grounds {
            for (name, text) in texts {
                checkContrast("\(name) on \(ground)", text, on: fill)
            }
        }

        let sketch = Sketch(look: look, isPlain: false)
        let onColor = [
            ("main button", Colors.onPrimary, Colors.primary),
            ("delete button", Colors.onDanger, Colors.statusDanger),
            ("picked chip", Colors.onSecondaryContainer, Colors.secondaryContainer),
            ("callout", Asset.Colors.Nighthawk.calloutOn.color, Asset.Colors.Nighthawk.calloutFill.color)
        ]
        for (name, text, fill) in onColor {
            checkContrast(name, text, on: fill)
            checkContrast("\(name), thin grain", text, on: sketch.under(fill))
        }
    }

    private func checkContrast(_ name: String, _ text: Color, on ground: Color) {
        let levels = [SketchInk(text).luminance + 0.05, SketchInk(ground).luminance + 0.05]
        let contrast = (levels.max() ?? 0) / (levels.min() ?? 1)
        XCTAssertGreaterThanOrEqual(contrast, Self.smallText, name)
    }
}
