import Combine
import Generated
import SwiftUI
import UIComponents

/// Sync activity as a scrolling timeline in the active Nighthawk theme, styled after
/// the `flow` network monitor: one dot column per 100 ms, oldest on the left
/// and now on the right. Network download grows up from a dashed midline; sync work
/// (trial decryption, Merkle hashing and UnifOMR) grows down from it. Each half is
/// scaled to its own peak over the window. Columns glide left between samples and
/// the newest column is brightest. With `startupFlight` (default) a tinted scan
/// sweeps the midline until `scannedHeight` moves; it never fills, so it cannot be
/// mistaken for work. `showRates` shows the header rates; chat turns it off because
/// its progress is not bytes. See `FlowStreamTracker`.
struct FlowSyncWaveView: View {
    var scannedHeight: Int64
    var unifomr: Bool
    var statusMessage: String
    var isActive: Bool
    var startupFlight = true
    var showRates = true
    var networkColor: Color = StealthTheme.Colors.flowNetwork
    var decryptColor: Color = StealthTheme.Colors.flowDecrypt
    var treeColor: Color = StealthTheme.Colors.flowTree
    var omrColor: Color = StealthTheme.Colors.flowOmr

    @State private var tracker = FlowStreamTracker()
    @State private var grid = FlowStreamTracker().snapshot()
    @State private var lastIngestStep: Int = -1
    @State private var lastSampleTime: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @CurrentSketch private var sketch

    private static let sidePadding: CGFloat = 12
    private static let graphHeight: CGFloat = 60
    private static let dotRows = 4
    /// Column pitch range; the window spreads across the full width within it.
    private static let minPitch: CGFloat = 5
    private static let maxPitch: CGFloat = 12
    private static let midlineGap: CGFloat = 8
    private static let emptyAlpha = 0.22
    private static let emptyDabAlpha = 0.16
    private static let oldAlpha = 0.78
    private static let scanAlpha = 0.55
    private static let scanTail = 4
    private static let scanColumnsPerSecond = 14.0
    private static let labelAlpha = 0.6

