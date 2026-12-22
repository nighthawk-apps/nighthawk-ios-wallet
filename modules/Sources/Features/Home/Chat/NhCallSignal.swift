import Foundation
import Generated
import Models
import WalletStorage

/// What a call frame is about. Matches `blackhawk-rtc` `signaling.rs` and Android `NhCallSignal.kt`.
public enum NhCallKind: String, CaseIterable, Equatable, Sendable {
    case offer = "O"
    case answer = "A"
    case ringing = "R"
    case hangup = "H"
    case reject = "X"
    case candidate = "C"

    /// Offer and answer carry a `0` or `1` for video.
    var hasVideoField: Bool { self == .offer || self == .answer }

    var fieldCount: Int {
        switch self {
        case .offer, .answer: return 8
        case .candidate: return 6
        case .ringing, .hangup, .reject: return 3
        }
    }

    /// Seconds. Older frames are chat history, not a live call.
    var timeToLive: UInt64 {
        switch self {
        case .offer: return 45
        case .answer: return 30
        case .ringing, .hangup, .reject, .candidate: return 120
        }
    }
}

public struct NhCallFrame: Equatable, Sendable {
    public var kind: NhCallKind
    public var callId: String
    public var unixS: UInt64
    /// Offers and answers only.
    public var video: Bool

