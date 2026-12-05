import Foundation

/// One column of the Flow-style sync stream.
///
/// `download`, `pedersen`, and `unifomr` are 0...1 shares of their half.
/// Pedersen and UnifOMR sum to the lower-half height, so the color split is
/// the relative UnifOMR share of decrypt work.
struct FlowStreamColumn: Equatable {
    var download: Double
    var pedersen: Double
    var unifomr: Double
}

/// Turns scanned-height movement into a right-to-left Flow graph history.
///
/// The engine snapshot has no wire-byte counter. Download is the rate of newly
/// scanned compact blocks times a fixed payload estimate. Pedersen-hash work is
/// credited per block and drained more slowly than the download spike, so the
/// lower half trails the upper half. When UnifOMR is on, that decrypt work is
/// split between Pedersen and UnifOMR.
final class FlowStreamTracker {
    static let columnCount = 27
    static let estimatedCompactBlockBytes = 768.0
    static let pedersenHashesPerBlock = 8.0

    private var history: [FlowStreamPoint]
    private var lastHeight: Int64?
    private var lastMs: Double?
    private var pendingHashes = 0.0

    init() {
        history = Array(repeating: .zero, count: Self.columnCount)
    }

    func reset() {
        history = Array(repeating: .zero, count: Self.columnCount)
        lastHeight = nil
        lastMs = nil
        pendingHashes = 0
    }

    func ingest(
        scannedHeight: Int64,
        unifomr: Bool,
        statusMessage: String,
        nowMs: Double
    ) -> [FlowStreamColumn] {
        defer {
            lastHeight = scannedHeight
            lastMs = nowMs
        }
        guard let lastHeight, let lastMs else {
            return Self.normalize(history)
        }
        let elapsedSeconds = max(0.05, (nowMs - lastMs) / 1000)
        let blocks = Double(max(0, scannedHeight - lastHeight))
        let download = blocks * Self.estimatedCompactBlockBytes / elapsedSeconds
        pendingHashes += blocks * Self.pedersenHashesPerBlock
        let drainFrac = min(0.45, elapsedSeconds / 0.9)
        let drained = pendingHashes * drainFrac
        pendingHashes -= drained
        let hashRate = drained / elapsedSeconds
        let omrWeight = Self.omrWeight(unifomr: unifomr, statusMessage: statusMessage)
        let point = FlowStreamPoint(
            download: download,
            pedersen: hashRate * (1 - omrWeight),
            unifomr: hashRate * omrWeight
        )
        history.removeFirst()
        history.append(point)
        return Self.normalize(history)
    }

    static func omrWeight(unifomr: Bool, statusMessage: String) -> Double {
        guard unifomr else { return 0 }
        let message = statusMessage.lowercased()
        if message.contains("digest")
            || message.contains("pir")
            || message.contains("clue")
            || message.contains("2/2")
            || message.contains("det-key")
            || message.contains("unifomr") {
            return 0.75
        }
        return 0.4
    }

    static func normalize(_ points: [FlowStreamPoint]) -> [FlowStreamColumn] {
        let downloadPeak = max(points.map(\.download).max() ?? 0, 1e-6)
        let lowerPeak = max(points.map { $0.pedersen + $0.unifomr }.max() ?? 0, 1e-6)
        return points.map { point in
            let lower = point.pedersen + point.unifomr
            let height = lower / lowerPeak
            let omrShare = lower > 0 ? point.unifomr / lower : 0
            return FlowStreamColumn(
                download: min(1, point.download / downloadPeak),
                pedersen: min(1, height * (1 - omrShare)),
                unifomr: min(1, height * omrShare)
            )
        }
    }
}

struct FlowStreamPoint: Equatable {
    var download: Double
    var pedersen: Double
    var unifomr: Double

    static let zero = FlowStreamPoint(download: 0, pedersen: 0, unifomr: 0)
}
