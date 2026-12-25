//
//  Boxes.swift
//
//  Boxes and lines that the screens share. The two drawn themes draw them by hand.
//

import Generated
import SwiftUI

public extension View {
    /// A rounded box behind the content, and a line at its edge.
    /// - Parameters:
    ///   - isLineInside: The line lies inside the edge, or else half over it. A drawn line always follows the edge.
    ///   - drawnCorner: Another corner radius for the two drawn themes.
    ///   - drawnLine: Another line for the two drawn themes, for boxes that the plain themes leave without one.
    func nighthawkBox(
        _ corner: CGFloat,
        style: RoundedCornerStyle = .circular,
        fill: Color? = nil,
        line: Color? = nil,
        lineWidth: CGFloat = 1,
        dash: [CGFloat] = [],
        isLineInside: Bool = true,
        drawnCorner: CGFloat? = nil,
        drawnLine: Color? = nil
    ) -> some View {
        modifier(
            NighthawkBox(
                corner: corner,
                style: style,
                fill: fill,
                line: line,
                lineWidth: lineWidth,
                dash: dash,
                isLineInside: isLineInside,
                drawnCorner: drawnCorner ?? corner,
                drawnLine: drawnLine ?? line
            )
        )
    }

    /// In the two drawn themes, a drawn line takes the place of this one.
    func drawnRule(
        _ color: Color = StealthTheme.Colors.border,
        axis: Axis = .horizontal,
        width: CGFloat = 1.4
    ) -> some View {
        modifier(DrawnRule(color: color, axis: axis, width: width))
    }
}

private struct NighthawkBox: ViewModifier {
    @CurrentSketch private var sketch
    let corner: CGFloat
    let style: RoundedCornerStyle
    let fill: Color?
    let line: Color?
    let lineWidth: CGFloat
    let dash: [CGFloat]
    let isLineInside: Bool
    let drawnCorner: CGFloat
    let drawnLine: Color?

    func body(content: Content) -> some View {
        content
            .background {
                if let fill {
                    if let sketch {
                        SketchBox(sketch: sketch, corner: drawnCorner, ground: fill)
                    } else {
                        RoundedRectangle(cornerRadius: corner, style: style).fill(fill)
                    }
                }
            }
            .overlay {
                if let sketch {
                    if let drawnLine {
                        SketchBox(
                            sketch: sketch,
                            corner: drawnCorner,
                            line: drawnLine,
                            width: lineWidth > 1 ? 2.2 : Sketch.lineWidth,
                            dash: dash.isEmpty ? [] : [6, 5]
                        )
                        .allowsHitTesting(false)
                    }
                } else if let line {
                    if isLineInside {
                        RoundedRectangle(cornerRadius: corner, style: style)
                            .strokeBorder(line, style: StrokeStyle(lineWidth: lineWidth, dash: dash))
                    } else {
                        RoundedRectangle(cornerRadius: corner, style: style)
                            .stroke(line, style: StrokeStyle(lineWidth: lineWidth, dash: dash))
                    }
                }
            }
    }
}

private struct DrawnRule: ViewModifier {
    @CurrentSketch private var sketch
    let color: Color
    let axis: Axis
    let width: CGFloat

    func body(content: Content) -> some View {
        if let sketch {
            content
                .hidden()
                .overlay {
                    SketchStroke(sketch: sketch, figure: .rule(axis), color: color, width: width)
                }
        } else {
            content
        }
    }
}
