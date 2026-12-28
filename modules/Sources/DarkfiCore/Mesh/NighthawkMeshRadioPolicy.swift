import CoreBluetooth
import Foundation

/// When to scan, and whether CoreBluetooth should report a phone more than once.
/// Adapted from BitChat's scan duty policy.
enum NighthawkMeshScanPolicy {
    struct Duty: Equatable {
        let onWindow: TimeInterval
        /// Zero means the scan never pauses.
        let offWindow: TimeInterval

        var isContinuous: Bool { offWindow == 0 }
    }

    static let continuous = Duty(onWindow: 0, offWindow: 0)

    /// - In the background the scan stays on. iOS already coalesces it, and it suspends the app
    ///   between callbacks: a timer that should end a pause would not fire, so the scan would stay off.
    /// - Alone in the foreground it stays on too, because a phone in the background advertises so
    ///   rarely that a pause misses it.
    static func duty(foreground: Bool, hasLinks: Bool) -> Duty {
        guard foreground, hasLinks else { return continuous }
        return Duty(onWindow: 8, offWindow: 2)
    }

    /// Repeated reports wake the app many times a second. They are needed only while alone, or
    /// while a linked phone has not told its mesh id, which can come in a later advertisement.
    static func allowDuplicates(foreground: Bool, hasLinks: Bool, awaitingMeshID: Bool) -> Bool {
        foreground && (!hasLinks || awaitingMeshID)
    }
}

/// Makes a phone whose link failed before it was usable wait before the next dial. Without this,
/// every advertisement of a phone that cannot be used starts another connection.
struct NighthawkMeshDialBackoff {
    static let base: TimeInterval = 5
    static let longest: TimeInterval = 60

    private struct Entry {
        var failures: Int
        var until: Date
    }

    private var entries: [UUID: Entry] = [:]

    func allows(_ id: UUID, now: Date) -> Bool {
        guard let entry = entries[id] else { return true }
        return now >= entry.until
    }

    mutating func failed(_ id: UUID, now: Date) {
        entries = entries.filter { now.timeIntervalSince($0.value.until) < Self.longest }
        let failures = (entries[id]?.failures ?? 0) + 1
        let delay = min(Self.base * pow(2, Double(min(failures, 8) - 1)), Self.longest)
        entries[id] = Entry(failures: failures, until: now.addingTimeInterval(delay))
    }

    mutating func succeeded(_ id: UUID) {
        entries.removeValue(forKey: id)
    }

    mutating func clear() {
        entries.removeAll()
    }
}

/// Which link carries the frames for a mesh identity.
///
/// Two phones that find each other dial each other, so one link in each direction is normal.
/// Each side can hear the other's dial first. If a link retired its counterpart in the other
/// direction, both phones could close both links and start over without end (BitChat's
/// redundant-link rule). Only a second link in the same direction replaces the first: it is the
/// same phone at a new address, and the newest address is the current one.
struct NighthawkMeshRoutes {
    enum Change: Equatable {
        case unchanged
        /// First link to this identity.
        case added
        /// The identity moved to the new link. The old one must be closed.
        case replaced(stale: String)
    }

    private var linkToMesh: [String: Data] = [:]
    private var meshToLink: [String: String] = [:]

    var meshIDs: Set<Data> { Set(linkToMesh.values) }

    func meshID(of linkID: String) -> Data? { linkToMesh[linkID] }

    func link(to meshID: Data) -> String? { meshToLink[NighthawkMeshFraming.hex(meshID)] }

    mutating func bind(_ linkID: String, meshID: Data) -> Change {
        if linkToMesh[linkID] == meshID { return .unchanged }
        _ = remove(linkID)
        let hex = NighthawkMeshFraming.hex(meshID)
        let stale = linkToMesh.first { $0.value == meshID && $0.key.prefix(2) == linkID.prefix(2) }?.key
        linkToMesh[linkID] = meshID
        if let stale {
            linkToMesh.removeValue(forKey: stale)
            meshToLink[hex] = linkID
            return .replaced(stale: stale)
        }
        if meshToLink[hex] != nil { return .unchanged }
        meshToLink[hex] = linkID
        return .added
    }

