//
//  NighthawkIdentityBridge.swift
//  DarkfiCore
//
//  FFI-ready bridge for Nighthawk Identity (nhid1...), contact cards (nighthawk://card),
//  and symmetric NHID safety numbers.
//
//  NOTE: UniFFI bindings in blackhawk.swift / DarkfiCore.xcframework are not
//  regenerated in this sprint. `nhidRootFromWalletMnemonic` and `deriveNhIdentity`
//  intentionally return `nil` until `./scripts/build-darkfi-mobile-ffi-ios.sh`
//  exposes the Rust NHID derivation functions.
//

import CryptoKit
import Foundation

public struct NhidIdentitySnapshot: Equatable, Codable, Sendable {
    public let nhid: String
    public let personaIndex: UInt32
    public let dmEpoch: UInt64
    public let dmPublicKeyB58: String
    public let dmSecretKeyB58: String

    public init(
        nhid: String,
        personaIndex: UInt32,
        dmEpoch: UInt64,
        dmPublicKeyB58: String,
        dmSecretKeyB58: String = ""
    ) {
        self.nhid = nhid
        self.personaIndex = personaIndex
        self.dmEpoch = dmEpoch
        self.dmPublicKeyB58 = dmPublicKeyB58
        self.dmSecretKeyB58 = dmSecretKeyB58
    }
}

public struct NhidParsedCard: Equatable, Sendable {
    public let nhid: String?
    public let dmPublicKeyB58: String
    public let dmEpoch: UInt64?
    public let nickname: String?
    public let walletAddress: String?
    public let capabilities: [String]
    public let ratchetCapable: Bool

    public init(
        nhid: String? = nil,
        dmPublicKeyB58: String,
        dmEpoch: UInt64? = nil,
        nickname: String? = nil,
        walletAddress: String? = nil,
        capabilities: [String] = [],
        ratchetCapable: Bool = false
    ) {
        self.nhid = nhid
        self.dmPublicKeyB58 = dmPublicKeyB58
        self.dmEpoch = dmEpoch
        self.nickname = nickname
        self.walletAddress = walletAddress
        self.capabilities = capabilities
        self.ratchetCapable = ratchetCapable
    }
}

public enum NighthawkIdentityBridge {
    public static let defaultCapabilities: [String] = ["dm", "dr", "rtc-audio", "rtc-video"]

    /// Derives the root NH identity secret from a BIP-39 mnemonic.
    /// Stub returning `nil` until `DarkfiCore` regenerates UniFFI bindings.
    public static func nhidRootFromWalletMnemonic(_ words: [String]) -> Data? {
        guard !words.isEmpty else { return nil }
        return nil
    }

    /// Derives a persona NH identity and epoch-scoped DM keypair from `nhidRoot`.
    /// Stub returning `nil` until `DarkfiCore` regenerates UniFFI bindings.
    public static func deriveNhIdentity(
        nhidRoot: Data,
        personaIndex: UInt32 = 0,
        dmEpoch: UInt64 = 0
    ) -> NhidIdentitySnapshot? {
        guard !nhidRoot.isEmpty else { return nil }
        _ = personaIndex
        _ = dmEpoch
        return nil
    }

    /// Formats a `nighthawk://card?...` contact card URI.
    /// Never embeds a static `drk:` wallet address.
    public static func formatContactCard(
        nhidRoot: Data? = nil,
        nhid: String? = nil,
        dmPublicKeyB58: String,
        dmEpoch: UInt64 = 0,
        nickname: String? = nil,
        capabilities: [String] = defaultCapabilities
    ) -> String {
        let derived = nhidRoot.flatMap { deriveNhIdentity(nhidRoot: $0, personaIndex: 0, dmEpoch: dmEpoch) }
        let trimmedNhid = nhid?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveNhid = (trimmedNhid?.isEmpty == false ? trimmedNhid : nil) ?? derived?.nhid

        let trimmedDm = dmPublicKeyB58.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveDm = !trimmedDm.isEmpty ? trimmedDm : (derived?.dmPublicKeyB58 ?? "")

        guard effectiveNhid != nil || !effectiveDm.isEmpty else { return "" }

        var components = URLComponents()
        components.scheme = "nighthawk"
        components.host = "card"

        var items: [URLQueryItem] = []
        if let effectiveNhid {
            items.append(URLQueryItem(name: "id", value: effectiveNhid))
        }
        if !effectiveDm.isEmpty {
            items.append(URLQueryItem(name: "dm", value: effectiveDm))
        }
        items.append(URLQueryItem(name: "ep", value: String(dmEpoch)))

        let cleanCaps = capabilities
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if !cleanCaps.isEmpty {
            items.append(URLQueryItem(name: "cap", value: cleanCaps.joined(separator: ",")))
        }
        if let nick = nickname?.trimmingCharacters(in: .whitespacesAndNewlines), !nick.isEmpty {
            items.append(URLQueryItem(name: "nick", value: nick))
        }

        components.queryItems = items
        return components.string ?? ""
    }

