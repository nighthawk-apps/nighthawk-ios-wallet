//
//  SketchViews.swift
//
//  Boxes, lines and dots drawn by hand, for use inside the components of this module.
//

import Generated
import SwiftUI

/// What a drawn line looks like in the frame that it gets.
enum SketchFigure: Equatable {
    case box(corner: CGFloat)
    /// A line along the middle, from side to side or from top to bottom.
    case rule(Axis)
    case ring
    case tick
    /// A line through points, given as shares of the frame.
    case scribble([UnitPoint])

    func line(in rect: CGRect, sketch: Sketch, salt: Int) -> SketchLine {
        switch self {
        case let .box(corner):
            return sketch.box(in: rect, corner: corner, salt: salt)
        case .rule(.horizontal):
            return sketch.line(
                from: CGPoint(x: rect.minX, y: rect.midY),
                to: CGPoint(x: rect.maxX, y: rect.midY),
                salt: salt
            )
        case .rule(.vertical):
            return sketch.line(
                from: CGPoint(x: rect.midX, y: rect.minY),
                to: CGPoint(x: rect.midX, y: rect.maxY),
                salt: salt
            )
        case .ring:
            let radius = min(rect.width, rect.height) / 2
            return sketch.ring(at: CGPoint(x: rect.midX, y: rect.midY), radius: radius, salt: salt)
        case .tick:
            let tick = [UnitPoint(x: 0.2, y: 0.5), UnitPoint(x: 0.42, y: 0.76), UnitPoint(x: 0.86, y: 0.14)]
            return sketch.line(through: tick.placed(in: rect), salt: salt)
        case let .scribble(points):
            return sketch.line(through: points.placed(in: rect), salt: salt)
        }
    }
}

private extension [UnitPoint] {
    func placed(in rect: CGRect) -> [CGPoint] {
        map { CGPoint(x: rect.minX + rect.width * $0.x, y: rect.minY + rect.height * $0.y) }
    }
}

/// One pass of a drawn line.
private struct SketchPass: Shape {
    let sketch: Sketch
    let figure: SketchFigure
    let salt: Int
    let isSecond: Bool

    func path(in rect: CGRect) -> Path {
        let line = figure.line(in: rect, sketch: sketch, salt: salt)
        return isSecond ? line.second ?? Path() : line.first
    }
}

/// A drawn line through the grain.
struct SketchStroke: View {
    let sketch: Sketch
    let figure: SketchFigure
    let color: Color
    var width: CGFloat = Sketch.lineWidth
    var dash: [CGFloat] = []
    var salt = 0

    var body: some View {
        let paint = sketch.paint(.grain, color)
        ZStack {
            SketchPass(sketch: sketch, figure: figure, salt: salt, isSecond: false)
                .stroke(paint, style: .sketch(width, dash: dash))
            // The passes of a dashed line would fill each other's gaps.
            if dash.isEmpty && !sketch.isPlain {
                SketchPass(sketch: sketch, figure: figure, salt: salt, isSecond: true)
                    .stroke(paint, style: .sketch(width * SketchLine.secondWidth))
                    .opacity(SketchLine.secondOpacity)
            }
        }
    }
}

private struct SketchArea: Shape {
    let sketch: Sketch
    let corner: CGFloat

    func path(in rect: CGRect) -> Path {
        sketch.area(in: rect, corner: corner)
    }
}

private struct SketchDot: Shape {
    let sketch: Sketch

    func path(in rect: CGRect) -> Path {
        sketch.dot(at: CGPoint(x: rect.midX, y: rect.midY), radius: min(rect.width, rect.height) / 2)
    }
}

/// A box with a flat ground, a color rubbed over it and a line around it. Each part can be left out.
struct SketchBox: View {
    let sketch: Sketch
    var corner: CGFloat = 8
    var ground: Color?
    var rubbed: Color?
    var texture: Sketch.Texture = .fill
    var line: Color?
    var width: CGFloat = Sketch.lineWidth
    var dash: [CGFloat] = []

    var body: some View {
        ZStack {
            if let ground {
                SketchArea(sketch: sketch, corner: corner).fill(ground)
            }
            if let rubbed {
                SketchArea(sketch: sketch, corner: corner).fill(sketch.paint(texture, rubbed))
            }
            if let line {
                SketchStroke(sketch: sketch, figure: .box(corner: corner), color: line, width: width, dash: dash)
            }
        }
    }

    /// Solid, like the main button of a screen.
    static func loud(_ sketch: Sketch, corner: CGFloat = 8, color: Color) -> SketchBox {
        SketchBox(sketch: sketch, corner: corner, ground: sketch.under(color), rubbed: color)
    }

    /// Hatched with a line around it, one step below a solid button.
    static func hatched(_ sketch: Sketch, corner: CGFloat = 8, color: Color) -> SketchBox {
        SketchBox(
            sketch: sketch,
            corner: corner,
            ground: color.opacity(0.14),
            rubbed: color.opacity(0.3),
            texture: .hatch,
            line: color
        )
    }
}

/// A filled dot, with a ring around it when there is room for one.
struct SketchDotView: View {
    let sketch: Sketch
    let color: Color
    var hasRing = false

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            ZStack {
                SketchDot(sketch: sketch)
                    .fill(color)
                    .padding(hasRing ? size * 0.14 : 0)
                if hasRing {
                    SketchStroke(sketch: sketch, figure: .ring, color: color, width: 1.4)
                        .padding(-size * 0.11)
                }
            }
        }
    }
}

// MARK: - One look or the other

/// `drawn` in the two drawn themes, `plain` in all others.
public struct DrawnOrPlain<Drawn: View, Plain: View>: View {
    @CurrentSketch private var sketch
    private let drawn: (Sketch) -> Drawn
    private let plain: () -> Plain

    public init(
        @ViewBuilder drawn: @escaping (Sketch) -> Drawn,
        @ViewBuilder plain: @escaping () -> Plain
    ) {
        self.drawn = drawn
        self.plain = plain
    }

    public var body: some View {
        if let sketch {
            drawn(sketch)
        } else {
            plain()
        }
    }
}
