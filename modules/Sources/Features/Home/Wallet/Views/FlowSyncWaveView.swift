import Combine
import Generated
import SwiftUI
import UIComponents

/// Sync flow grid in the active Nighthawk theme: four rows (network, decrypt,
/// tree, UnifOMR) of eight dots, each row in its theme color. A dot is empty (a
/// light outline), tinted (the row's held peak) or filled (its current rate).
/// Levels ease between the once-a-second samples, the next dot fades in as a row
/// climbs, and the leading filled dot breathes. With `startupFlight` (default) a
/// tinted scan sweeps the rows until `scannedHeight` moves; it never fills, so it
/// cannot be mistaken for work. See `FlowStreamTracker`.
struct FlowSyncWaveView: View {
    var scannedHeight: Int64
    var unifomr: Bool
    var statusMessage: String
    var isActive: Bool
    var startupFlight = true
    var networkColor: Color = StealthTheme.Colors.primary
    var decryptColor: Color = StealthTheme.Colors.secondaryAccent
    var treeColor: Color = StealthTheme.Colors.statusSuccess
    var omrColor: Color = StealthTheme.Colors.statusWarning

    @State private var tracker = FlowStreamTracker()
    @State private var grid = FlowStreamTracker().snapshot()
    @State private var lastIngestSecond: Int = -1
    @State private var easing = FlowEasing()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let emptyAlpha = 0.28
    private static let peakAlpha = 0.38
    private static let scanAlpha = 0.6
    private static let easeSeconds = 0.25
    private static let breathSeconds = 1.6

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isActive || reduceMotion)) { timeline in
            Canvas { ctx, size in
                drawGrid(in: ctx, size: size, now: timeline.date)
            }
            .onChange(of: timeline.date) { _, date in
                guard isActive else { return }
                let nowMs = date.timeIntervalSince1970 * 1000
                let second = Int(nowMs / 1000)
                guard second != lastIngestSecond else { return }
                lastIngestSecond = second
                grid = tracker.ingest(
                    scannedHeight: scannedHeight,
                    unifomr: unifomr,
                    statusMessage: statusMessage,
                    nowMs: nowMs,
                    startupFlight: startupFlight
                )
            }
        }
        .frame(height: 64)
        .accessibilityLabel("Sync activity: four rows for network, decryption, Merkle tree and UnifOMR work. Filled dots show the current rate, tinted dots the recent peak.")
        .onAppear {
            guard isActive else { return }
            let nowMs = Date().timeIntervalSince1970 * 1000
            lastIngestSecond = Int(nowMs / 1000)
            grid = tracker.ingest(
                scannedHeight: scannedHeight,
                unifomr: unifomr,
                statusMessage: statusMessage,
                nowMs: nowMs,
                startupFlight: startupFlight
            )
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { date in
            // Reduced motion pauses the timeline; still read the height once a second.
            guard isActive, reduceMotion else { return }
            grid = tracker.ingest(
                scannedHeight: scannedHeight,
                unifomr: unifomr,
                statusMessage: statusMessage,
                nowMs: date.timeIntervalSince1970 * 1000,
                startupFlight: startupFlight
            )
        }
        .onChange(of: isActive) { _, active in
            if !active {
                tracker.reset()
                grid = tracker.snapshot()
                easing = FlowEasing()
            }
        }
    }

    private func color(_ row: FlowRowName) -> Color {
        switch row {
        case .network: return networkColor
        case .decrypt: return decryptColor
        case .tree: return treeColor
        case .omr: return omrColor
        }
    }

    private func drawGrid(in ctx: GraphicsContext, size: CGSize, now: Date) {
        let width = size.width
        let height = size.height
        guard width > 0, height > 0 else { return }
        let seconds = now.timeIntervalSince1970
        let dt = easing.lastFrame.map { min(0.25, seconds - $0) } ?? 1
        easing.lastFrame = seconds
        let ease = reduceMotion ? 1 : 1 - exp(-max(0, dt) / Self.easeSeconds)

        let dots = FlowStreamTracker.dots
        let rows = FlowRowName.allCases
        let pitchY = height / CGFloat(rows.count)
        let pitchX = min(18, width / CGFloat(dots), pitchY * 1.35)
        let x0 = (width - pitchX * CGFloat(dots)) / 2 + pitchX / 2
        let radius = max(1.5, min(pitchX, pitchY) * 0.3)

        for (row, name) in rows.enumerated() {
            let target = grid.row(name)
            var shown = easing.rows[name] ?? FlowRow(level: 0, peak: 0)
            shown.level += (target.level - shown.level) * ease
            shown.peak += (max(target.peak, target.level) - shown.peak) * ease
            easing.rows[name] = shown
            let filled = shown.level * Double(dots)
            let full = Int((filled + 1e-4).rounded(.down))
            let growing = filled - Double(full)
            let peakDots = Int((shown.peak * Double(dots)).rounded())
            let cy = pitchY * (CGFloat(row) + 0.5)
            let rowColor = color(name)
            for dot in 0..<dots {
                var r = radius
                var alpha = Self.emptyAlpha
                var solid = false
                if let flight = grid.flight {
                    let head = (flight + row * 2) % dots
                    let tail = (head + dots - 1) % dots
                    if dot == head {
                        alpha = Self.scanAlpha
                        solid = true
                    } else if dot == tail {
                        alpha = Self.scanAlpha / 2
                        solid = true
                    }
                } else if dot < full {
                    alpha = 1
                    solid = true
                    if dot == full - 1 && !reduceMotion {
                        r *= 1 + 0.12 * CGFloat(sin((seconds / Self.breathSeconds + Double(row) / 4) * 2 * .pi))
                    }
                } else if dot == full && growing > 0.05 {
                    alpha = Self.peakAlpha + (1 - Self.peakAlpha) * growing * 0.6
                    solid = true
                } else if dot < peakDots {
                    alpha = Self.peakAlpha
                    solid = true
                }
                let cx = x0 + CGFloat(dot) * pitchX
                let circle = Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
                if solid {
                    ctx.fill(circle, with: .color(rowColor.opacity(alpha)))
                } else {
                    ctx.stroke(circle, with: .color(rowColor.opacity(alpha)), lineWidth: 1)
                }
            }
        }
    }
}

/// Eased per-row levels carried between frames. A class, so the canvas can update
/// it each frame without triggering a SwiftUI state change.
final class FlowEasing {
    var rows: [FlowRowName: FlowRow] = [:]
    var lastFrame: Double?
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
            Text("Network · Decrypt · Tree · UnifOMR")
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
