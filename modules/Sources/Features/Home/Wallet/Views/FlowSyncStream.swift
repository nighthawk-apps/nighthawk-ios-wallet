import Foundation

/// One row per sync stage, top to bottom.
enum FlowRowName: CaseIterable {
    /// Bytes per second of compact blocks.
    case network
    /// Trial decryption of new outputs.
    case decrypt
    /// Merkle (Pedersen) hashing of new commitments.
    case tree
    /// UnifOMR clue and PIR work; empty in trial-decrypt sync.
    case omr
}

/// A row's current rate and held peak, both 0...1 of its recent peak.
struct FlowRow: Equatable {
    var level: Double
    var peak: Double
}

/// One frame of the grid. `flight` is the startup scan position (0..<8) while
/// the connection comes up, nil once real progress arrives.
struct FlowGrid: Equatable {
    var rows: [FlowRowName: FlowRow]
    var flight: Int?

    func row(_ name: FlowRowName) -> FlowRow { rows[name] ?? FlowRow(level: 0, peak: 0) }
}

/// Turns the wallet's scanned height, sampled about once a second, into per-row
/// rates for the sync flow grid. The engine snapshot has no byte counter, so the
/// network row is newly scanned compact blocks times a fixed size estimate. Work
/// rows drain a backlog, so decryption and hashing trail a download burst. Each
/// row is normalized against its own peak over `window` samples; tinted dots hold
/// the last `peakHold` samples.
///
/// Startup flight: until the height moves, `startupFlight: true` returns a scan
/// position instead of rates, so the grid is never blank yet never fakes work.
final class FlowStreamTracker {
    static let dots = 8
    /// Columns of history, oldest on the left.
    static let window = 60
    /// Milliseconds per column: the wave samples this often and keeps flowing while work moves.
    static let columnMs = 100.0
    /// How long the last measured rate keeps the wave flowing after an update; then it pauses.
    static let activeHoldMs = 1500.0
    /// Seconds the window spans, for the left-hand label.
    static let windowSeconds = Int(Double(window) * columnMs / 1000)
    static let peakHold = 3
    static let estimatedCompactBlockBytes = 768.0
    static let pedersenHashesPerBlock = 8.0
    static let outputsPerBlock = 2.0

    private var history: [FlowStreamPoint]
    private var lastHeight: Int64?
    private var lastMs: Double?
    private var pendingHashes = 0.0
    private var pendingDecrypts = 0.0
    private var sawProgress = false
    private var flightStep = 0
    private var lastColumnMs: Double?
    private var lastActiveMs: Double?
    private var heldNetwork = 0.0

    /// Counts columns added; unchanged after an idle reading, so the view knows to hold still.
    private(set) var advances = 0

    /// True while the grid shows the startup scan instead of measured rates.
    var inStartupFlight: Bool { !sawProgress }

    init() {
        history = Array(repeating: .zero, count: Self.window)
    }

    func reset() {
        history = Array(repeating: .zero, count: Self.window)
        lastHeight = nil
        lastMs = nil
        pendingHashes = 0
        pendingDecrypts = 0
        sawProgress = false
        flightStep = 0
        lastColumnMs = nil
        lastActiveMs = nil
        heldNetwork = 0
    }

    /// Re-anchor the height baseline without touching the scan or history, e.g. when the
    /// first real wallet snapshot replaces a placeholder height, so the hand-off is not progress.
    func rebase(scannedHeight: Int64, nowMs: Double) {
        lastHeight = scannedHeight
        lastMs = nowMs
    }

    func snapshot(flight: Int? = nil) -> FlowGrid {
        Self.grid(from: history, flight: flight)
    }

    /// Raw rates (bytes, outputs and hashes per second) averaged over the last
    /// `peakHold` seconds.
    func recentRates() -> FlowStreamPoint {
        let recent = history.suffix(Self.peakHold)
        let sampleCount = Double(max(1, recent.count))
        return FlowStreamPoint(
            network: recent.map(\.network).reduce(0, +) / sampleCount,
            decrypt: recent.map(\.decrypt).reduce(0, +) / sampleCount,
            tree: recent.map(\.tree).reduce(0, +) / sampleCount,
            omr: recent.map(\.omr).reduce(0, +) / sampleCount
        )
    }

