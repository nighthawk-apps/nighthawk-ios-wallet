//
//  SketchLine.swift
//
//  The paths of the drawn themes. All lengths are in points.
//

import SwiftUI

/// One drawn line: the path and the second, thinner pass over it.
public struct SketchLine {
    static let secondWidth: CGFloat = 0.6
    static let secondOpacity: Double = 0.7

    let first: Path
    let second: Path?
}

/// Numbers that stay the same for a shape of one size, so a line doesn't move when the screen draws again.
struct SketchRandom {
    private var state: UInt64

    init(_ parts: CGFloat..., salt: Int) {
        state = parts.reduce(UInt64(truncatingIfNeeded: salt &* 7919 &+ 17)) { seed, part in
            let whole = part.isFinite ? Int(min(max(part, -100_000), 100_000).rounded()) : 0
            return seed &* 31 &+ UInt64(truncatingIfNeeded: whole)
        }
    }

    /// The next number from 0 to 1.
    mutating func next() -> CGFloat {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        mixed ^= mixed >> 31
        return CGFloat(mixed >> 11) / CGFloat(1 << 53)
    }

    /// The next number around 0, at most `reach` / 2 away.
    mutating func around(_ reach: CGFloat) -> CGFloat {
        (next() - 0.5) * reach
    }
}

// MARK: - Figures

public extension Sketch {
    /// The outline of a box.
    func box(in rect: CGRect, corner: CGFloat, salt: Int = 0) -> SketchLine {
        let radius = min(corner, rect.width / 2, rect.height / 2)
        if isPlain { return SketchLine(first: Path(roundedRect: rect, cornerRadius: radius), second: nil) }
        var random = SketchRandom(rect.width, rect.height, salt: salt)
        return SketchLine(
            first: boxPoints(in: rect, radius: radius, over: 14).wobbled(by: 0.55, every: 9, &random).smoothPath(),
            second: boxPoints(in: rect, radius: radius, over: 9).wobbled(by: 0.7, every: 9, &random).smoothPath()
        )
    }

    /// The closed shape that a fill covers.
    func area(in rect: CGRect, corner: CGFloat, salt: Int = 0) -> Path {
        let radius = min(corner, rect.width / 2, rect.height / 2)
        if isPlain { return Path(roundedRect: rect, cornerRadius: radius) }
        var random = SketchRandom(rect.width, rect.height, salt: salt + 1)
        var path = boxPoints(in: rect, radius: radius, over: 0).wobbled(by: 0.6, every: 9, &random).smoothPath()
        path.closeSubpath()
        return path
    }

    /// A line from one point to another, like a divider.
    func line(from start: CGPoint, to end: CGPoint, salt: Int = 0) -> SketchLine {
        if isPlain { return SketchLine(first: [start, end].smoothPath(), second: nil) }
        let long = CGVector(dx: end.x - start.x, dy: end.y - start.y)
        let length = max(hypot(long.dx, long.dy), 1)
        var random = SketchRandom(long.dx, long.dy, salt: salt)

        func pass(short: CGFloat, by amount: CGFloat) -> Path {
            let head = random.next() * short / length
            let tail = random.next() * short / length
            let ends = [
                CGPoint(x: start.x + long.dx * head, y: start.y + long.dy * head),
                CGPoint(x: end.x - long.dx * tail, y: end.y - long.dy * tail)
            ]
            return ends.wobbled(by: amount, every: 14, &random).smoothPath()
        }
        return SketchLine(first: pass(short: 4, by: 0.45), second: pass(short: 8, by: 0.6))
    }

    /// A line through all points, like a tick or a scribble.
    func line(through points: [CGPoint], salt: Int = 0) -> SketchLine {
        if isPlain { return SketchLine(first: points.straightPath(), second: nil) }
        var random = SketchRandom(CGFloat(points.count), salt: salt)
        return SketchLine(
            first: points.wobbled(by: 0.5, every: 9, &random).smoothPath(),
            second: points.wobbled(by: 0.8, every: 9, &random).smoothPath()
        )
    }

    /// A ring that runs a little past its own start, the way a hand closes a circle.
    func ring(at center: CGPoint, radius: CGFloat, salt: Int = 0) -> SketchLine {
        if isPlain { return SketchLine(first: circle(at: center, radius: radius), second: nil) }
        var random = SketchRandom(radius, salt: salt)
        let start = random.next() * 360
        let count = 20
        let points = (0...count).map { index in
            let angle = (start + CGFloat(index) * 384 / CGFloat(count)) * .pi / 180
            let reach = radius + random.around(0.6)
            return CGPoint(x: center.x + reach * cos(angle), y: center.y + reach * sin(angle))
        }
        return SketchLine(first: points.smoothPath(), second: nil)
    }

    /// The filled dot of a picked choice, not quite round.
    func dot(at center: CGPoint, radius: CGFloat, salt: Int = 0) -> Path {
        if isPlain { return circle(at: center, radius: radius) }
        var random = SketchRandom(radius, salt: salt)
        let count = 9
        let points = (0..<count).map { index in
            let angle = CGFloat(index) * 2 * .pi / CGFloat(count)
            let reach = radius * (1 + random.around(0.1))
            return CGPoint(x: center.x + reach * cos(angle), y: center.y + reach * sin(angle))
        }
        var path = Path()
        path.move(to: points[0])
        for index in 0..<count {
            path.addCurve(
                points[(index + count - 1) % count],
                points[index],
                points[(index + 1) % count],
                points[(index + 2) % count]
            )
        }
        path.closeSubpath()
        return path
    }

