//
//  DaoArt.swift
//  Home
//
//  The pictures of the DAO screens: a DAO's star sign, the vote dial, the vote
//  bar and the path of a proposal. `DaoVisuals.swift` decides what they show.
//

import Generated
import SDKSynchronizer
import SwiftUI
import UIComponents

private enum Ink {
    // Read each time: a stored color would stay when the theme changes.
    static var accent: Color { Asset.Colors.Nighthawk.peach.color }
    static var bright: Color { Asset.Colors.Nighthawk.textHeader.color }
    static var muted: Color { Asset.Colors.Nighthawk.parmaviolet.color }
    static var track: Color { Asset.Colors.Nighthawk.steelBorder.color }
    static var sky: Color { Asset.Colors.Nighthawk.navy.color }
    /// The yes share decides nothing before the quorum is reached, so it stays dim until then.
    static func strength(_ tally: ProposalTally) -> Double { tally.turnoutPercent < 100 ? 0.45 : 1 }
}

/// The constellation computed from a DAO's id.
struct StarSignView: View {
    private let sign: DaoStarSign
    private let size: CGFloat
    @CurrentSketch private var sketch

    init(bulla: String, size: CGFloat = 52) {
        sign = DaoStarSign(id: bulla)
        self.size = size
    }

    var body: some View {
        Canvas { context, area in
            let unit = min(area.width, area.height)
            let stars = sign.stars.map { CGPoint(x: $0.x * unit, y: $0.y * unit) }
            func dot(_ center: CGPoint, _ radius: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
            }
            for (index, line) in sign.lines.enumerated() {
                if let sketch {
                    let drawn = sketch.line(from: stars[line.from], to: stars[line.to], salt: index)
                    context.draw(drawn, sketch, color: Ink.accent.opacity(0.7), width: 1.2)
                    continue
                }
                var path = Path()
                path.move(to: stars[line.from])
                path.addLine(to: stars[line.to])
                context.stroke(path, with: .color(Ink.accent.opacity(0.6)), lineWidth: unit * 0.015)
            }
            for (index, star) in stars.enumerated() {
                if index == sign.bright {
                    context.fill(dot(star, unit * 0.1), with: .color(Ink.accent.opacity(0.35)))
                    context.fill(dot(star, unit * 0.055), with: .color(Ink.bright))
                } else {
                    context.fill(dot(star, unit * 0.035), with: .color(Ink.accent))
                }
            }
        }
        .frame(width: size, height: size)
        .background(Circle().fill(Ink.sky))
        .overlay {
            DrawnOrPlain { sketch in
                SketchRing(sketch, color: Ink.track)
            } plain: {
                Circle().strokeBorder(Ink.track, lineWidth: 1)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The vote as one line: yes from the start, no from the end, and the pass mark.
struct VoteBar: View {
    let tally: ProposalTally
    @CurrentSketch private var sketch

    var body: some View {
        if let sketch {
            drawnBar(sketch)
        } else {
            plainBar
        }
    }

    /// One line with two strokes: yes is thick, no is thin, so they differ without color too.
    private func drawnBar(_ sketch: Sketch) -> some View {
        Canvas { context, area in
            let middle = area.height / 2
            let thick: CGFloat = 8
            let (start, end) = (thick / 2, area.width - thick / 2)
            func draw(from: CGFloat, to: CGFloat, color: Color, width: CGFloat) {
                guard to > from else { return }
                let line = sketch.line(from: CGPoint(x: from, y: middle), to: CGPoint(x: to, y: middle))
                context.draw(line, sketch, color: color, width: width)
            }
            draw(from: start, to: end, color: Ink.track, width: 3)
            if tally.hasVotes {
                let split = start + (end - start) * tally.yesPercent / 100
                draw(from: split, to: end, color: Ink.muted, width: 4)
                draw(from: start, to: split, color: Ink.accent, width: thick)
            }
            let needed = area.width * tally.neededPercent / 100
            let notch = sketch.line(from: CGPoint(x: needed, y: 1), to: CGPoint(x: needed, y: area.height - 1))
            context.draw(notch, sketch, color: Ink.bright, width: 2.4)
        }
        .frame(height: 16)
        .flipsForRightToLeftLayoutDirection(true)
        .accessibilityHidden(true)
    }

    private var plainBar: some View {
        GeometryReader { area in
            let width = area.size.width
            let yes = tally.hasVotes ? width * tally.yesPercent / 100 : 0
            ZStack(alignment: .leading) {
                Capsule().fill(Ink.track).frame(height: 8)
                HStack(spacing: 0) {
                    Rectangle().fill(Ink.accent).frame(width: yes)
                    Rectangle().fill(tally.hasVotes ? Ink.muted.opacity(0.55) : .clear)
                }
                .frame(height: 8)
                .clipShape(Capsule())
                .opacity(Ink.strength(tally))
                Rectangle()
                    .fill(Ink.bright)
                    .frame(width: 2, height: 16)
                    .offset(x: width * tally.neededPercent / 100 - 1)
            }
        }
        .frame(height: 16)
        .accessibilityHidden(true)
    }
}

/// The vote dial. Outer marks: voting time left, one for each 4-hour window.
/// Inner ring: the yes share, with a notch where the proposal passes.
struct VoteDial: View {
    let phase: DaoProposalPhase
    let tally: ProposalTally?
    let durationWindows: Int64
    @CurrentSketch private var sketch

    var body: some View {
        ZStack {
            if let sketch {
                drawnRings(sketch)
            } else {
                clock
                Circle().inset(by: 25).stroke(Ink.track, lineWidth: 11)
            }
            if let tally {
                if tally.hasVotes, sketch == nil {
                    ring(from: 0, to: tally.yesPercent / 100, inset: 25)
                        .stroke(Ink.accent.opacity(Ink.strength(tally)), lineWidth: 11)
                }
                Capsule()
                    .fill(Ink.bright)
                    .frame(width: 3, height: 22)
                    .offset(y: -67)
                    .rotationEffect(.degrees(tally.neededPercent * 3.6))
            }
            numbers
        }
        .frame(width: 184, height: 184)
        // A clock and a ring turn the same way in every language.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    private func drawnRings(_ sketch: Sketch) -> some View {
        Canvas { context, area in
            let center = CGPoint(x: area.width / 2, y: area.height / 2)
            let outer = min(area.width, area.height) / 2
            let clock = DaoClockMarks(durationWindows: durationWindows, phase: phase)
            let step = 1 / Double(clock.marks)
            let gap = clock.marks == 1 ? 0 : min(0.016, step / 4)
            for index in 0..<clock.marks {
                let lit = index >= clock.marks - clock.left
                context.drawArc(
                    sketch,
                    at: center,
                    radius: outer - 7,
                    from: Double(index) * step + gap / 2,
                    to: Double(index + 1) * step - gap / 2,
                    width: 6,
                    color: lit ? StealthTheme.Colors.flowOmr : Ink.track
                )
            }
            context.drawArc(sketch, at: center, radius: outer - 25, from: 0, to: 1, width: 11, color: Ink.track)
            if let tally, tally.hasVotes {
                context.drawArc(
                    sketch,
                    at: center,
                    radius: outer - 25,
                    from: 0,
                    to: tally.yesPercent / 100,
                    width: 11,
                    color: Ink.accent.opacity(Ink.strength(tally))
                )
            }
        }
    }

    private var clock: some View {
        let clock = DaoClockMarks(durationWindows: durationWindows, phase: phase)
        let step = 1 / Double(clock.marks)
        let gap = clock.marks == 1 ? 0 : min(0.016, step / 4)
        return ForEach(0..<clock.marks, id: \.self) { index in
            // Time runs out clockwise: the marks that are left end at the top.
            let lit = index >= clock.marks - clock.left
            ring(from: Double(index) * step + gap / 2, to: Double(index + 1) * step - gap / 2, inset: 7)
                .stroke(lit ? StealthTheme.Colors.flowOmr : Ink.track, lineWidth: 6)
        }
    }

    private var numbers: some View {
        VStack(spacing: 2) {
            Text(tally.flatMap { $0.hasVotes ? "\(ProposalTally.percentText($0.yesPercent))%" : nil } ?? "–")
                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 28))
                .foregroundColor(Ink.bright)
            if let tally {
                Text("/ \(ProposalTally.percentText(tally.neededPercent))%")
                    .font(.custom(FontFamily.PulpDisplay.regular.name, size: 13))
                    .foregroundColor(Ink.muted)
            }
        }
    }

    private func ring(from: Double, to: Double, inset: CGFloat) -> some Shape {
        Circle().inset(by: inset).trim(from: from, to: to).rotation(.degrees(-90))
    }

    private var label: String {
        let standing = DaoStanding(phase, tally).text
        guard let tally, tally.hasVotes else { return standing }
        let share = L10n.Nighthawk.DaoHub.voteShare(
            ProposalTally.percentText(tally.yesPercent),
            ProposalTally.percentText(tally.neededPercent)
        )
        return "\(share). \(standing)"
    }
}

/// Proposed, voting, result, paid.
struct ProposalPath: View {
    let phase: DaoProposalPhase
    let tally: ProposalTally?

    private var steps: [String] {
        [
            L10n.Nighthawk.DaoHub.stepProposed,
            L10n.Nighthawk.DaoHub.voting,
            L10n.Nighthawk.DaoHub.stepResult,
            L10n.Nighthawk.DaoHub.phasePaid
        ]
    }

    var body: some View {
        let current = phase.pathStep
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, title in
                VStack(spacing: 6) {
                    HStack(spacing: 0) {
                        line(visible: index > 0, reached: index <= current)
                        dot(index, current)
                        line(visible: index < steps.count - 1, reached: index < current)
                    }
                    .frame(height: 20)
                    Text(title)
                        .font(.custom(FontFamily.PulpDisplay.medium.name, size: 12))
                        .foregroundColor(index == current ? Ink.bright : Ink.muted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(index == current ? .isSelected : [])
            }
        }
    }

    private func line(visible: Bool, reached: Bool) -> some View {
        let color = visible ? (reached ? Ink.accent : Ink.track) : .clear
        return Rectangle()
            .fill(color)
            .frame(height: 2)
            .drawnRule(color, width: 2)
    }

    private func dot(_ index: Int, _ current: Int) -> some View {
        let lost = index == current && DaoStanding(phase, tally) == .failed
        return DrawnOrPlain { sketch in
            SketchStep(
                sketch,
                state: index < current ? .done : (index == current ? .now : .ahead),
                color: index > current ? Ink.track : (lost ? Ink.muted : Ink.accent)
            )
        } plain: {
            Circle()
                .fill(index > current ? Color.clear : (lost ? Ink.muted : Ink.accent))
                .overlay(Circle().strokeBorder(index > current ? Ink.track : .clear, lineWidth: 2))
                .frame(width: 12, height: 12)
                .background(
                    Circle()
                        .fill(index == current && !lost ? Ink.accent.opacity(0.3) : .clear)
                        .frame(width: 20, height: 20)
                )
        }
    }
}
