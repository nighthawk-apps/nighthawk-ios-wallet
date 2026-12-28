import Foundation

/// Safe wrappers around UniFFI Arti Tor and Nym mixnet exports.
///
/// Captures module-level UniFFI free functions before `DarkfiFfiSafe` method
/// names would shadow them.
private let ffiIsArtiRunning: () -> Bool = { isArtiRunning() }
private let ffiStopArtiProxy: () -> Void = { stopArtiProxy() }
private let ffiStartArtiProxy: (String) throws -> Bool = { try startArtiProxy(socksListen: $0) }
private let ffiIsNymRunning: () -> Bool = { isNymRunning() }
private let ffiNymStatus: () -> String = { nymStatus() }
private let ffiStopNymProxy: () -> Void = { stopNymProxy() }
private let ffiStartNymProxy: (String) throws -> Bool = { try startNymProxy(socksListen: $0) }
private let ffiTransportSnapshot: () -> String = { transportSnapshotJson() }

public enum DarkfiFfiSafe {
    public static func isArtiRunning() -> Bool {
        ffiIsArtiRunning()
    }

    public static func startArtiProxySafely(socksPort: UInt16) -> Bool {
        do {
            return try ffiStartArtiProxy(String(socksPort))
        } catch {
            return false
        }
    }

    public static func stopArtiProxy() {
        ffiStopArtiProxy()
    }

    /// True only once the Nym mixnet tunnel has genuinely come up.
    public static func isNymRunning() -> Bool {
        ffiIsNymRunning()
    }

    /// Starts the Nym SOCKS proxy in the background. Poll `isNymRunning()` for readiness.
    public static func startNymProxySafely(socksPort: UInt16) -> Bool {
        do {
            return try ffiStartNymProxy(String(socksPort))
        } catch {
            return false
        }
    }

    public static func stopNymProxy() {
        ffiStopNymProxy()
    }

    /// `stopped` | `bootstrapping` | `connected` | `reconnecting` | `failed`.
    public static func nymStatus() -> String {
        ffiNymStatus()
    }

    /// The port to dial for a Nym proxy that was asked to listen on `configured`. Rust takes a free
    /// port when another app holds that one, and the other app must not get our traffic.
    ///
    /// The wallet and DarkIRC do not need this. Rust looks the port up for them.
    public static func nymDialPort(_ configured: UInt16) -> UInt16 {
        nymDialPort(configured, snapshotJson: ffiTransportSnapshot())
    }

    static func nymDialPort(_ configured: UInt16, snapshotJson: String) -> UInt16 {
        struct Snapshot: Decodable {
            let kind: String
            let socksPort: UInt16?
        }
        guard let snapshot = try? JSONDecoder().decode(Snapshot.self, from: Data(snapshotJson.utf8)),
              snapshot.kind == "nym" else {
            return configured
        }
        return snapshot.socksPort ?? configured
    }
}
