//
//  Sketch.swift
//
//  The drawn look of two themes: Cyberpunk is neon chalk on a blackboard, Paper is
//  colored pencil on paper. All other themes have no sketch and keep their plain shapes.
//
//  There is one drawing rule. A path gets a small, seeded wobble and is stroked twice,
//  through one tile of grain. A fill is the same kind of tile over a flat, slightly
//  deeper shade, so that words never sit on a hole.
//

import Models
import SwiftUI
import UIKit

public struct Sketch: Equatable, Sendable {
    /// How a color is laid down: as a line, rubbed in like a solid button, or hatched.
    enum Texture: String {
        case grain
        case fill
        case hatch
    }

    /// The usual width of a drawn outline.
    public static let lineWidth: CGFloat = 1.6

    let look: NighthawkSetting.DrawnLook
    /// Increase Contrast is on: lines are straight and solid, and grain and drawings stay away.
    public let isPlain: Bool

    var isChalk: Bool { look == .chalk }

    /// A color with the grain of the current look. A plain sketch has the color alone.
    func paint(_ texture: Texture, _ color: Color) -> AnyShapeStyle {
        let ink = SketchInk(color)
        guard !isPlain, ink.alpha > 0, let tile = SketchTile.image(texture, look: look, ink: ink) else {
            // Without grain a hatched shape would be a full one, so its ground stays.
            return AnyShapeStyle(texture == .hatch ? Color.clear : color)
        }
        return AnyShapeStyle(ImagePaint(image: tile).opacity(ink.alpha))
    }

    /// The flat shade under a rubbed-in color: a little deeper for chalk, a little lighter for pencil.
    func under(_ color: Color) -> Color {
        let ink = SketchInk(color)
        if isChalk { return ink.mixed(with: 0, by: 0.14).color }
        return ink.mixed(with: 1, by: ink.luminance > 0.4 ? 0.28 : 0.06).color
    }
}

/// The sketch of the theme that is on, or nil when that theme has plain shapes.
@MainActor
@propertyWrapper
public struct CurrentSketch: DynamicProperty {
    @ObservedObject private var themes = NighthawkThemeController.shared
    @Environment(\.colorSchemeContrast) private var contrast

    public init() {}

    public var wrappedValue: Sketch? {
        themes.theme.drawnLook.map { Sketch(look: $0, isPlain: contrast == .increased) }
    }
}

/// The parts of a color.
struct SketchInk: Hashable {
    var red: CGFloat = 0
    var green: CGFloat = 0
    var blue: CGFloat = 0
    var alpha: CGFloat = 0

    init(_ color: Color) {
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
    }

    var color: Color { Color(red: red, green: green, blue: blue, opacity: alpha) }

    var luminance: CGFloat {
        func linear(_ part: CGFloat) -> CGFloat {
            part <= 0.03928 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// Moves every part toward `level`, which is 0 for black and 1 for white.
    func mixed(with level: CGFloat, by share: CGFloat) -> SketchInk {
        var mixed = self
        mixed.red += (level - red) * share
        mixed.green += (level - green) * share
        mixed.blue += (level - blue) * share
        return mixed
    }
}