    /// One `(network, work)` pair per second of history, oldest first, each scaled
    /// 0...1 against its own peak over the window. Work is decryption, Merkle
    /// hashing and UnifOMR combined.
    func columns() -> [(network: Double, work: Double)] {
        let work = history.map { $0.decrypt + $0.tree + $0.omr }
        let netPeak = max(history.map(\.network).max() ?? 0, 1e-9)
        let workPeak = max(work.max() ?? 0, 1e-9)
        return zip(history, work).map { point, workRate in
            (network: min(1, point.network / netPeak), work: min(1, workRate / workPeak))
        }
    }

    func ingest(
        scannedHeight: Int64,
        unifomr: Bool,
        statusMessage: String,
        nowMs: Double,
        startupFlight: Bool = false
    ) -> FlowGrid {
        guard let previousHeight = lastHeight, let previousMs = lastMs else {
            lastHeight = scannedHeight
            lastMs = nowMs
            return startupFlight ? nextFlight() : snapshot()
        }
        let blocks = Double(max(0, scannedHeight - previousHeight))
        if blocks > 0 { sawProgress = true }
        if startupFlight && !sawProgress {
            lastHeight = scannedHeight
            lastMs = nowMs
            return nextFlight()
        }
        // Height moved: measure the rate over the time since the last move. Within
        // `activeHoldMs` of that, keep flowing at the measured rate (hold the last reading, as the
        // sync reports in bursts); after it, drain any work backlog, then pause.
        let holding = lastActiveMs.map { nowMs - $0 <= Self.activeHoldMs } ?? false
        let draining = pendingHashes >= 1 || pendingDecrypts >= 1
        if blocks == 0 && !holding && !draining { return snapshot() }
        if blocks > 0 {
            heldNetwork = blocks * Self.estimatedCompactBlockBytes / max(0.05, (nowMs - previousMs) / 1000)
            lastHeight = scannedHeight
            lastMs = nowMs
            lastActiveMs = nowMs
            pendingHashes += blocks * Self.pedersenHashesPerBlock
            pendingDecrypts += blocks * Self.outputsPerBlock
        }
        let network = blocks > 0 || holding ? heldNetwork : 0
        let elapsed = max(0.05, (nowMs - (lastColumnMs ?? previousMs)) / 1000)
        lastColumnMs = nowMs

        let hashes = pendingHashes * min(0.45, elapsed / 0.9)
        let decrypts = pendingDecrypts * min(0.6, elapsed / 0.7)
        pendingHashes -= hashes
        pendingDecrypts -= decrypts
        let weight = Self.omrWeight(unifomr: unifomr, statusMessage: statusMessage)
        history.removeFirst()
        history.append(
            FlowStreamPoint(
                network: network,
                // UnifOMR only trial-decrypts the heights its clues match.
                decrypt: decrypts / elapsed * (1 - weight * 0.6),
                tree: hashes / elapsed,
                omr: hashes / elapsed * weight
            )
        )
        advances += 1
        return snapshot()
    }

    private func nextFlight() -> FlowGrid {
        let position = flightStep % Self.dots
        flightStep += 1
        return snapshot(flight: position)
    }

    static func omrWeight(unifomr: Bool, statusMessage: String) -> Double {
        guard unifomr else { return 0 }
        let message = statusMessage.lowercased()
        if message.contains("digest")
            || message.contains("pir")
            || message.contains("clue")
            || message.contains("compact")
            || message.contains("session")
            || message.contains("2/2")
            || message.contains("det-key")
            || message.contains("unifomr") {
            return 0.75
        }
        return 0.4
    }

    /// Normalize the newest reading of each row against that row's window peak.
    static func grid(from history: [FlowStreamPoint], flight: Int?) -> FlowGrid {
        var rows: [FlowRowName: FlowRow] = [:]
        for name in FlowRowName.allCases {
            let peak = max(history.map { $0.value(name) }.max() ?? 0, 1e-9)
            let recent = history.suffix(peakHold).map { min(1, $0.value(name) / peak) }
            let level = recent.last ?? 0
            rows[name] = FlowRow(level: level, peak: max(level, recent.max() ?? 0))
        }
        return FlowGrid(rows: rows, flight: flight)
    }
}

struct FlowStreamPoint: Equatable {
    var network: Double
    var decrypt: Double
    var tree: Double
    var omr: Double

    func value(_ name: FlowRowName) -> Double {
        switch name {
        case .network: return network
        case .decrypt: return decrypt
        case .tree: return tree
        case .omr: return omr
        }
    }

    static let zero = FlowStreamPoint(network: 0, decrypt: 0, tree: 0, omr: 0)
}