    /// Parses `nighthawk://card?...`, JSON contact cards (`{"id":...}`), legacy `nighthawk://contact?...`,
    /// `!darkfi-dm-pubkey:<bs58>`, `drk:`/`darkfi:` URIs, and raw 32-byte Base58 DM keys.
    public static func parseContactCard(_ raw: String) -> NhidParsedCard? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let lower = trimmed.lowercased()
        if lower.hasPrefix("nighthawk://card"),
           let components = URLComponents(string: trimmed) {
            return parseCardComponents(components)
        }

        if trimmed.hasPrefix("{") && trimmed.hasSuffix("}"),
           let card = parseJsonCard(trimmed) {
            return card
        }

        if lower.hasPrefix("nighthawk://contact"),
           let components = URLComponents(string: trimmed) {
            return parseLegacyContactComponents(components)
        }

        if let markerRange = trimmed.range(of: "!darkfi-dm-pubkey:") {
            let afterPrefix = trimmed[markerRange.upperBound...]
            let key = String(afterPrefix.prefix(while: { $0.isLetter || $0.isNumber }))
            if key.count >= 32, decodeBase58(key) != nil {
                return NhidParsedCard(dmPublicKeyB58: key)
            }
        }

        if lower.hasPrefix("drk:") || lower.hasPrefix("darkfi:") {
            return parseDrkAddressUri(trimmed)
        }

        if !trimmed.contains(where: \.isWhitespace),
           let decoded = decodeBase58(trimmed),
           decoded.count == 32 {
            return NhidParsedCard(dmPublicKeyB58: trimmed)
        }

        return nil
    }

    /// Symmetric 10x5-digit safety number derived over sorted NH IDs via SHA-256.
    public static func safetyNumberForNhids(localNhid: String, peerNhid: String) -> String {
        let a = localNhid.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = peerNhid.trimmingCharacters(in: .whitespacesAndNewlines)
        let ordered = [a, b].sorted()
        let material = "nhid-safety-v1|\(ordered[0])|\(ordered[1])"
        let digest = Array(SHA256.hash(data: Data(material.utf8)))
        let groups = (0..<10).map { idx in
            let offset = idx * 3
            let chunk =
                (Int(digest[offset]) << 16)
                    | (Int(digest[offset + 1]) << 8)
                    | Int(digest[offset + 2])
            return String(format: "%05d", chunk % 100_000)
        }
        return groups.joined(separator: " ")
    }

    /// Abbreviated `nhid1…` representation for list rows and headers.
    public static func shortNhid(_ nhid: String) -> String {
        let trimmed = nhid.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > 18 else { return trimmed }
        return "\(trimmed.prefix(10))…\(trimmed.suffix(6))"
    }
}

