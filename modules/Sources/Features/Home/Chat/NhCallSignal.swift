import CryptoKit
import Darwin
import Foundation
import Generated
import Models
import WalletStorage

/// Compact `NHCALL1:` frames. Wire format matches `blackhawk-rtc` `signaling.rs`
/// and Android `NhCallSignal.kt`.
public enum NhCallKind: String, Equatable, Sendable {
    case offer
    case answer
    case ringing
    case hangup
    case reject
}

public enum NhCallIceCandidateType: Character, Equatable, Sendable {
    case relay = "r"
    case serverReflexive = "s"
    case host = "h"
}

public enum NhCallIceTransport: Character, Equatable, Sendable {
    case udp = "u"
    case tcp = "t"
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

public struct NhCallIceCandidate: Equatable, Sendable {
    public var callId: String
    public var unixS: UInt64
    public var candidateType: NhCallIceCandidateType
    public var transport: NhCallIceTransport
    public var address: String
    public var port: UInt16
    public var iceUfrag: String
    public var icePwd: String

    public init(
        callId: String,
        unixS: UInt64,
        candidateType: NhCallIceCandidateType,
        transport: NhCallIceTransport,
        address: String,
        port: UInt16,
        iceUfrag: String = "",
        icePwd: String = ""
    ) {
        self.callId = callId
        self.unixS = unixS
        self.candidateType = candidateType
        self.transport = transport
        self.address = address
        self.port = port
        self.iceUfrag = iceUfrag
        self.icePwd = icePwd
    }
}

/// Privacy-first ICE/TURN configuration matching `blackhawk-rtc::RtcCallConfig`
/// and Android `NhCallIceConfig`.
public struct NhCallIceConfig: Equatable, Sendable {
    public enum IcePolicy: String, Equatable, Sendable {
        case turnRelayOnly
        case allowDirectWithWarning
    }

    public var icePolicy: IcePolicy
    public var iceServers: [String]
    public var disableDirectConnection: Bool
    /// Local Nym/Tor SOCKS port: TURN goes over TCP/TLS through it. Forces relay-only.
    public var relaySocksPort: UInt16?
    /// True only for blackhawk's in-process Nym or Arti proxy, which wants the session's
    /// RFC 1929 credentials. An external Tor proxy (Orbot, `useEmbeddedTor` off) must not
    /// get them: it may accept no-auth only, and a random username keeps its circuit isolation.
    public var relaySocksUseInProcessAuth: Bool

    public init(
        icePolicy: IcePolicy = .turnRelayOnly,
        iceServers: [String] = [],
        disableDirectConnection: Bool = false,
        relaySocksPort: UInt16? = nil,
        relaySocksUseInProcessAuth: Bool = true
    ) {
        self.icePolicy = icePolicy
        self.iceServers = iceServers
        self.disableDirectConnection = disableDirectConnection
        self.relaySocksPort = relaySocksPort
        self.relaySocksUseInProcessAuth = relaySocksUseInProcessAuth
    }

    public var requiresTurnRelay: Bool {
        icePolicy == .turnRelayOnly || disableDirectConnection || relaySocksPort != nil
    }

    /// True when at least one relay the call engine can use is configured: a plain UDP `turn:`
    /// entry normally, or a `turns:` / `?transport=tcp` entry when the relay goes through
    /// `relaySocksPort`. Anything else must not report "Relayed".
    public var hasTurnServer: Bool {
        iceServers.contains { raw in
            let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let usable = relaySocksPort != nil ? Self.isStreamTurn(lower) : Self.isPlainUdpTurn(lower)
            return usable && !Self.isProhibitedUri(lower)
        }
    }

    /// `turns:` or `turn:...?transport=tcp`: what the engine dials through a SOCKS proxy.
    static func isStreamTurn(_ uriLower: String) -> Bool {
        uriLower.hasPrefix("turns:") || (uriLower.hasPrefix("turn:") && !isPlainUdpTurn(uriLower))
    }