    private func circle(at center: CGPoint, radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    /// The corners of a rounded box, from a third of the top side around to a little past the start.
    private func boxPoints(in rect: CGRect, radius: CGFloat, over: CGFloat) -> [CGPoint] {
        let start = rect.minX + rect.width * 0.3
        let corners = [
            (CGPoint(x: rect.maxX - radius, y: rect.minY + radius), CGFloat(-90)),
            (CGPoint(x: rect.maxX - radius, y: rect.maxY - radius), CGFloat(0)),
            (CGPoint(x: rect.minX + radius, y: rect.maxY - radius), CGFloat(90)),
            (CGPoint(x: rect.minX + radius, y: rect.minY + radius), CGFloat(180))
        ]
        let bends = corners.flatMap { center, from in
            (0...4).map { step in
                let angle = (from + CGFloat(step) * 22.5) * .pi / 180
                return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
            }
        }
        return [CGPoint(x: start, y: rect.minY)] + bends + [CGPoint(x: start + over, y: rect.minY)]
    }
}

// MARK: - Points

private extension [CGPoint] {
    /// Adds a slow drift of at most a point or so: each step keeps most of the last one.
    func wobbled(by amount: CGFloat, every step: CGFloat, _ random: inout SketchRandom) -> [CGPoint] {
        var dense: [CGPoint] = []
        for (start, end) in zip(self, dropFirst()) {
            let parts = Swift.max(1, Int((hypot(end.x - start.x, end.y - start.y) / step).rounded()))
            for part in 0..<parts {
                let share = CGFloat(part) / CGFloat(parts)
                dense.append(CGPoint(x: start.x + (end.x - start.x) * share, y: start.y + (end.y - start.y) * share))
            }
        }
        if let last { dense.append(last) }

        var drift = CGPoint.zero
        return dense.map { point in
            drift.x = drift.x * 0.72 + random.around(amount * 1.5)
            drift.y = drift.y * 0.72 + random.around(amount * 1.5)
            return CGPoint(x: point.x + drift.x, y: point.y + drift.y)
        }
    }

    /// A smooth curve through all points.
    func smoothPath() -> Path {
        var path = Path()
        guard let first else { return path }
        path.move(to: first)
        for index in 0..<(count - 1) {
            path.addCurve(
                self[Swift.max(index - 1, 0)],
                self[index],
                self[index + 1],
                self[Swift.min(index + 2, count - 1)]
            )
        }
        return path
    }

    func straightPath() -> Path {
        Path { $0.addLines(self) }
    }
}

private extension Path {
    /// Goes on from `start` to `end`, bent by the points before and after them.
    mutating func addCurve(_ before: CGPoint, _ start: CGPoint, _ end: CGPoint, _ after: CGPoint) {
        addCurve(
            to: end,
            control1: CGPoint(x: start.x + (end.x - before.x) / 6, y: start.y + (end.y - before.y) / 6),
            control2: CGPoint(x: end.x - (after.x - start.x) / 6, y: end.y - (after.y - start.y) / 6)
        )
    }
}

// MARK: - Canvas

public extension GraphicsContext {
    /// Strokes a line through the grain. The second pass is thinner and a little lighter.
    func draw(_ line: SketchLine, _ sketch: Sketch, color: Color, width: CGFloat = Sketch.lineWidth) {
        let ink = GraphicsContext.Shading.style(sketch.paint(.grain, color))
        stroke(line.first, with: ink, style: .sketch(width))
        guard let second = line.second else { return }
        var lighter = self
        lighter.opacity *= SketchLine.secondOpacity
        lighter.stroke(second, with: ink, style: .sketch(width * SketchLine.secondWidth))
    }

    /// Fills a shape: a flat color that always covers, with the same color rubbed over it.
    func fill(_ shape: Path, _ sketch: Sketch, color: Color) {
        fill(shape, with: .color(sketch.under(color)))
        fill(shape, with: .style(sketch.paint(.fill, color)))
    }

    /// One short dab, a little tilted, like the marks of the sync timeline.
    func drawDab(_ sketch: Sketch, at center: CGPoint, length: CGFloat, width: CGFloat, color: Color) {
        var dab = Path()
        dab.move(to: CGPoint(x: center.x - length / 2, y: center.y + width * 0.14))
        dab.addLine(to: CGPoint(x: center.x + length / 2, y: center.y - width * 0.14))
        stroke(dab, with: .style(sketch.paint(.grain, color)), style: .sketch(width))
    }

    func draw(_ arc: SketchArc, _ sketch: Sketch, color: Color) {
        let path = arc.path
        // A flat, lighter arc under the grain keeps a share readable where the grain is thin.
        stroke(path, with: .color(color.opacity(sketch.isPlain ? 1 : 0.5)), lineWidth: arc.width)
        if !sketch.isPlain {
            stroke(path, with: .style(sketch.paint(.grain, color)), lineWidth: arc.width)
        }
    }
}

/// Part of a ring, `start` and `end` as shares of the way around, clockwise from the top.
public struct SketchArc {
    let center: CGPoint
    let radius: CGFloat
    let start: Double
    let end: Double
    let width: CGFloat

    public init(center: CGPoint, radius: CGFloat, start: Double = 0, end: Double = 1, width: CGFloat) {
        self.center = center
        self.radius = radius
        self.start = start
        self.end = end
        self.width = width
    }

    var path: Path {
        var arc = Path()
        arc.addArc(
            center: center,
            radius: radius,
            startAngle: .degrees(start * 360 - 90),
            endAngle: .degrees(end * 360 - 90),
            clockwise: false
        )
        return arc
    }
}

extension StrokeStyle {
    static func sketch(_ width: CGFloat, dash: [CGFloat] = []) -> StrokeStyle {
        StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: dash)
    }
}
