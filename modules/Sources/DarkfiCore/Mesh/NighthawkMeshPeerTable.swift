import Foundation

/// Connection budget for the dual-role BLE link, matching Android's `MeshPeerTable`.
/// Admission rules are adapted from BitChat; the wire stays Nighthawk-only.
/// Ids are opaque link ids (`p:`/`c:` + CoreBluetooth UUID); never log them.
struct NighthawkMeshPeerTable {
    enum AdmitResult: Equatable {
        case admitted(evicted: String?)
        case rejected
    }

    static let rssiFloorDbm = -95
    static let rssiInvalid = 127
    static let fringeRssiThresholdDbm = -82
    static let reservedFringeSlots = 2
    static let rssiHysteresisDbm = 6
    static let pendingConnectTimeout: TimeInterval = 10
    static let defaultUnknownRssi = -70

    private struct Slot {
        let id: String
        let admittedAt: Date
        var rssi: Int
        var pending: Bool
    }

    let maxPeers: Int
    private var order: [Slot] = []

    init(maxPeers: Int = NighthawkMeshFraming.maxConnections) {
        self.maxPeers = maxPeers
    }

    var count: Int { order.count }
    var ids: [String] { order.map(\.id) }

    func contains(_ id: String) -> Bool {
        order.contains { $0.id == id }
    }

    /// Admits a link the remote side already opened (a subscribed central, a restored
    /// peripheral). It is connected, so with a full table the oldest slot gives way.
    mutating func admitConnected(_ id: String, now: Date) -> String? {
        if contains(id) { return nil }
        var evicted: String?
        if order.count >= maxPeers {
            evicted = order.removeFirst().id
        }
        order.append(Slot(id: id, admittedAt: now, rssi: Self.defaultUnknownRssi, pending: false))
        return evicted
    }

    /// Admits a discovered peripheral by signal strength:
    /// - With a free slot, any peer is admitted: at range a weak link beats none.
    /// - When full, a peer below `rssiFloorDbm` is refused, and `reservedFringeSlots`
    ///   fringe (`< -82 dBm`) slots are kept so stronger nearby peers cannot take every slot.
    /// - A pending (not yet connected) slot is preempted only when `canConnectImmediately`
    ///   and it timed out or the newcomer beats it by `rssiHysteresisDbm`.
    /// `rssiInvalid` (127, not available) counts as an unknown, mid-range signal.
    mutating func admitWithRssi(
        _ id: String,
        rssi: Int,
        now: Date,
        canConnectImmediately: Bool,
        pending: Bool = true
    ) -> AdmitResult {
        let signal = rssi == Self.rssiInvalid ? Self.defaultUnknownRssi : rssi
        if let idx = order.firstIndex(where: { $0.id == id }) {
            order[idx].rssi = signal
            return .admitted(evicted: nil)
        }
        if order.count < maxPeers {
            order.append(Slot(id: id, admittedAt: now, rssi: signal, pending: pending))
            return .admitted(evicted: nil)
        }
        if signal < Self.rssiFloorDbm { return .rejected }
        guard let victim = evictionIndex(incomingRssi: signal, now: now, canConnectImmediately: canConnectImmediately)
        else { return .rejected }
        let evicted = order.remove(at: victim).id
        order.append(Slot(id: id, admittedAt: now, rssi: signal, pending: pending))
        return .admitted(evicted: evicted)
    }

    /// The GATT link to `id` is up: its slot is no longer a pending connect.
    mutating func markConnected(_ id: String) {
        if let idx = order.firstIndex(where: { $0.id == id }) {
            order[idx].pending = false
        }
    }

    mutating func updateRssi(_ id: String, rssi: Int) {
        guard rssi != Self.rssiInvalid, rssi >= Self.rssiFloorDbm,
              let idx = order.firstIndex(where: { $0.id == id }) else { return }
        order[idx].rssi = rssi
    }

    mutating func forget(_ id: String) {
        order.removeAll { $0.id == id }
    }

    mutating func clear() {
        order.removeAll()
    }

    private func evictionIndex(incomingRssi: Int, now: Date, canConnectImmediately: Bool) -> Int? {
        if canConnectImmediately, let pendingIdx = pendingVictim(incomingRssi: incomingRssi, now: now) {
            return pendingIdx
        }
        let incomingIsFringe = Self.isFringe(incomingRssi)
        let fringe = order.indices.filter { Self.isFringe(order[$0].rssi) }
        let primary = order.indices.filter { !order[$0].pending && !Self.isFringe(order[$0].rssi) }
        if incomingIsFringe, fringe.count < Self.reservedFringeSlots,
           let weakestPrimary = primary.min(by: { order[$0].rssi < order[$1].rssi }) {
            return weakestPrimary
        }
        let candidates = order.indices.filter { idx in
            let slot = order[idx]
            if slot.pending { return false }
            let protectedFringe = Self.isFringe(slot.rssi) && fringe.count <= Self.reservedFringeSlots
            return !protectedFringe || incomingIsFringe
        }
        guard let weakest = candidates.min(by: { order[$0].rssi < order[$1].rssi }) else { return nil }
        return incomingRssi >= order[weakest].rssi + Self.rssiHysteresisDbm ? weakest : nil
    }

    private func pendingVictim(incomingRssi: Int, now: Date) -> Int? {
        let pendingIdx = order.indices.filter { order[$0].pending }
        if pendingIdx.isEmpty { return nil }
        if let timedOut = pendingIdx.first(where: {
            now.timeIntervalSince(order[$0].admittedAt) >= Self.pendingConnectTimeout
        }) {
            return timedOut
        }
        guard let weakest = pendingIdx.min(by: { order[$0].rssi < order[$1].rssi }) else { return nil }
        return incomingRssi >= order[weakest].rssi + Self.rssiHysteresisDbm ? weakest : nil
    }

    private static func isFringe(_ rssi: Int) -> Bool {
        rssi < fringeRssiThresholdDbm && rssi != defaultUnknownRssi
    }
}