    public init(kind: NhCallKind, callId: String, unixS: UInt64, video: Bool = false) {
        self.kind = kind
        self.callId = callId
        self.unixS = unixS
        self.video = video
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
    /// External SOCKS host configured by the user when `relaySocksUseInProcessAuth` is false.
    /// `BlackhawkRtc` only dials loopback `127.0.0.1:<port>`, so a non-loopback host fails closed.
    public var relaySocksHost: String?

    public init(
        icePolicy: IcePolicy = .turnRelayOnly,
        iceServers: [String] = [],
        disableDirectConnection: Bool = false,
        relaySocksPort: UInt16? = nil,
        relaySocksUseInProcessAuth: Bool = true,
        relaySocksHost: String? = nil
    ) {
        self.icePolicy = icePolicy
        self.iceServers = iceServers
        self.disableDirectConnection = disableDirectConnection
        self.relaySocksPort = relaySocksPort
        self.relaySocksUseInProcessAuth = relaySocksUseInProcessAuth
        self.relaySocksHost = relaySocksHost
    }

    public var requiresTurnRelay: Bool {
        icePolicy == .turnRelayOnly || disableDirectConnection || relaySocksPort != nil
    }

    /// True when at least one relay the call engine can use is configured: a plain UDP `turn:`
    /// entry normally, or a `turns:` entry when the relay goes through `relaySocksPort`. Anything else must not report "Relayed".
    public var hasTurnServer: Bool {
        iceServers.contains { raw in
            let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let usable = relaySocksPort != nil ? Self.isStreamTurn(lower) : Self.isPlainUdpTurn(lower)
            return usable && !Self.isProhibitedUri(lower)
        }
    }

    /// `turns:`: what the engine dials through a SOCKS proxy.
    static func isStreamTurn(_ uriLower: String) -> Bool {
        uriLower.hasPrefix("turns:")
    }

    /// `turn:` without `transport=tcp` or `transport=tls`. Both `#fragment` and `userinfo@`
    /// are stripped before reading the query so a `?` inside TURN credentials cannot hide `?transport=tcp`.
    static func isPlainUdpTurn(_ uriLower: String) -> Bool {
        guard uriLower.hasPrefix("turn:") else { return false }
        let beforeFragment = String(uriLower.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")
        let rest = afterScheme(beforeFragment)
        let afterUserinfo: Substring
        if let at = rest.lastIndex(of: "@") {
            afterUserinfo = rest[rest.index(after: at)...]
        } else {
            afterUserinfo = rest[...]
        }
        let query: String
        if let queryIdx = afterUserinfo.firstIndex(of: "?") {
            query = String(afterUserinfo[afterUserinfo.index(after: queryIdx)...])
        } else {
            query = ""
        }
        let blocked: Set<String> = ["transport=tcp", "transport=tls"]
        return !query.split(separator: "&").contains { token in
            blocked.contains(token.trimmingCharacters(in: .whitespacesAndNewlines))
        }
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
        relaySocksUseInProcessAuth: Bool = true,
        relaySocksHost: String? = nil
    ) -> NhCallIceConfig {
        let allowDirect = !disableDirectConnection && UserDefaults.standard.bool(forKey: allowDirectDefaultsKey)
        return NhCallIceConfig(
            icePolicy: allowDirect ? .allowDirectWithWarning : .turnRelayOnly,
            iceServers: storedServers(),
            disableDirectConnection: disableDirectConnection,
            relaySocksPort: relaySocksPort,
            relaySocksUseInProcessAuth: relaySocksUseInProcessAuth,
            relaySocksHost: relaySocksHost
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
}

// MARK: - Chat settings relay field
public extension NhCallIceConfig {
    /// Which calls the configured servers can relay (shown under the server field in Chat settings).
    enum RelayCoverage: Equatable, Sendable {
        /// No server entered.
        case noServer
        /// Only `stun:`/`stuns:`, which cannot relay media.
        case stunOnly
        /// A plain UDP `turn:` server: calls that go direct to the relay.
        case directOnly
        /// A `turns:` server: calls whose relay goes through Nym or Tor.
        case privacyNetworkOnly
        /// Both kinds.
        case both
    }

    private static let serverSchemes = ["turns:", "turn:", "stuns:", "stun:"]

    /// Server entries from the settings field: one per line (commas also split, as stored).
    static func parseServerList(_ text: String) -> [String] {
        text
            .split { $0 == "\n" || $0 == "," }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// A `turns:`, `turn:`, `stuns:` or `stun:` URI the call engine can dial: a host, an optional
    /// numeric port, and no Google host. Credentials go in the URI, as
    /// `turns:user:password@host:443?transport=tcp`. Never `turn:` over TCP, which would show the
    /// login to the Tor exit.
    static func isSupportedServerUri(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else { return false }
        let lower = trimmed.lowercased()
        guard serverSchemes.contains(where: { lower.hasPrefix($0) }),
              !lower.hasPrefix("turn:") || isPlainUdpTurn(lower) else { return false }
        let host = extractHost(lower)
        guard !host.isEmpty, !isProhibitedUri(lower) else { return false }
        guard let port = extractPort(lower) else { return true }
        guard let value = Int(port) else { return false }
        return (1...65535).contains(value)
    }

    static func relayCoverage(_ servers: [String]) -> RelayCoverage {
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

/// Reads the header of a call frame: what it is, which call it belongs to and whether it is still
/// fresh. That is all the app needs to route it. The call engine writes every frame and checks the
/// rest of the ones it receives.
public enum NhCallSignal {
    private static let version = "2"
    private static let clockSkew: UInt64 = 10

    /// A call frame of any app version. Never show these as chat: candidates hold IP addresses.
    public static func isCall(_ text: String) -> Bool {
        split(text) != nil
    }

    /// The header of `raw`, or nil when it is malformed, expired or of another version.
    public static func decode(_ raw: String, nowUnixS: UInt64) -> NhCallFrame? {
        guard let (frameVersion, fields) = split(raw), frameVersion == version,
              let frame = header(fields, nowUnixS: nowUnixS),
              fields.count == frame.kind.fieldCount,
              !frame.kind.hasVideoField || ["0", "1"].contains(fields[3]) else {
            return nil
        }
        return frame
    }

    /// The call id of a fresh offer that another version of the app made. We cannot answer it.
    public static func callIdOfForeignOffer(_ raw: String, nowUnixS: UInt64) -> String? {
        guard let (frameVersion, fields) = split(raw), frameVersion != version,
              let frame = header(fields, nowUnixS: nowUnixS), frame.kind == .offer else {
            return nil
        }
        return frame.callId
    }

    /// `NHCALL<version>:<field>|<field>…`
    private static func split(_ raw: String) -> (version: Substring, fields: [Substring])? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.hasPrefix("NHCALL"), let colon = text.firstIndex(of: ":") else { return nil }
        let frameVersion = text[..<colon].dropFirst("NHCALL".count)
        guard !frameVersion.isEmpty, frameVersion.utf8.allSatisfy(isDigit) else { return nil }
        let fields = text[text.index(after: colon)...].split(separator: "|", omittingEmptySubsequences: false)
        return (frameVersion, fields)
    }

    /// `kind|callId|unixS`, then for an offer or answer `video`.
    private static func header(_ fields: [Substring], nowUnixS: UInt64) -> NhCallFrame? {
        guard fields.count >= 3,
              let kind = NhCallKind(rawValue: String(fields[0])),
              isCallId(fields[1]),
              fields[2].utf8.allSatisfy(isDigit),
              let unixS = UInt64(fields[2]) else {
            return nil
        }
        let fresh = unixS > nowUnixS
            ? unixS - nowUnixS <= clockSkew
            : nowUnixS - unixS <= kind.timeToLive
        guard fresh else { return nil }
        let video = fields.count > 3 && fields[3] == "1"
        return NhCallFrame(kind: kind, callId: String(fields[1]), unixS: unixS, video: video)
    }

    private static func isCallId(_ field: Substring) -> Bool {
        field.utf8.count == 16 && field.utf8.allSatisfy { isDigit($0) || (UInt8(ascii: "a")...UInt8(ascii: "f")).contains($0) }
    }

    private static func isDigit(_ byte: UInt8) -> Bool {
        (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte)
    }
}

/// Holds remote `NHCALL2:C` candidates that arrive before the call they belong to exists.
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