    /// `turn:` without `transport=tcp` or `transport=tls`. The `#fragment` is dropped before the query is read.
    static func isPlainUdpTurn(_ uriLower: String) -> Bool {
        guard uriLower.hasPrefix("turn:") else { return false }
        let beforeFragment = String(uriLower.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")
        let query: String
        if let queryIdx = beforeFragment.firstIndex(of: "?") {
            query = String(beforeFragment[beforeFragment.index(after: queryIdx)...])
        } else {
            query = ""
        }
        let blocked: Set<String> = ["transport=tcp", "transport=tls"]
        return !query.split(separator: "&").contains { token in
            blocked.contains(token.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    public var prefersTurnRelay: Bool {
        requiresTurnRelay || hasTurnServer
    }

    public func preferredIceServers() -> [String] {
        let relayOnly = requiresTurnRelay
        let ranked: [(Int, String)] = iceServers.compactMap { raw in
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            let lower = trimmed.lowercased()
            guard !Self.isProhibitedUri(lower) else { return nil }
            let prio: Int
            if lower.hasPrefix("turns:") {
                prio = 0
            } else if lower.hasPrefix("turn:") {
                prio = 1
            } else if lower.hasPrefix("stuns:") {
                if relayOnly { return nil }
                prio = 2
            } else if lower.hasPrefix("stun:") {
                if relayOnly { return nil }
                prio = 3
            } else {
                return nil
            }
            return (prio, trimmed)
        }
        return ranked.sorted { $0.0 < $1.0 }.map(\.1)
    }

    public func allowsCandidate(_ type: NhCallIceCandidateType) -> Bool {
        if requiresTurnRelay {
            return type == .relay
        }
        return true
    }

    /// Media goes through the relay; the contact never sees this phone's IP.
    public static let relayedSummary = L10n.Nighthawk.Calls.policyRelayed
    public static let relayPreferredSummary = L10n.Nighthawk.Calls.policyRelayPreferred
    /// Relay-only is on but no relay server is set, so media cannot connect.
    public static let relayMissingSummary = L10n.Nighthawk.Calls.relayMissing
    /// Opt-in direct media: the contact can see this phone's IP.
    public static let directSummary = L10n.Nighthawk.Calls.policyDirect

    public func policySummary() -> String {
        if hasTurnServer && requiresTurnRelay {
            return Self.relayedSummary
        }
        if hasTurnServer {
            return Self.relayPreferredSummary
        }
        if requiresTurnRelay {
            return Self.relayMissingSummary
        }
        return Self.directSummary
    }

    private static let serversDefaultsKey = "nighthawk.rtc.iceServers"
    private static let allowDirectDefaultsKey = "nighthawk.rtc.allowDirectP2p"
    /// Opt-in: reach the call relay over TCP/TLS through Nym or Tor. Off by default.
    public static let relayOverNetworkDefaultsKey = "nighthawk.rtc.relayOverPrivacyNetwork"

    public static func storedServers() -> [String] {
        migrateLegacyIceServersIfNeeded()
        return parseServerList(ChatSecureStorage().rtcIceServers ?? "")
    }

    public static func setStoredServers(_ servers: [String]) {
        let joined = servers
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        let storage = ChatSecureStorage()
        storage.setRtcIceServers(joined.isEmpty ? nil : joined)
        UserDefaults.standard.removeObject(forKey: serversDefaultsKey)
    }

    /// One-time move out of plaintext UserDefaults. The plaintext key is always deleted.
    public static func migrateLegacyIceServersIfNeeded() {
        guard let legacy = UserDefaults.standard.string(forKey: serversDefaultsKey) else { return }
        let storage = ChatSecureStorage()
        if (storage.rtcIceServers ?? "").isEmpty, !legacy.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            storage.setRtcIceServers(legacy)
        }
        UserDefaults.standard.removeObject(forKey: serversDefaultsKey)
    }

    /// Relay list, direct-media opt-in, and privacy-network relay flag. Wallet deletion calls this.
    public static func wipePersistedCallConfig() {
        ChatSecureStorage().setRtcIceServers(nil)
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: serversDefaultsKey)
        defaults.removeObject(forKey: allowDirectDefaultsKey)
        defaults.removeObject(forKey: relayOverNetworkDefaultsKey)
    }

    public static func current(
        disableDirectConnection: Bool,
        relaySocksPort: UInt16? = nil,
        relaySocksUseInProcessAuth: Bool = true
    ) -> NhCallIceConfig {
        let allowDirect = !disableDirectConnection && UserDefaults.standard.bool(forKey: allowDirectDefaultsKey)
        return NhCallIceConfig(
            icePolicy: allowDirect ? .allowDirectWithWarning : .turnRelayOnly,
            iceServers: storedServers(),
            disableDirectConnection: disableDirectConnection,
            relaySocksPort: relaySocksPort,
            relaySocksUseInProcessAuth: relaySocksUseInProcessAuth
        )
    }

    public static func isProhibitedGoogleHost(_ host: String) -> Bool {
        var h = host.lowercased()
        while h.hasSuffix(".") { h.removeLast() }
        return h == "google.com"
            || h.hasSuffix(".google.com")
            || h == "googleusercontent.com"
            || h.hasSuffix(".googleusercontent.com")
    }

    static func extractHost(_ uriLower: String) -> String {
        hostOf(authorityOf(uriLower))
    }

    /// True when either host reading is Google's: after the credentials, and as if there were
    /// none (up to the first `/`, `?`, `#`, or `@`). An `@` in the query or path cannot hide
    /// `stun.l.google.com`.
    static func isProhibitedUri(_ uriLower: String) -> Bool {
        let rest = afterScheme(uriLower)
        let noUserinfo = rest.prefix { char in
            char != "/" && char != "?" && char != "#" && char != "@"
        }
        return isProhibitedGoogleHost(extractHost(uriLower)) || isProhibitedGoogleHost(hostOf(String(noUserinfo)))
    }

    private static func afterScheme(_ uriLower: String) -> String {
        let withoutScheme: String
        if let colon = uriLower.firstIndex(of: ":") {
            withoutScheme = String(uriLower[uriLower.index(after: colon)...])
        } else {
            withoutScheme = uriLower
        }
        return withoutScheme.hasPrefix("//") ? String(withoutScheme.dropFirst(2)) : withoutScheme
    }

    /// `host[:port]` after credentials. Query and fragment are removed before `@`, and `/`
    /// ends the authority only after the last `@`, so a slash inside a TURN password stays.
    private static func authorityOf(_ uriLower: String) -> String {
        let beforeQuery = String(afterScheme(uriLower).split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")
        let beforeFragment = String(beforeQuery.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")
        let afterCredentials: String
        if let at = beforeFragment.lastIndex(of: "@") {
            afterCredentials = String(beforeFragment[beforeFragment.index(after: at)...])
        } else {
            afterCredentials = beforeFragment
        }
        return String(afterCredentials.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")
    }

    private static func hostOf(_ authority: String) -> String {
        if authority.hasPrefix("[") {
            return String(authority.dropFirst().split(separator: "]").first ?? "")
        }
        return String(authority.split(separator: ":").first ?? "")
    }

    /// `host[:port]` with the scheme, `//`, credentials, path and query removed.
    private static func extractAuthority(_ uriLower: String) -> String {
        authorityOf(uriLower)
    }

    /// The port text after the host, or nil when the URI has none.
    private static func extractPort(_ uriLower: String) -> String? {
        let authority = extractAuthority(uriLower)
        let portText: Substring
        if authority.hasPrefix("[") {
            guard let close = authority.firstIndex(of: "]") else { return nil }
            let tail = authority[authority.index(after: close)...]
            portText = tail.hasPrefix(":") ? tail.dropFirst() : tail
        } else if let colon = authority.firstIndex(of: ":") {
            portText = authority[authority.index(after: colon)...]
        } else {
            return nil
        }
        return portText.isEmpty ? nil : String(portText)
    }

    // MARK: Chat settings relay field

    /// Which calls the configured servers can relay (shown under the server field in Chat settings).
    public enum RelayCoverage: Equatable, Sendable {
        /// No server entered.
        case noServer
        /// Only `stun:`/`stuns:`, which cannot relay media.
        case stunOnly
        /// A plain UDP `turn:` server: calls that go direct to the relay.
        case directOnly
        /// A `turns:` or `?transport=tcp` server: calls whose relay goes through Nym or Tor.
        case privacyNetworkOnly
        /// Both kinds.
        case both
    }

    private static let serverSchemes = ["turns:", "turn:", "stuns:", "stun:"]

    /// Server entries from the settings field: one per line (commas also split, as stored).
    public static func parseServerList(_ text: String) -> [String] {
        text
            .split { $0 == "\n" || $0 == "," }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// A `turns:`, `turn:`, `stuns:` or `stun:` URI the call engine can dial: a host, an optional
    /// numeric port, and no Google host. Credentials go in the URI, as
    /// `turns:user:password@host:443?transport=tcp`.
    public static func isSupportedServerUri(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else { return false }
        let lower = trimmed.lowercased()
        guard serverSchemes.contains(where: { lower.hasPrefix($0) }) else { return false }
        let host = extractHost(lower)
        guard !host.isEmpty, !isProhibitedUri(lower) else { return false }
        guard let port = extractPort(lower) else { return true }
        guard let value = Int(port) else { return false }
        return (1...65535).contains(value)
    }

    public static func relayCoverage(_ servers: [String]) -> RelayCoverage {
        let usable = servers
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { isSupportedServerUri($0) }
        let udp = usable.contains { isPlainUdpTurn($0) }
        let stream = usable.contains { isStreamTurn($0) }
        switch (udp, stream) {
        case (true, true): return .both
        case (true, false): return .directOnly
        case (false, true): return .privacyNetworkOnly
        case (false, false): return usable.isEmpty ? .noServer : .stunOnly
        }
    }
}

/// Which local SOCKS proxy the call relay uses, and whether it is blackhawk's own.
public extension NhCallIceConfig {
    /// Local SOCKS port the call relay goes through, or nil for plain UDP TURN: the setting
    /// is off, or chat runs Direct. Nym (the default network) and built-in Arti both listen
    /// on this device.
    static func relaySocksPort(network: NighthawkSetting.PrivacyNetwork, torPort: UInt16) -> UInt16? {
        guard UserDefaults.standard.bool(forKey: relayOverNetworkDefaultsKey) else { return nil }
        switch network {
        case .nym: return NighthawkSetting.PrivacyNetwork.nymSocksPort
        case .tor: return torPort
        case .direct: return nil
        }
    }

    /// Whether the SOCKS port from `relaySocksPort` is blackhawk's own proxy: Nym always is,
    /// Tor only when it runs embedded.
    static func relayUsesInProcessAuth(
        network: NighthawkSetting.PrivacyNetwork,
        useEmbeddedTor: Bool
    ) -> Bool {
        network != .tor || useEmbeddedTor
    }
}

public enum NhCallSignal {
    public static let prefix = "NHCALL1:"
    public static let maxWireBytes = 512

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
        let fingerprint = frame.dtlsFpHex.isEmpty ? "-" : frame.dtlsFpHex
        return "\(prefix)\(letter)|\(frame.callId)|\(frame.unixS)|\(video)|\(ufrag)|\(fingerprint)"
    }

    private static let kindByLetter: [String: NhCallKind] = [
        "O": .offer,
        "A": .answer,
        "R": .ringing,
        "H": .hangup,
        "X": .reject
    ]

    public static func decode(_ raw: String, nowUnixS: UInt64) -> NhCallFrame? {
        guard let parts = splitSignal(raw), parts.count == 6 else { return nil }
        guard let kind = kindByLetter[parts[0]], validCallId(parts[1]), let unixS = UInt64(parts[2]) else {
            return nil
        }
        guard let video = videoFlag(parts[3]),
              let ufrag = dashToken(parts[4], validUfrag),
              let fingerprint = dashToken(parts[5], validFp),
              timestampFresh(unixS, now: nowUnixS, ttl: callTTL(kind)) else {
            return nil
        }
        return NhCallFrame(
            kind: kind,
            callId: parts[1],
            unixS: unixS,
            video: video,
            iceUfrag: ufrag,
            dtlsFpHex: fingerprint
        )
    }

    private static func splitSignal(_ raw: String) -> [String]? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(prefix) else { return nil }
        let rest = String(trimmed.dropFirst(prefix.count))
        return rest.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
    }

    private static func videoFlag(_ token: String) -> Bool? {
        switch token {
        case "0": return false
        case "1": return true
        default: return nil
        }
    }

    private static func dashToken(_ token: String, _ valid: (String) -> Bool) -> String? {
        if token == "-" { return "" }
        if valid(token) { return token }
        return nil
    }

    private static func callTTL(_ kind: NhCallKind) -> UInt64 {
        switch kind {
        case .offer: return 45
        case .answer: return 30
        default: return 120
        }
    }

    private static func timestampFresh(_ unixS: UInt64, now: UInt64, ttl: UInt64) -> Bool {
        if unixS > now &+ 10 { return false }
        if now >= unixS && now - unixS > ttl { return false }
        return true
    }

    public static func encodeCandidate(_ candidate: NhCallIceCandidate) -> String? {
        guard validCallId(candidate.callId),
              candidate.port > 0,
              isValidIpLiteral(candidate.address) else {
            return nil
        }
        if !candidate.iceUfrag.isEmpty && !validUfrag(candidate.iceUfrag) { return nil }
        if !candidate.icePwd.isEmpty && !validIcePwd(candidate.icePwd) { return nil }
        let ufrag = candidate.iceUfrag.isEmpty ? "-" : candidate.iceUfrag
        let pwd = candidate.icePwd.isEmpty ? "-" : candidate.icePwd
        let address = candidate.address.trimmingCharacters(in: .whitespacesAndNewlines)
        let kind = candidate.candidateType.rawValue
        let transport = candidate.transport.rawValue
        let fields = [
            "\(prefix)C",
            candidate.callId,
            "\(candidate.unixS)",
            "\(kind)",
            "\(transport)",
            address,
            "\(candidate.port)",
            ufrag,
            pwd
        ]
        let wire = fields.joined(separator: "|")
        guard wire.utf8.count <= maxWireBytes else { return nil }
        return wire
    }

    public static func decodeCandidate(_ raw: String, nowUnixS: UInt64) -> NhCallIceCandidate? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(prefix) else { return nil }
        let rest = String(trimmed.dropFirst(prefix.count))
        let parts = rest.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 9, parts[0] == "C",
              validCallId(parts[1]),
              let unixS = UInt64(parts[2]),
              parts[3].count == 1,
              parts[4].count == 1,
              let typeChar = parts[3].first,
              let candType = NhCallIceCandidateType(rawValue: typeChar),
              let transChar = parts[4].first,
              let transport = NhCallIceTransport(rawValue: transChar),
              let port = UInt16(parts[6]), port > 0 else {
            return nil
        }
        let address = parts[5].trimmingCharacters(in: .whitespacesAndNewlines)
        guard isValidIpLiteral(address) else { return nil }
        let ufrag: String
        if parts[7] == "-" {
            ufrag = ""
        } else if validUfrag(parts[7]) {
            ufrag = parts[7]
        } else {
            return nil
        }
        let pwd: String
        if parts[8] == "-" {
            pwd = ""
        } else if validIcePwd(parts[8]) {
            pwd = parts[8]
        } else {
            return nil
        }
        if unixS > nowUnixS &+ 10 { return nil }
        if nowUnixS >= unixS && nowUnixS - unixS > 120 { return nil }
        return NhCallIceCandidate(
            callId: parts[1],
            unixS: unixS,
            candidateType: candType,
            transport: transport,
            address: address,
            port: port,
            iceUfrag: ufrag,
            icePwd: pwd
        )
    }

    /// Symmetric 6-digit Short Authentication String (`"123 456"`) matching `blackhawk-rtc::derive_call_sas`.
    public static func deriveSas(callId: String, fpA: String, fpB: String) -> String? {
        guard validCallId(callId), validFp(fpA), validFp(fpB) else { return nil }
        if !hasUsableDtlsHex(fpA) || !hasUsableDtlsHex(fpB) { return nil }
        let (first, second) = fpA <= fpB ? (fpA, fpB) : (fpB, fpA)
        let digest = Array(SHA256.hash(data: Data("nh-call-sas-v1|\(callId)|\(first)|\(second)".utf8)))
        let rawVal = (UInt32(digest[0]) << 24)
            | (UInt32(digest[1]) << 16)
            | (UInt32(digest[2]) << 8)
            | UInt32(digest[3])
        let code = rawVal % 1_000_000
        return String(format: "%03u %03u", code / 1_000, code % 1_000)
    }

    /// 64 lowercase hex digits with at least one non-zero. All-zero is not a DTLS fingerprint.
    public static func hasUsableDtlsHex(_ hex: String) -> Bool {
        guard validFp(hex) else { return false }
        return hex.contains { $0 != "0" }
    }

    private static func validCallId(_ id: String) -> Bool {
        id.count == 16 && id.allSatisfy { $0.isHexDigit && !$0.isUppercase }
    }

    private static func validUfrag(_ token: String) -> Bool {
        (4...16).contains(token.count) && token.allSatisfy(\.isAsciiAlnum)
    }

    private static func validFp(_ token: String) -> Bool {
        token.count == 64 && token.allSatisfy { $0.isHexDigit && !$0.isUppercase }
    }

    private static func validIcePwd(_ token: String) -> Bool {
        (16...64).contains(token.count) && token.allSatisfy { $0.isAsciiAlnum || $0 == "+" || $0 == "/" }
    }

    private static func isValidIpLiteral(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("|") else { return false }
        var addr4 = in_addr()
        if inet_pton(AF_INET, trimmed, &addr4) == 1 { return true }
        var addr6 = in6_addr()
        if inet_pton(AF_INET6, trimmed, &addr6) == 1 { return true }
        return false
    }
}

private extension Character {
    var isAsciiAlnum: Bool {
        guard let v = asciiValue else { return false }
        return (v >= 48 && v <= 57) || (v >= 65 && v <= 90) || (v >= 97 && v <= 122)
    }
}

/// Holds remote `NHCALL1:C` candidates that arrive before the call they belong to exists.
///
/// DarkIRC delivers EventGraph events in DAG order, not send order, so a trickled candidate can
/// land just before its offer. Memory only, per peer and call id, bounded in count and age.
public struct EarlyCallCandidateBuffer: Equatable, Sendable {
    public struct Entry: Equatable, Sendable {
        public let peer: String
        public let callId: String
        public let wire: String
        public let receivedAt: Date
    }

    public static let maxEntries = 32
    public static let maxAge: TimeInterval = 60

    public private(set) var entries: [Entry] = []

    public init() {}

    public mutating func hold(peer: String, callId: String, wire: String, now: Date = Date()) {
        let trimmedPeer = peer.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedWire = wire.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPeer.isEmpty, !callId.isEmpty, !trimmedWire.isEmpty else { return }
        prune(now: now)
        guard !entries.contains(where: { $0.peer == trimmedPeer && $0.wire == trimmedWire }) else { return }
        if entries.count >= Self.maxEntries {
            entries.removeFirst(entries.count - Self.maxEntries + 1)
        }
        entries.append(Entry(peer: trimmedPeer, callId: callId, wire: trimmedWire, receivedAt: now))
    }

    /// Removes and returns the fresh wires held for `peer` and `callId`, oldest first.
    public mutating func take(peer: String, callId: String, now: Date = Date()) -> [String] {
        prune(now: now)
        let trimmedPeer = peer.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = entries.filter {
            $0.peer.caseInsensitiveCompare(trimmedPeer) == .orderedSame && $0.callId == callId
        }
        guard !matches.isEmpty else { return [] }
        entries.removeAll {
            $0.peer.caseInsensitiveCompare(trimmedPeer) == .orderedSame && $0.callId == callId
        }
        return matches.map(\.wire)
    }

    private mutating func prune(now: Date) {
        entries.removeAll { now.timeIntervalSince($0.receivedAt) > Self.maxAge }
    }
}
