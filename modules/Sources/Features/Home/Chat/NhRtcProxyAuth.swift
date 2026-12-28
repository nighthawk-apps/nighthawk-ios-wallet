//
//  NhRtcProxyAuth.swift
//  Home
//
//  RFC 1929 credentials for the SOCKS proxy that relayed calls reach TURN through.
//

import DarkfiCore
import Foundation
import Generated
import Models

/// Blackhawk's in-process Tor and Nym proxies refuse unauthenticated SOCKS, so a
/// relayed call that omits these cannot reach TURN. With no credentials the call
/// still fails closed: the proxy rejects it and nothing falls back to plain UDP.
struct NhRtcProxyAuth: Equatable, CustomStringConvertible, CustomDebugStringConvertible {
    let username: String
    let password: String

    var description: String { "NhRtcProxyAuth(<redacted>)" }
    var debugDescription: String { description }

    /// Credentials only when TURN goes through blackhawk's own SOCKS proxy. A plain-UDP
    /// call never reads them, and an external Tor proxy never receives them: the engine
    /// then offers no-auth and isolates the call with a random username.
    static func forRelay(
        port: UInt16?,
        inProcessProxy: Bool = true,
        readJson: () -> String = { transportSocksAuthJson() }
    ) -> NhRtcProxyAuth? {
        guard port != nil, inProcessProxy else { return nil }
        return parse(readJson())
    }

    static func parse(_ raw: String) -> NhRtcProxyAuth? {
        guard let data = raw.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let user = json["username"] as? String, !user.isEmpty,
              let pass = json["password"] as? String, !pass.isEmpty else {
            return nil
        }
        return NhRtcProxyAuth(username: user, password: pass)
    }
}

/// Which local SOCKS proxy the call relay uses, and whether it is blackhawk's own.
public extension NhCallIceConfig {
    enum RelaySocksResolution: Equatable, Sendable {
        case direct
        case loopback(port: UInt16, inProcessAuth: Bool)
        case unsupportedRemoteHost(String)
    }

    static let unsupportedRemoteSocksError = L10n.Nighthawk.Calls.remoteProxyUnsupported

    /// True when an external Tor SOCKS proxy points to a host the RTC engine cannot dial
    /// (anything other than IPv4 loopback `127.0.0.1` / `localhost`, including IPv6 `::1`).
    var hasUnsupportedRemoteRelaySocks: Bool {
        guard relaySocksPort != nil,
              !relaySocksUseInProcessAuth,
              let host = relaySocksHost?.trimmingCharacters(in: .whitespacesAndNewlines),
              !host.isEmpty else {
            return false
        }
        return !TorDarkfidEndpoint.isIPv4LoopbackHost(host)
    }

    /// Resolves the call relay's SOCKS proxy: plain UDP TURN only when direct connections are
    /// allowed, and the setting is off or chat runs Direct. Fails closed when external Tor is
    /// configured with a remote or IPv6 (`::1`) host, because the RTC engine only dials
    /// `127.0.0.1:<port>`.
    static func resolveRelaySocks(
        network: NighthawkSetting.PrivacyNetwork,
        torPort: UInt16,
        torHost: String?,
        useEmbeddedTor: Bool,
        disableDirectConnection: Bool,
        nymPort: UInt16 = DarkfiFfiSafe.nymDialPort(NighthawkSetting.PrivacyNetwork.nymSocksPort),
        relayOverNetwork: Bool = UserDefaults.standard.bool(forKey: relayOverNetworkDefaultsKey)
    ) -> RelaySocksResolution {
        guard relayOverNetwork || disableDirectConnection else { return .direct }
        switch network {
        case .direct where !disableDirectConnection:
            return .direct
        case .direct, .nym:
            return .loopback(port: nymPort, inProcessAuth: true)
        case .tor:
            if useEmbeddedTor {
                return .loopback(port: torPort, inProcessAuth: true)
            }
            let trimmed = (torHost ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || TorDarkfidEndpoint.isIPv4LoopbackHost(trimmed) {
                return .loopback(port: torPort, inProcessAuth: false)
            }
            return .unsupportedRemoteHost(trimmed)
        }
    }
}
