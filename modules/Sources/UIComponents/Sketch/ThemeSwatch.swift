//
//  ThemeSwatch.swift
//
//  Four strokes on the ground of a drawn theme, under its name in the theme list.
//

import Models
import SwiftUI

/// Only the two drawn themes show swatches, for themselves and for each other.
public struct ThemeSwatch: View {
    @CurrentSketch private var current
    let theme: NighthawkSetting.Theme

    public init(theme: NighthawkSetting.Theme) {
        self.theme = theme
    }

    public var body: some View {
        if let current, theme != .default, let look = theme.drawnLook {
            let sketch = Sketch(look: look, isPlain: current.isPlain)
            let colors = look.swatch
            SketchBox(sketch: sketch, corner: 4, ground: colors.ground, line: colors.line)
                .overlay {
                    HStack(spacing: 12) {
                        ForEach(colors.strokes.indices, id: \.self) { index in
                            SketchStroke(
                                sketch: sketch,
                                figure: .scribble([.bottomLeading, UnitPoint(x: 0.38, y: 0), UnitPoint(x: 0.54, y: 1), .topTrailing]),
                                color: colors.strokes[index],
                                width: 2.6,
                                salt: index
                            )
                            .frame(width: 24, height: 9)
                        }
                    }
                }
                .frame(width: 144, height: 22)
                .padding(.top, 4)
                .accessibilityHidden(true)
        }
    }
}

private extension NighthawkSetting.DrawnLook {
    struct Swatch {
        let ground: Color
        let line: Color
        let strokes: [Color]
    }

    var swatch: Swatch {
        switch self {
        case .chalk:
            Swatch(
                ground: Color(red: 0x0B / 255, green: 0x0D / 255, blue: 0x12 / 255),
                line: Color(red: 0x4A / 255, green: 0x56 / 255, blue: 0x65 / 255),
                strokes: [
                    Color(red: 0x5C / 255, green: 0xE1 / 255, blue: 0xFF / 255),
                    Color(red: 0xFF / 255, green: 0x6A / 255, blue: 0xD5 / 255),
                    Color(red: 0x5C / 255, green: 0xFF / 255, blue: 0x9D / 255),
                    Color(red: 0xFF / 255, green: 0xB8 / 255, blue: 0x4D / 255)
                ]
            )
        case .pencil:
            Swatch(
                ground: Color(red: 0xF4 / 255, green: 0xF1 / 255, blue: 0xEA / 255),
                line: Color(red: 0xA9 / 255, green: 0xA7 / 255, blue: 0x9E / 255),
                strokes: [
                    Color(red: 0x00 / 255, green: 0x66 / 255, blue: 0x7F / 255),
                    Color(red: 0xA8 / 255, green: 0x10 / 255, blue: 0x7A / 255),
                    Color(red: 0x0B / 255, green: 0x6E / 255, blue: 0x3D / 255),
                    Color(red: 0x8A / 255, green: 0x50 / 255, blue: 0x00 / 255)
                ]
            )
        }
    }
}