    var body: some View {
        VStack(spacing: 2) {
            if showRates {
                let latest = tracker.recentRates()
                HStack {
                    Text("↓ \(Self.formatRate(latest.network))").foregroundStyle(networkColor)
                    Spacer()
                    Text(L10n.Nighthawk.FlowSync.notesRate(Int(latest.decrypt.rounded()))).foregroundStyle(decryptColor)
                }
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
            }
            TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !isActive || reduceMotion)) { timeline in
                Canvas { ctx, size in
                    drawTimeline(in: ctx, size: size, now: timeline.date)
                }
                .onChange(of: timeline.date) { _, date in
                    ingestIfNewStep(date)
                }
            }
            .frame(height: Self.graphHeight)
            HStack {
                Text("-\(FlowStreamTracker.windowSeconds)s")
                Spacer()
                Text(L10n.Nighthawk.FlowSync.now)
            }
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(networkColor.opacity(Self.labelAlpha))
        }
        .padding(.horizontal, Self.sidePadding)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.Nighthawk.FlowSync.description)
        .onAppear { ingestIfNewStep(Date()) }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { date in
            // Reduced motion pauses the timeline; still read the height once a second.
            guard reduceMotion else { return }
            ingestIfNewStep(date)
        }
        .onChange(of: isActive) { _, active in
            if !active {
                tracker.reset()
                grid = tracker.snapshot()
            }
        }
    }

    private func ingestIfNewStep(_ date: Date) {
        guard isActive else { return }
        let now = date.timeIntervalSince1970
        let step = Int(now * 1000 / FlowStreamTracker.columnMs)
        guard step != lastIngestStep else { return }
        lastIngestStep = step
        let advancesBefore = tracker.advances
        defer {
            // Glide only when a column was added; an idle reading leaves the timeline still.
            if tracker.advances != advancesBefore { lastSampleTime = now }
        }
        grid = tracker.ingest(
            scannedHeight: scannedHeight,
            unifomr: unifomr,
            statusMessage: statusMessage,
            nowMs: now * 1000,
            startupFlight: startupFlight
        )
    }

    /// `2 KB/s`-style rate.
    static func formatRate(_ bytesPerSecond: Double) -> String {
        if bytesPerSecond >= 1024 * 1024 {
            return String(format: "%.1f MB/s", bytesPerSecond / (1024 * 1024))
        }
        if bytesPerSecond >= 1024 {
            return "\(Int((bytesPerSecond / 1024).rounded())) KB/s"
        }
        return "\(Int(bytesPerSecond.rounded())) B/s"
    }

    private func drawMidline(in ctx: GraphicsContext, width: CGFloat, y: CGFloat) {
        let start = CGPoint(x: 0, y: y)
        let end = CGPoint(x: width, y: y)
        if let sketch {
            ctx.draw(sketch.line(from: start, to: end), sketch, color: StealthTheme.Colors.border, width: 1.2)
            return
        }
        var midline = Path()
        midline.move(to: start)
        midline.addLine(to: end)
        ctx.stroke(midline, with: .color(networkColor.opacity(0.35)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
    }

    private func drawTimeline(in ctx: GraphicsContext, size: CGSize, now: Date) {
        let width = size.width
        let height = size.height
        guard width > 0, height > 0 else { return }
        let seconds = now.timeIntervalSince1970
        let all = tracker.columns()
        let pitch = min(Self.maxPitch, max(Self.minPitch, width / CGFloat(max(1, all.count))))
        let rowPitch = (height - Self.midlineGap) / CGFloat(2 * Self.dotRows)
        let radius = min(pitch, rowPitch) * 0.32
        let midY = height / 2
        let count = min(all.count, max(1, Int(width / pitch)))
        let shown = Array(all.suffix(count))
        // Glide one column left after each active reading, then hold until the next one.
        let step = FlowStreamTracker.columnMs / 1000
        let sinceSample = reduceMotion ? 0 : CGFloat(min(1, max(0, (seconds - lastSampleTime) / step)))
        let rightX = width - pitch / 2
        let flight = grid.flight
        let scanHead: Int? = flight.map { step in
            reduceMotion ? step * count / FlowStreamTracker.dots
                : Int(seconds * Self.scanColumnsPerSecond) % count
        }

        drawMidline(in: ctx, width: width, y: midY)

        for (index, column) in shown.enumerated() {
            let age = shown.count - 1 - index
            let x = rightX - (CGFloat(age) + sinceSample) * pitch
            if x < -pitch / 2 { continue }
            let newest = age == 0
            let upDots = Int((column.network * Double(Self.dotRows) - 1e-4).rounded(.up))
            let downDots = Int((column.work * Double(Self.dotRows) - 1e-4).rounded(.up))
            var scanned = 0.0
            if let head = scanHead {
                let behind = (head - (count - 1 - age) + count) % count
                if behind < Self.scanTail {
                    scanned = Self.scanAlpha * (1 - Double(behind) / Double(Self.scanTail))
                }
            }
            for row in 0..<Self.dotRows {
                let offsetY = Self.midlineGap / 2 + rowPitch * (CGFloat(row) + 0.5)
                let halves = [
                    FlowDotHalf(color: networkColor, filled: row < upDots && flight == nil, y: midY - offsetY),
                    FlowDotHalf(color: decryptColor, filled: row < downDots && flight == nil, y: midY + offsetY)
                ]
                for half in halves {
                    let color = half.color
                    let filled = half.filled
                    let y = half.y
                    if let sketch {
                        // Short dabs of chalk or pencil instead of dots.
                        let alpha = filled ? (newest ? 1 : Self.oldAlpha) : (row == 0 ? scanned : 0)
                        ctx.drawDab(
                            sketch,
                            at: CGPoint(x: x, y: y),
                            length: pitch * 0.36,
                            width: min(rowPitch * 0.5, pitch * 0.46),
                            color: alpha > 0
                                ? color.opacity(alpha)
                                : StealthTheme.Colors.textMuted.opacity(Self.emptyDabAlpha)
                        )
                        continue
                    }
                    let dotRadius = filled && newest ? radius * 1.15 : radius
                    let dot = Path(
                        ellipseIn: CGRect(
                            x: x - dotRadius,
                            y: y - dotRadius,
                            width: dotRadius * 2,
                            height: dotRadius * 2
                        )
                    )
                    if filled {
                        ctx.fill(dot, with: .color(color.opacity(newest ? 1 : Self.oldAlpha)))
                    } else if row == 0, scanned > 0 {
                        ctx.fill(dot, with: .color(color.opacity(scanned)))
                    } else {
                        ctx.stroke(dot, with: .color(color.opacity(Self.emptyAlpha)), lineWidth: 1)
                    }
                }
            }
        }

        // "now" cursor just right of the newest column.
        let blink = reduceMotion ? 1 : 0.55 + 0.45 * sin(seconds / 1.2 * 2 * .pi)
        var cursor = Path()
        cursor.move(to: CGPoint(x: width - 1, y: midY - height * 0.3))
        cursor.addLine(to: CGPoint(x: width - 1, y: midY + height * 0.3))
        ctx.stroke(cursor, with: .color(networkColor.opacity(blink)), lineWidth: 1.5)
    }
}

#if DEBUG
/// Standalone host so a simulator launch can show the stream on the active theme.
public struct FlowSyncStreamPreview: View {
    @State private var height: Int64 = 0
    @State private var unifomr = true

    public init() {}

    public var body: some View {
        VStack(spacing: 12) {
            Text("Sync")
                .font(StealthTheme.Body.bodyMedium)
                .foregroundStyle(StealthTheme.Colors.textHeader)
            FlowSyncWaveView(
                scannedHeight: height,
                unifomr: unifomr,
                statusMessage: unifomr ? "UnifOMR 2/2 fetching" : "Trial decryption",
                isActive: true
            )
            .padding(.horizontal, 16)
            Text("Network above · decryption and tree below")
                .font(StealthTheme.Body.bodySmall)
                .foregroundStyle(StealthTheme.Colors.textMuted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .stealthBackground()
        .onReceive(Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()) { _ in
            height += Int64.random(in: 0...6)
        }
    }
}
#endif

/// One half (above or below the midline) of a dot column cell.
private struct FlowDotHalf {
    let color: Color
    let filled: Bool
    let y: CGFloat
}
