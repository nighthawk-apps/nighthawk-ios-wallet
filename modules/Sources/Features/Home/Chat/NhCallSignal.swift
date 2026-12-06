import Foundation

/// Compact `NHCALL1:` frames. Wire format matches `blackhawk-rtc` `signaling.rs`.
public enum NhCallKind: String, Equatable, Sendable {
    case offer
    case answer
    case ringing
    case hangup
    case reject
}

public struct NhCallFrame: Equatable, Sendable {
    public var kind: NhCallKind
    public var callId: String
    public var unixS: UInt64
    public var video: Bool
    public var iceUfrag: String
    public var dtlsFpHex: String

    public init(
        kind: NhCallKind,
        callId: String,
        unixS: UInt64,
        video: Bool,
        iceUfrag: String = "",
        dtlsFpHex: String = ""
    ) {
        self.kind = kind
        self.callId = callId
        self.unixS = unixS
        self.video = video
        self.iceUfrag = iceUfrag
        self.dtlsFpHex = dtlsFpHex
    }
}

public enum NhCallSignal {
    public static let prefix = "NHCALL1:"

    public static func isCall(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix(prefix)
    }

    public static func encode(_ frame: NhCallFrame) -> String? {
        guard validCallId(frame.callId) else { return nil }
        if !frame.iceUfrag.isEmpty && !validUfrag(frame.iceUfrag) { return nil }
        if !frame.dtlsFpHex.isEmpty && !validFp(frame.dtlsFpHex) { return nil }
        let letter: Character
        switch frame.kind {
        case .offer: letter = "O"
        case .answer: letter = "A"
        case .ringing: letter = "R"
        case .hangup: letter = "H"
        case .reject: letter = "X"
        }
        let video = frame.video ? "1" : "0"
        let ufrag = frame.iceUfrag.isEmpty ? "-" : frame.iceUfrag
        let fp = frame.dtlsFpHex.isEmpty ? "-" : frame.dtlsFpHex
        return "\(prefix)\(letter)|\(frame.callId)|\(frame.unixS)|\(video)|\(ufrag)|\(fp)"
    }

    public static func decode(_ raw: String, nowUnixS: UInt64) -> NhCallFrame? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(prefix) else { return nil }
        let rest = String(trimmed.dropFirst(prefix.count))
        let parts = rest.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 6, parts[0].count == 1 else { return nil }
        let kind: NhCallKind
        switch parts[0] {
        case "O": kind = .offer
        case "A": kind = .answer
        case "R": kind = .ringing
        case "H": kind = .hangup
        case "X": kind = .reject
        default: return nil
        }
        guard validCallId(parts[1]), let unixS = UInt64(parts[2]) else { return nil }
        let video: Bool
        switch parts[3] {
        case "0": video = false
        case "1": video = true
        default: return nil
        }
        let ufrag: String
        if parts[4] == "-" {
            ufrag = ""
        } else if validUfrag(parts[4]) {
            ufrag = parts[4]
        } else {
            return nil
        }
        let fp: String
        if parts[5] == "-" {
            fp = ""
        } else if validFp(parts[5]) {
            fp = parts[5]
        } else {
            return nil
        }
        let ttl: UInt64
        switch kind {
        case .offer: ttl = 45
        case .answer: ttl = 30
        default: ttl = 120
        }
        if unixS > nowUnixS &+ 10 { return nil }
        if nowUnixS &- unixS > ttl { return nil }
        return NhCallFrame(kind: kind, callId: parts[1], unixS: unixS, video: video, iceUfrag: ufrag, dtlsFpHex: fp)
    }

    private static func validCallId(_ id: String) -> Bool {
        id.count == 16 && id.allSatisfy { $0.isHexDigit && !$0.isUppercase }
    }

    private static func validUfrag(_ s: String) -> Bool {
        (4...16).contains(s.count) && s.allSatisfy(\.isLetterOrNumber)
    }

    private static func validFp(_ s: String) -> Bool {
        s.count == 64 && s.allSatisfy { $0.isHexDigit && !$0.isUppercase }
    }
}

private extension Character {
    var isLetterOrNumber: Bool { isLetter || isNumber }
}
