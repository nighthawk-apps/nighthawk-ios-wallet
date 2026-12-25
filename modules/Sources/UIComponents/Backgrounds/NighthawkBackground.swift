//
//  NighthawkBackground.swift
//  stealth
//
//  Created by Matthew Watt on 3/22/23.
//

import Generated
import SwiftUI

private struct NighthawkSuppressNestedBackgroundKey: EnvironmentKey {
    static let defaultValue = false
}

public extension EnvironmentValues {
    /// When true, `applyNighthawkBackground()` is skipped so nested home tab
    /// screens do not install full-screen backgrounds that block the tab bar.
    var nighthawkSuppressNestedBackground: Bool {
        get { self[NighthawkSuppressNestedBackgroundKey.self] }
        set { self[NighthawkSuppressNestedBackgroundKey.self] = newValue }
    }
}

public struct NighthawkScreenBackdrop: View {
    @CurrentSketch private var sketch

    public init() {}

    public var body: some View {
        if let sketch {
            SketchGround(sketch: sketch)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        } else {
            Asset.Colors.Nighthawk.darkNavy.color
                .ignoresSafeArea()
        }
    }
}

public struct NighthawkBackgroundModifier: ViewModifier {
    @Environment(\.nighthawkSuppressNestedBackground) private var suppressNestedBackground

    public func body(content: Content) -> some View {
        if suppressNestedBackground {
            content
        } else {
            ZStack {
                NighthawkScreenBackdrop()
                    .allowsHitTesting(false)
                content
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

public extension View {
    /// Adds a Vertical Linear Gradient with the default Colors of VLinearGradient.
    /// Supports both Light and Dark Mode
    func applyNighthawkBackground() -> some View {
        self.modifier(NighthawkBackgroundModifier())
    }

    /// The ground of a drawn theme, for a screen that has the color of the system in the plain themes.
    func drawnGround() -> some View {
        background {
            DrawnOrPlain { _ in
                NighthawkScreenBackdrop()
            } plain: {
                EmptyView()
            }
        }
    }
}
