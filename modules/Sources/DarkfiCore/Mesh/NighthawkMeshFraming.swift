import Foundation

/// ATT length-prefix and the few header bytes the engine needs to bind a
/// link to an 8-byte Nighthawk sender. Byte layout matches
/// `mesh/packet.rs` frame codec.
enum NighthawkMeshFraming {
    static let serviceUUID = "6e686d73-0001-4000-a000-4e6967687468"
    static let characteristicUUID = "6e686d73-0002-4000-a000-4e6967687468"
    static let senderLength = 8
    static let headerLength = 26
    static let flagHasRecipient: UInt8 = 0x01
    static let announceType: UInt8 = 0xA1
    static let defaultFragmentBytes = 469
    static let minAttPayload = 20
    static let maxConnections = 8
    /// The largest payload is `EVENT_INNER_MAX + NOISE_ENC_OVERHEAD` in `mesh/types.rs`.
    static let maxFrameBytes = 65_792 + headerLength + senderLength

    struct Hint {
        var sender: Data
        var recipient: Data?
    }

    static func payloadCap(mtu: Int) -> Int {
        let raw = max(minAttPayload, mtu - 3)
        return min(defaultFragmentBytes, raw)
    }

    /// A sealed frame or a piece of one. Handshakes are never cut into pieces.
    static func isSealed(_ frame: Data) -> Bool {
        frame.count >= headerLength && (frame[3] == 0xA3 || frame[3] == 0xA4)
    }

    /// The first handshake message: type `0xA2`, payload `[version, 0x11, key(32)]`, see `mesh/session.rs`.
    static func isHandshakeStart(_ frame: Data) -> Bool {
        guard frame.count >= headerLength, frame[3] == 0xA2 else { return false }
        let payload = headerLength + (frame[5] & flagHasRecipient != 0 ? senderLength : 0)
        return frame.count == payload + 34 && frame[payload] == 0x02 && frame[payload + 1] == 0x11
    }

    static func hint(_ frame: Data) -> Hint? {
        guard frame.count >= headerLength else { return nil }
        guard frame[0] == 0x4E, frame[1] == 0x48, frame[2] == 1 else { return nil }
        let sender = frame.subdata(in: 14..<22)
        if frame[5] & flagHasRecipient != 0 {
            guard frame.count >= headerLength + senderLength else { return nil }
            let recipient = frame.subdata(in: 22..<30)
            return Hint(sender: sender, recipient: recipient)
        }
        return Hint(sender: sender, recipient: nil)
    }

    /// An announce without payload: magic, version, type, ttl, flags, time, sender, length.
    static func announce(sender: Data, now: Date) -> Data? {
        guard sender.count == senderLength else { return nil }
        var frame = Data([0x4E, 0x48, 1, announceType, 0, 0])
        withUnsafeBytes(of: UInt64(max(0, now.timeIntervalSince1970) * 1_000).bigEndian) { frame.append(contentsOf: $0) }
        frame.append(sender)
        frame.append(Data(count: 4))
        return frame
    }

    static func hex(_ id: Data) -> String {
        id.map { String(format: "%02x", $0) }.joined()
    }

    static func chunks(frame: Data, attPayload: Int) -> [Data] {
        guard frame.count <= maxFrameBytes else { return [] }
        let cap = payloadCap(mtu: attPayload + 3)
        var length = UInt32(frame.count).bigEndian
        var stream = Data(bytes: &length, count: 4)
        stream.append(frame)
        var out: [Data] = []
        var offset = 0
        while offset < stream.count {
            let end = min(offset + cap, stream.count)
            out.append(stream.subdata(in: offset..<end))
            offset = end
        }
        return out
    }
}

/// Reassembles `u32 BE length || frame` from ATT notifications and writes.
final class NighthawkAttAssembler {
    private var buf = Data()

    func reset() {
        buf.removeAll(keepingCapacity: true)
    }

    func ingest(_ chunk: Data) -> [Data] {
        if chunk.isEmpty { return [] }
        buf.append(chunk)
        var frames: [Data] = []
        while true {
            if buf.count < 4 { return frames }
            let length = (Int(buf[0]) << 24) | (Int(buf[1]) << 16) | (Int(buf[2]) << 8) | Int(buf[3])
            if length > NighthawkMeshFraming.maxFrameBytes {
                buf.removeAll(keepingCapacity: false)
                return frames
            }
            if buf.count < 4 + length { return frames }
            frames.append(buf.subdata(in: 4..<(4 + length)))
            buf.removeSubrange(0..<(4 + length))
        }
    }
}

/// The chunks that wait for one Bluetooth link, in order. A phone that stays connected but takes
/// nothing must not fill the memory: once `maxBytes` wait, new frames are dropped whole, because a
/// part of a frame would garble the length-prefixed stream.
struct NighthawkMeshSendQueue {
    /// Room for the largest frame and what usually waits next to it.
    static let maxBytes = 4 * NighthawkMeshFraming.maxFrameBytes

    private var chunks: [Data] = []
    private var bytes = 0

    var isEmpty: Bool { chunks.isEmpty }
    var first: Data? { chunks.first }

    @discardableResult
    mutating func append(_ frame: [Data]) -> Bool {
        let size = frame.reduce(0) { $0 + $1.count }
        guard bytes + size <= Self.maxBytes else { return false }
        chunks.append(contentsOf: frame)
        bytes += size
        return true
    }

    mutating func removeFirst() {
        bytes -= chunks.removeFirst().count
    }
}
