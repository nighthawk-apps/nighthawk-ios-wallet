import Combine
import Generated
import SwiftUI
import UIComponents

/// Dotted sync stream in the style of Flow v0.3.5: braille-like dots, download
/// above the axis and decrypt work below it. Colors come from the active
/// Nighthawk theme (Cyberpunk default is teal over pink).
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

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.2, paused: !isActive)) { timeline in
            Canvas { ctx, size in
                drawDots(in: ctx, size: size, columns: columns)
            }
            .onChange(of: timeline.date) { _, date in
                guard isActive else { return }
                columns = tracker.ingest(
                    scannedHeight: scannedHeight,
                    unifomr: unifomr,
                    statusMessage: statusMessage,
                    nowMs: date.timeIntervalSince1970 * 1000
                )
            }
        }
        .frame(height: 56)
        .accessibilityLabel("Sync stream. Download above the axis, Pedersen decrypt below.")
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

    private struct DotColumnSpec {
        let x: CGFloat
        let midY: CGFloat
        let rows: Int
        let pitchY: CGFloat
        let radius: CGFloat
    }

    private struct DotBarSpec {
        let upward: Bool
        let startRow: Int
        let count: Int
        let color: Color
    }

    private func drawDots(in ctx: GraphicsContext, size: CGSize, columns: [FlowStreamColumn]) {
        let width = size.width
        let height = size.height
        guard width > 0, height > 0, !columns.isEmpty else { return }
        let midY = height * 0.5
        let rows = 5
        let pitchX = width / CGFloat(columns.count)
        let pitchY = max(3, (height * 0.5 - 4) / CGFloat(rows))
        let radius = min(2.1, pitchX * 0.22)

        for (index, column) in columns.enumerated() {
            let x = (CGFloat(index) + 0.5) * pitchX
            var axis = Path()
            axis.addEllipse(in: CGRect(x: x - 1, y: midY - 1, width: 2, height: 2))
            ctx.fill(axis, with: .color(axisColor.opacity(0.45)))

            let columnSpec = DotColumnSpec(
                x: x,
                midY: midY,
                rows: rows,
                pitchY: pitchY,
                radius: radius
            )
            let downloadRows = Int((column.download * Double(rows)).rounded())
            let pedersenRows = Int((column.pedersen * Double(rows)).rounded())
            let omrRows = Int((column.unifomr * Double(rows)).rounded())

            fillDots(
                in: ctx,
                column: columnSpec,
                bar: DotBarSpec(upward: true, startRow: 0, count: downloadRows, color: downloadColor)
            )
            fillDots(
                in: ctx,
                column: columnSpec,
                bar: DotBarSpec(upward: false, startRow: 0, count: pedersenRows, color: decryptColor)
            )
            fillDots(
                in: ctx,
                column: columnSpec,
                bar: DotBarSpec(upward: false, startRow: pedersenRows, count: omrRows, color: omrColor)
            )
        }
    }

    private func fillDots(in ctx: GraphicsContext, column: DotColumnSpec, bar: DotBarSpec) {
        let start = max(0, bar.startRow)
        let end = min(column.rows, start + bar.count)
        guard end > start else { return }
        for row in start..<end {
            let distance = CGFloat(row + 1)
            let y = bar.upward ? column.midY - distance * column.pitchY : column.midY + distance * column.pitchY
            let alpha = 0.38 + 0.62 * (distance / CGFloat(column.rows))
            let rect = CGRect(
                x: column.x - column.radius,
                y: y - column.radius,
                width: column.radius * 2,
                height: column.radius * 2
            )
            ctx.fill(Path(ellipseIn: rect), with: .color(bar.color.opacity(alpha)))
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
