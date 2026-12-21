//
//  NhRtcProxyAuth.swift
//  Home
//
//  RFC 1929 credentials for the SOCKS proxy that relayed calls reach TURN through.
//

import DarkfiCore
import Foundation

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
