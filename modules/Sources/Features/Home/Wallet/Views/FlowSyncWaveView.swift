import Combine
import Generated
import SwiftUI
import UIComponents

/// Flow graph mode, after the v0.3.5 braille cell: dots only, no enclosure.
/// Each sample is sixteen circles, two across and eight down. The top eight
/// follow download bytes per second and the bottom eight follow decrypt or
/// catch-up. A lead dot travels anticlockwise around each group and speeds
/// up when that side's packets are fast. The strip still shifts right to left.
struct FlowSyncWaveView: View {
    var scannedHeight: Int64
    var unifomr: Bool
    var statusMessage: String
    var isActive: Bool
    var downloadColor: Color = StealthTheme.Colors.primary
    var decryptColor: Color = StealthTheme.Colors.secondaryAccent
    var omrColor: Color = StealthTheme.Colors.onSecondaryContainer
    var axisColor: Color = StealthTheme.Colors.textMuted

    @State private var tracker = FlowStreamTracker()
    @State private var columns: [FlowStreamColumn] = []
    @State private var lastIngestMs: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isActive)) { timeline in
            Canvas { ctx, size in
                drawDots(in: ctx, size: size, columns: columns, now: timeline.date, reduceMotion: reduceMotion)
            }
            .onChange(of: timeline.date) { _, date in
                guard isActive else { return }
                let nowMs = date.timeIntervalSince1970 * 1000
                guard nowMs - lastIngestMs >= 200 else { return }
                lastIngestMs = nowMs
                columns = tracker.ingest(
                    scannedHeight: scannedHeight,
                    unifomr: unifomr,
                    statusMessage: statusMessage,
                    nowMs: nowMs
                )
            }
        }
        .frame(height: 59)
        .accessibilityLabel("Sync graph. Sixteen dots, eight download and eight decrypt, flowing right to left. The lead dot turns anticlockwise and speeds up with the packet rate.")
        .onAppear {
            guard isActive else { return }
            columns = tracker.ingest(
                scannedHeight: scannedHeight,
                unifomr: unifomr,
                statusMessage: statusMessage,
                nowMs: Date().timeIntervalSince1970 * 1000
            )
        }
        .onChange(of: isActive) { _, active in
            if !active {
                tracker.reset()
                columns = []
            }
        }
    }

    /// Anticlockwise walk around one 2×4 braille group, matching Flow's cell.
    private static let ring = [0, 1, 3, 5, 7, 6, 4, 2]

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
        let nowSec = now.timeIntervalSinceReferenceDate

        for (index, column) in columns.enumerated() {
            let x = (CGFloat(index) + 0.5) * pitchX
            let left = x - cellW / 2
            let downloadFilled = min(8, Int((column.download * 8).rounded()))
            let work = min(1, column.pedersen + column.unifomr)
            let workFilled = min(8, Int((work * 8).rounded()))
            let workColor = column.unifomr > column.pedersen ? omrColor : decryptColor

            for row in 0..<dotRows {
                for col in 0..<dotCols {
                    let downloadHalf = row < halfRows
                    let localRow = row % halfRows
                    let level = localRow * 2 + col
                    let filledCount = downloadHalf ? downloadFilled : workFilled
                    let color = downloadHalf ? downloadColor : workColor
                    let weight = downloadHalf ? column.download : work
                    let ringPos = Self.ring.firstIndex(of: level) ?? 0
                    let lead = reduceMotion ? 0 : Int(nowSec * (0.7 + weight * 9)) % 8
                    let behind = (lead - ringPos + 8) % 8
                    let filled = behind < filledCount
                    let isLead = ringPos == lead
                    let dotRadius = isLead ? radius * 1.55 : radius
                    let cx = left + cellW * (col == 0 ? 0.32 : 0.68)
                    let cy = inset + cellH * (CGFloat(row) + 0.5) / CGFloat(dotRows)
                    let dot = CGRect(x: cx - dotRadius, y: cy - dotRadius, width: dotRadius * 2, height: dotRadius * 2)
                    let circle = Path(ellipseIn: dot)
                    if filled || isLead {
                        ctx.fill(circle, with: .color(color))
                    } else {
                        ctx.stroke(circle, with: .color(color.opacity(0.55)), lineWidth: 1)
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