    /// Returns the identity that has no link left, if this was its last one.
    mutating func remove(_ linkID: String) -> Data? {
        guard let meshID = linkToMesh.removeValue(forKey: linkID) else { return nil }
        let hex = NighthawkMeshFraming.hex(meshID)
        guard meshToLink[hex] == linkID else { return nil }
        if let other = linkToMesh.first(where: { $0.value == meshID })?.key {
            meshToLink[hex] = other
            return nil
        }
        meshToLink.removeValue(forKey: hex)
        return meshID
    }

    mutating func removeAll() {
        linkToMesh.removeAll()
        meshToLink.removeAll()
    }
}

/// Notices a neighbor that lost its session while ours is still up.
///
/// The engine never lets a handshake replace a ready session, because anyone nearby can send one.
/// So after a one-sided loss the neighbor asks again and again, and is refused each time. A
/// neighbor that asks a second time, at least one handshake timeout later and without a sealed
/// frame in between, has no session with us, and ours can go.
struct NighthawkMeshSessionWatch {
    /// `HANDSHAKE_TIMEOUT_MS` in `mesh/types.rs`.
    static let handshakeTimeout: TimeInterval = 8
    private static let maxTracked = 64

    private var askedAt: [Data: Date] = [:]

    /// True when our session with the sender has to be dropped before `frame` reaches the engine.
    mutating func lostByPeer(_ peer: Data, frame: Data, now: Date) -> Bool {
        if NighthawkMeshFraming.isSealed(frame) { askedAt.removeValue(forKey: peer) }
        guard NighthawkMeshFraming.isHandshakeStart(frame) else { return false }
        let before = askedAt[peer]
        if let before, now.timeIntervalSince(before) < Self.handshakeTimeout { return false }
        if askedAt.count >= Self.maxTracked { askedAt.removeAll() }
        askedAt[peer] = now
        return before != nil
    }

    mutating func forget(_ peer: Data) {
        askedAt.removeValue(forKey: peer)
    }

    mutating func removeAll() {
        askedAt.removeAll()
    }
}

/// Frames that have no link yet. They wait a short time only: one that is never sent must not
/// keep its place, or the frames behind it would never leave the engine.
struct NighthawkMeshHeldFrames {
    static let limit = 64
    /// The other side gives up a handshake after 8 s, so an older frame is of no use.
    static let maxAge: TimeInterval = 10

    private var frames: [(frame: Data, since: Date)] = []

    var count: Int { frames.count }
    var hasRoom: Bool { frames.count < Self.limit }

    mutating func append(_ frame: Data, now: Date) {
        frames.append((frame, now))
    }

    /// Hands every frame to `send`, in order. The ones it does not take stay until they are too old.
    mutating func flush(now: Date, send: (Data) -> Bool) {
        frames = frames.filter { held in
            !send(held.frame) && now.timeIntervalSince(held.since) < Self.maxAge
        }
    }

    /// The session with `meshID` is over, so nothing sealed for it can be read any more.
    mutating func drop(recipient meshID: Data) {
        frames.removeAll { NighthawkMeshFraming.hint($0.frame)?.recipient == meshID }
    }

    mutating func removeAll() {
        frames.removeAll()
    }
}

enum NighthawkMeshGattService {
    static let properties: CBCharacteristicProperties = [.write, .writeWithoutResponse, .notify]
    static let permissions: CBAttributePermissions = [.writeable]

    static func make(service: CBUUID, characteristic: CBUUID) -> (CBMutableService, CBMutableCharacteristic) {
        let mesh = CBMutableCharacteristic(type: characteristic, properties: properties, value: nil, permissions: permissions)
        let gatt = CBMutableService(type: service, primary: true)
        gatt.characteristics = [mesh]
        return (gatt, mesh)
    }

    /// The characteristic of a restored service, only if it is exactly what we would publish.
    /// Otherwise the caller has to publish the service again.
    static func restored(
        from services: [CBMutableService],
        service: CBUUID,
        characteristic: CBUUID
    ) -> CBMutableCharacteristic? {
        guard services.count == 1, let gatt = services.first, gatt.uuid == service, gatt.isPrimary,
              let characteristics = gatt.characteristics, characteristics.count == 1,
              let mesh = characteristics.first as? CBMutableCharacteristic, mesh.uuid == characteristic,
              mesh.properties.contains(properties), mesh.permissions.contains(permissions)
        else { return nil }
        return mesh
    }
}
