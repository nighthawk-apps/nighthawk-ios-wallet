import Combine
import Generated
import SwiftUI
import UIComponents

/// Flow graph, in the active Nighthawk theme. Each column is sixteen dots.
/// Every dot is the same size. The newest column uses the theme color. Columns
/// that have stepped left are a solid darker shade of that color. How many of its
/// dots are solid follows bytes per second. The strip glides left once a second.
/// With `startupFlight` (default) it shows a light stepping fill from the first
/// frame until `scannedHeight` actually moves; see `FlowStreamTracker`.
struct FlowSyncWaveView: View {
    var scannedHeight: Int64
    var unifomr: Bool
    var statusMessage: String
    var isActive: Bool
    var startupFlight = true
    var downloadColor: Color = StealthTheme.Colors.primary
    var decryptColor: Color = StealthTheme.Colors.secondaryAccent
    var omrColor: Color = StealthTheme.Colors.onSecondaryContainer
    var axisColor: Color = StealthTheme.Colors.textMuted

    @State private var tracker = FlowStreamTracker()
    @State private var columns: [FlowStreamColumn] = []
    @State private var lastIngestSecond: Int = -1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isActive)) { timeline in
            Canvas { ctx, size in
                drawDots(in: ctx, size: size, columns: columns, now: timeline.date, reduceMotion: reduceMotion)
            }
            .onChange(of: timeline.date) { _, date in
                guard isActive else { return }
                let nowMs = date.timeIntervalSince1970 * 1000
                let second = Int(nowMs / 1000)
                guard second != lastIngestSecond else { return }
                lastIngestSecond = second
                columns = tracker.ingest(
                    scannedHeight: scannedHeight,
                    unifomr: unifomr,
                    statusMessage: statusMessage,
                    nowMs: nowMs,
                    startupFlight: startupFlight
                )
            }
        }
        .frame(height: 59)
        .accessibilityLabel("Sync graph in the current theme. Light outlines, a tint on columns that have moved left, and a solid fill for the live byte rate.")
        .onAppear {
            guard isActive else { return }
            let nowMs = Date().timeIntervalSince1970 * 1000
            lastIngestSecond = Int(nowMs / 1000)
            columns = tracker.ingest(
                scannedHeight: scannedHeight,
                unifomr: unifomr,
                statusMessage: statusMessage,
                nowMs: nowMs,
                startupFlight: startupFlight
            )
        }
        .onChange(of: isActive) { _, active in
            if !active {
                tracker.reset()
                columns = []
            }
        }
    }

    private func drawDots(
        in ctx: GraphicsContext,
        size: CGSize,
        columns: [FlowStreamColumn],
        now: Date,
        reduceMotion: Bool
    ) {
        let width = size.width
        let height = size.height
        guard width > 0, height > 0, !columns.isEmpty else { return }
        let dotCols = 2
        let dotRows = 8
        let halfRows = 4
        let inset: CGFloat = 2
        let pitchX = width / CGFloat(columns.count)
        let cellW = max(8, pitchX - 2)
        let cellH = height - inset * 2
        let radius = min(1.6, min(cellW * 0.14, cellH / CGFloat(dotRows) * 0.32))
        let frac = reduceMotion ? 0 : now.timeIntervalSince1970.truncatingRemainder(dividingBy: 1)
        let liveIndex = columns.count - 1
        let themeDownload = downloadColor
        let themeDecrypt = decryptColor
        let themeOmr = omrColor

        for (index, column) in columns.enumerated() {
            let x = (CGFloat(index) + 0.5 - frac) * pitchX
            guard x > -cellW, x < width + cellW else { continue }
            let downloadFilled = min(8, Int((column.download * 8).rounded()))
            let work = min(1, column.pedersen + column.unifomr)
            let workFilled = min(8, Int((work * 8).rounded()))
            let workColor = column.unifomr > column.pedersen ? themeOmr : themeDecrypt
            let live = index == liveIndex

            for row in 0..<dotRows {
                for col in 0..<dotCols {
                    let downloadHalf = row < halfRows
                    let localRow = row % halfRows
                    let outward = downloadHalf ? (halfRows - 1 - localRow) : localRow
                    let level = outward * 2 + col
                    let filledCount = downloadHalf ? downloadFilled : workFilled
                    let color = downloadHalf ? themeDownload : workColor
                    let cx = x + cellW * (col == 0 ? -0.18 : 0.18)
                    let cy = inset + cellH * (CGFloat(row) + 0.5) / CGFloat(dotRows)
                    let dot = CGRect(x: cx - radius, y: cy - radius, width: radius * 2, height: radius * 2)
                    let circle = Path(ellipseIn: dot)
                    if level < filledCount {
                        if live {
                            ctx.fill(circle, with: .color(color))
                        } else {
                            ctx.fill(circle, with: .color(color))
                            ctx.fill(circle, with: .color(.black.opacity(0.55)))
                        }
                    } else {
                        ctx.stroke(circle, with: .color(color.opacity(0.28)), lineWidth: 1)
                    }
                }
            }
        }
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
            .padding(.horizontal, 28)
            Text(unifomr ? "Download · Pedersen · UnifOMR" : "Download · Pedersen")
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
