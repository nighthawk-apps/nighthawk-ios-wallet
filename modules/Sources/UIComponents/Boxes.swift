//
//  Boxes.swift
//
//  Boxes, lines and dots that the screens share. The two drawn themes draw them by hand.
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

    /// A solid pill in one color behind the content, like a small button or a count.
    /// - Parameter corner: The corner radius of the plain themes, or nil for a capsule.
    func nighthawkPill(fill: Color, corner: CGFloat? = nil) -> some View {
        background {
            DrawnOrPlain { sketch in
                SketchBox.loud(sketch, corner: 10, color: fill)
            } plain: {
                if let corner {
                    RoundedRectangle(cornerRadius: corner).fill(fill)
                } else {
                    Capsule().fill(fill)
                }
            }
        }
    }

    /// A quiet pill: a tint of one color, or its line in the two drawn themes.
    func nighthawkPill(tint: Color) -> some View {
        background {
            DrawnOrPlain { sketch in
                SketchBox(sketch: sketch, corner: 10, line: tint)
            } plain: {
                Capsule().fill(tint.opacity(0.15))
            }
        }
    }

    /// A pill that is only a line.
    func nighthawkPill(line: Color) -> some View {
        background {
            DrawnOrPlain { sketch in
                SketchBox(sketch: sketch, corner: 10, line: line)
            } plain: {
                Capsule().stroke(line, lineWidth: 1)
            }
        }
    }

    /// The box of a button that moves money, in the accent color.
    func moneyChip(isEnabled: Bool) -> some View {
        modifier(MoneyChip(isEnabled: isEnabled))
    }

    /// The box of a choice in a row of choices, drawn in the color of what is picked.
    func drawnChoice(_ sketch: Sketch, isPicked: Bool) -> some View {
        background {
            if isPicked {
                SketchBox(
                    sketch: sketch,
                    ground: sketch.under(StealthTheme.Colors.secondaryContainer),
                    rubbed: StealthTheme.Colors.secondaryContainer,
                    line: StealthTheme.Colors.secondaryAccent
                )
            } else {
                SketchBox(sketch: sketch, line: StealthTheme.Colors.border)
            }
        }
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

private struct MoneyChip: ViewModifier {
    @CurrentSketch private var sketch
    let isEnabled: Bool

    func body(content: Content) -> some View {
        let accent = StealthTheme.Colors.primary
        if let sketch {
            content.background {
                if isEnabled {
                    SketchBox.hatched(sketch, color: accent)
                } else {
                    SketchBox(
                        sketch: sketch,
                        ground: Asset.Colors.Nighthawk.navy.color,
                        line: Asset.Colors.Nighthawk.steelBorder.color
                    )
                }
            }
        } else {
            // Same selected-chip shape as Chat channels and direct messages.
            content.nighthawkBox(
                8,
                style: .continuous,
                fill: accent.opacity(isEnabled ? 0.38 : 0.18),
                line: accent.opacity(isEnabled ? 0.55 : 0.28)
            )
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

/// The dot that says how a connection is. The two drawn themes put a ring around a large one.
public struct StatusDot: View {
    let color: Color
    let size: CGFloat

    public init(color: Color, size: CGFloat) {
        self.color = color
        self.size = size
    }

    public var body: some View {
        DrawnOrPlain { sketch in
            SketchDotView(sketch: sketch, color: color, hasRing: size >= 12)
        } plain: {
            Circle()
                .fill(color)
        }
        .frame(width: size, height: size)
    }
}

/// One digit of a PIN: filled once it is typed.
public struct PinDot: View {
    let isFilled: Bool

    public init(isFilled: Bool) {
        self.isFilled = isFilled
    }

    public var body: some View {
        DrawnOrPlain { sketch in
            if isFilled {
                SketchDotView(sketch: sketch, color: Asset.Colors.Nighthawk.peach.color)
            } else {
                SketchStroke(sketch: sketch, figure: .ring, color: Asset.Colors.Nighthawk.parmaviolet.color)
            }
        } plain: {
            Circle()
                .fill(
                    isFilled
                        ? Asset.Colors.Nighthawk.peach.color
                        : Asset.Colors.Nighthawk.steelBorder.color
                )
        }
        .frame(width: 14, height: 14)
    }
}

/// The dot of one page in a row of pages. The open page has a ring as well, so color is not its only sign.
public struct PageDot: View {
    let isOpen: Bool

    public init(isOpen: Bool) {
        self.isOpen = isOpen
    }

    public var body: some View {
        DrawnOrPlain { sketch in
            SketchDotView(
                sketch: sketch,
                color: isOpen ? Asset.Colors.Nighthawk.peach.color : Asset.Colors.Nighthawk.steelBorder.color,
                hasRing: isOpen
            )
            .padding(isOpen ? 1 : 3)
        } plain: {
            Circle()
                .strokeBorder(
                    isOpen ? Asset.Colors.Nighthawk.parmaviolet.color : .clear,
                    lineWidth: 3
                )
                .background(
                    Circle()
                        .fill(isOpen ? Asset.Colors.Nighthawk.peach.color : Asset.Colors.Nighthawk.textMuted.color)
                        .frame(width: 10, height: 10)
                )
        }
        .frame(width: 16, height: 16)
    }
}

/// The short, thick stroke that marks the open tab.
public struct SketchMark: View {
    let sketch: Sketch
    let axis: Axis

    public init(_ sketch: Sketch, axis: Axis) {
        self.sketch = sketch
        self.axis = axis
    }

    public var body: some View {
        SketchStroke(sketch: sketch, figure: .rule(axis), color: StealthTheme.Colors.primary, width: 4)
    }
}

/// A ring around the initial of a name.
public struct SketchRing: View {
    let sketch: Sketch
    let color: Color

    public init(_ sketch: Sketch, color: Color) {
        self.sketch = sketch
        self.color = color
    }

    public var body: some View {
        SketchStroke(sketch: sketch, figure: .ring, color: color)
            .padding(Sketch.lineWidth / 2)
    }
}

/// One step of a path: a tick when it is over, a ring with a dot while it lasts, a ring before that.
public struct SketchStep: View {
    public enum State {
        case done
        case now
        case ahead
    }

    let sketch: Sketch
    let state: State
    let color: Color

    public init(_ sketch: Sketch, state: State, color: Color) {
        self.sketch = sketch
        self.state = state
        self.color = color
    }

    public var body: some View {
        ZStack {
            if state == .done {
                SketchStroke(sketch: sketch, figure: .tick, color: color, width: 2.4)
                    .frame(width: 14, height: 14)
            } else {
                SketchStroke(sketch: sketch, figure: .ring, color: color, width: 1.8)
                    .frame(width: 14, height: 14)
            }
            if state == .now {
                SketchDotView(sketch: sketch, color: color)
                    .frame(width: 7, height: 7)
            }
        }
        .frame(width: 20, height: 20)
    }
}

/// The four corners of the square that a code should be in.
public struct SketchCorners: View {
    let sketch: Sketch
    let color: Color

    public init(_ sketch: Sketch, color: Color) {
        self.sketch = sketch
        self.color = color
    }

    public var body: some View {
        Canvas { context, area in
            let side = min(area.width, area.height)
            let (near, reach) = (CGFloat(3), side / 4)
            let far = side - near
            let corners = [
                [CGPoint(x: near, y: reach), CGPoint(x: near, y: near), CGPoint(x: reach, y: near)],
                [CGPoint(x: side - reach, y: near), CGPoint(x: far, y: near), CGPoint(x: far, y: reach)],
                [CGPoint(x: far, y: side - reach), CGPoint(x: far, y: far), CGPoint(x: side - reach, y: far)],
                [CGPoint(x: reach, y: far), CGPoint(x: near, y: far), CGPoint(x: near, y: side - reach)]
            ]
            for (index, corner) in corners.enumerated() {
                // Two strokes to a corner, because one would round it off.
                let down = sketch.line(from: corner[0], to: corner[1], salt: index)
                let across = sketch.line(from: corner[1], to: corner[2], salt: index + 4)
                context.draw(down, sketch, color: color, width: 5)
                context.draw(across, sketch, color: color, width: 5)
            }
        }
    }
}