// MARK: - Parsing & Base58 Helpers
private extension NighthawkIdentityBridge {
    static func queryValue(_ items: [URLQueryItem], names: String...) -> String? {
        for name in names {
            if let value = items.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame })?.value?
                .trimmingCharacters(in: .whitespacesAndNewlines),
               !value.isEmpty {
                return value
            }
        }
        return nil
    }

    static func parseCapabilities(_ raw: String?) -> [String] {
        guard let raw else { return [] }
        return raw
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    static func parseCardComponents(_ components: URLComponents) -> NhidParsedCard? {
        let items = components.queryItems ?? []
        let nhid = queryValue(items, names: "id", "nhid", "nh_id")
        let dm = queryValue(items, names: "dm", "k", "pubkey", "key", "dm_pubkey", "dmPublicKey") ?? ""
        let ep = queryValue(items, names: "ep", "epoch", "dm_epoch", "dmEpoch").flatMap { UInt64($0) }
        let nick = queryValue(items, names: "nick", "nickname", "name", "label")
        let caps = parseCapabilities(queryValue(items, names: "cap", "caps", "capabilities"))
        let drRaw = queryValue(items, names: "dr")
        let drFlag = drRaw == "1" || drRaw?.caseInsensitiveCompare("true") == .orderedSame
        guard nhid != nil || !dm.isEmpty else { return nil }
        return NhidParsedCard(
            nhid: nhid,
            dmPublicKeyB58: dm,
            dmEpoch: ep,
            nickname: nick,
            walletAddress: nil,
            capabilities: caps,
            ratchetCapable: caps.contains("dr") || drFlag
        )
    }

    static func parseLegacyContactComponents(_ components: URLComponents) -> NhidParsedCard? {
        let items = components.queryItems ?? []
        let nhid = queryValue(items, names: "id", "nhid", "nh_id")
        let nick = queryValue(items, names: "nick", "nickname", "name", "label")
        let dm = queryValue(items, names: "dm", "k", "pubkey", "key", "dm_pubkey", "dmPublicKey") ?? ""
        let addr = queryValue(items, names: "addr", "address", "wallet", "walletAddress")
        let ep = queryValue(items, names: "ep", "epoch", "dm_epoch", "dmEpoch").flatMap { UInt64($0) }
        let caps = parseCapabilities(queryValue(items, names: "cap", "caps", "capabilities"))
        let drRaw = queryValue(items, names: "dr")
        let drFlag = drRaw == "1" || drRaw?.caseInsensitiveCompare("true") == .orderedSame
        guard !dm.isEmpty || addr != nil else { return nil }
        return NhidParsedCard(
            nhid: nhid,
            dmPublicKeyB58: dm,
            dmEpoch: ep,
            nickname: nick,
            walletAddress: addr,
            capabilities: caps,
            ratchetCapable: drFlag || caps.contains("dr")
        )
    }

    static func parseJsonCard(_ json: String) -> NhidParsedCard? {
        guard let data = json.data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        func stringField(_ keys: String...) -> String? {
            for key in keys {
                if let val = (dict[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !val.isEmpty {
                    return val
                }
            }
            return nil
        }

        let nhid = stringField("id", "nhid", "nh_id")
        let dm = stringField("dm", "dmPublicKey", "dm_pubkey", "pubkey", "k") ?? ""
        guard nhid != nil || !dm.isEmpty else { return nil }

        let nick = stringField("nick", "nickname", "name", "label")
        let addr = stringField("addr", "address", "walletAddress")

        var epoch: UInt64?
        for key in ["ep", "epoch", "dmEpoch", "dm_epoch"] {
            if let num = dict[key] as? NSNumber {
                if num.int64Value >= 0 {
                    epoch = num.uint64Value
                    break
                }
            } else if let str = dict[key] as? String, let parsed = UInt64(str) {
                epoch = parsed
                break
            }
        }

        var caps: [String] = []
        for key in ["cap", "caps", "capabilities"] {
            if let arr = dict[key] as? [String] {
                caps = arr.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                break
            } else if let str = dict[key] as? String {
                caps = parseCapabilities(str)
                break
            }
        }
        let drFlag = (dict["dr"] as? Bool == true)
            || ((dict["dr"] as? String) == "1")
            || ((dict["dr"] as? String)?.caseInsensitiveCompare("true") == .orderedSame)

        return NhidParsedCard(
            nhid: nhid,
            dmPublicKeyB58: dm,
            dmEpoch: epoch,
            nickname: nick,
            walletAddress: addr,
            capabilities: caps,
            ratchetCapable: caps.contains("dr") || drFlag
        )
    }

    static func parseDrkAddressUri(_ raw: String) -> NhidParsedCard? {
        let lower = raw.lowercased()
        let withoutScheme: String
        if lower.hasPrefix("drk:") {
            withoutScheme = String(raw.dropFirst(4))
        } else if lower.hasPrefix("darkfi:") {
            withoutScheme = String(raw.dropFirst(7))
        } else {
            return nil
        }
        let clean = withoutScheme.hasPrefix("//") ? String(withoutScheme.dropFirst(2)) : withoutScheme
        let address = String(clean.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else { return nil }
        return NhidParsedCard(dmPublicKeyB58: "", walletAddress: address)
    }

    static let base58Alphabet = Array("123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz")

    static func decodeBase58(_ string: String) -> [UInt8]? {
        guard !string.isEmpty else { return nil }
        var digits: [UInt8] = []

        for char in string {
            guard let index = base58Alphabet.firstIndex(of: char) else { return nil }
            var carry = index
            for j in 0..<digits.count {
                carry += Int(digits[j]) * 58
                digits[j] = UInt8(carry & 0xFF)
                carry >>= 8
            }
            while carry > 0 {
                digits.append(UInt8(carry & 0xFF))
                carry >>= 8
            }
        }

        for char in string {
            if char != "1" { break }
            digits.append(0)
        }

        return digits.reversed()
    }
}
