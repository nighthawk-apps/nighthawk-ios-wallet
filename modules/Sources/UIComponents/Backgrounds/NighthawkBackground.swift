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
    private let scene: SketchScene

    /// - Parameter scene: What a drawn theme shows on its ground. Plain themes have one color.
    public init(_ scene: SketchScene = .bare) {
        self.scene = scene
    }

    public var body: some View {
        if let sketch {
            SketchGround(sketch: sketch, scene: scene)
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
    var scene: SketchScene = .bare

    public func body(content: Content) -> some View {
        if suppressNestedBackground {
            content
        } else {
            ZStack {
                NighthawkScreenBackdrop(scene)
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
    func applyNighthawkBackground(_ scene: SketchScene = .bare) -> some View {
        self.modifier(NighthawkBackgroundModifier(scene: scene))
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
