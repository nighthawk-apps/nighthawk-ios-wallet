//
//  NighthawkIdentityBridge.swift
//  DarkfiCore
//
//  FFI-ready bridge for Nighthawk Identity (nhid1...), contact cards (nighthawk://card),
//  Ed25519 signature verification over canonical Rust card bytes, and symmetric NHID safety numbers.
//
//  NOTE: UniFFI bindings in blackhawk.swift / DarkfiCore.xcframework are not
//  regenerated in this sprint. `nhidRootFromWalletMnemonic` and `deriveNhIdentity`
//  intentionally return `nil` until `./scripts/build-darkfi-mobile-ffi-ios.sh`
//  exposes the Rust NHID derivation functions. Signed `nighthawk://card?...` and
//  JSON cards still verify Ed25519 signatures directly via Bech32m + CryptoKit.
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
    public let timestampUnix: UInt64?
    public let signatureVerified: Bool
    public let sourceKind: String

    public init(
        nhid: String? = nil,
        dmPublicKeyB58: String,
        dmEpoch: UInt64? = nil,
        nickname: String? = nil,
        walletAddress: String? = nil,
        capabilities: [String] = [],
        ratchetCapable: Bool = false,
        timestampUnix: UInt64? = nil,
        signatureVerified: Bool = false,
        sourceKind: String = ""
    ) {
        self.nhid = nhid
        self.dmPublicKeyB58 = dmPublicKeyB58
        self.dmEpoch = dmEpoch
        self.nickname = nickname
        self.walletAddress = walletAddress
        self.capabilities = capabilities
        self.ratchetCapable = ratchetCapable
        self.timestampUnix = timestampUnix
        self.signatureVerified = signatureVerified
        self.sourceKind = sourceKind
    }
}

public enum NighthawkIdentityBridge {
    public static let defaultCapabilities: [String] = ["dm", "dr", "rtc-audio", "rtc-video"]

    private static let nhidHrp = "nhid"
    private static let nhidPayloadVersion: UInt8 = 0x01
    private static let bech32mConst: UInt32 = 0x2bc830a3
    private static let bech32Charset = Array("qpzry9x8gf2tvdw0s3jn54khce6mua7l")
    private static let domainCardSig = Data("nighthawk-card\0".utf8)

    /// Derives the root NH identity secret from a 22-word wallet mnemonic via Rust FFI.
    public static func nhidRootFromWalletMnemonic(_ words: [String]) -> Data? {
        let normalized = words
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
        guard !normalized.isEmpty else { return nil }
        guard let bytes = try? DarkfiCore.nhidRootFromWalletMnemonic(mnemonic: normalized),
              !bytes.isEmpty else {
            return nil
        }
        return Data(bytes)
    }

    /// Derives a persona NH identity and epoch-scoped DM keypair from `nhidRoot` via Rust FFI.
    public static func deriveNhIdentity(
        nhidRoot: Data,
        personaIndex: UInt32 = 0,
        dmEpoch: UInt64 = 0
    ) -> NhidIdentitySnapshot? {
        guard !nhidRoot.isEmpty else { return nil }
        guard let derived = try? DarkfiCore.deriveNhIdentity(
            nhidRoot: [UInt8](nhidRoot),
            personaIndex: personaIndex,
            dmEpoch: dmEpoch
        ) else {
            return nil
        }
        return NhidIdentitySnapshot(
            nhid: derived.nhid,
            personaIndex: derived.personaIndex,
            dmEpoch: derived.dmEpoch,
            dmPublicKeyB58: derived.dmPublicB58,
            dmSecretKeyB58: derived.dmSecretB58
        )
    }

    /// Formats a canonical `nighthawk://card?...` contact card URI (`id`, `k`, `e`, `cap`, `ts`, `n`).
    /// Signs with `nhidRoot` when present and matching the advertised DM public key; never embeds a `drk:` address.
    public static func formatContactCard(
        nhidRoot: Data? = nil,
        nhid: String? = nil,
        dmPublicKeyB58: String,
        dmEpoch: UInt64 = 0,
        nickname: String? = nil,
        capabilities: [String] = defaultCapabilities,
        timestampUnix: UInt64 = UInt64(Date().timeIntervalSince1970)
    ) -> String {
        let derived = nhidRoot.flatMap { deriveNhIdentity(nhidRoot: $0, personaIndex: 0, dmEpoch: dmEpoch) }
        let trimmedDm = dmPublicKeyB58.trimmingCharacters(in: .whitespacesAndNewlines)
        if let root = nhidRoot,
           !root.isEmpty,
           let derived,
           (trimmedDm.isEmpty || trimmedDm == derived.dmPublicKeyB58),
           let signed = try? DarkfiCore.formatContactCard(
               nhidRoot: [UInt8](root),
               personaIndex: 0,
               dmEpoch: dmEpoch,
               nick: nickname?.trimmingCharacters(in: .whitespacesAndNewlines),
               capabilities: capabilities,
               timestampUnix: timestampUnix
           ),
           !signed.uri.isEmpty {
            return signed.uri
        }
        let trimmedNhid = nhid?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveNhid = (trimmedNhid?.isEmpty == false ? trimmedNhid : nil) ?? derived?.nhid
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
            items.append(URLQueryItem(name: "k", value: effectiveDm))
        }
        items.append(URLQueryItem(name: "e", value: String(dmEpoch)))

        var seenCaps = Set<String>()
        let cleanCaps = capabilities
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty && seenCaps.insert($0).inserted }
        if !cleanCaps.isEmpty {
            items.append(URLQueryItem(name: "cap", value: cleanCaps.joined(separator: ",")))
        }
        items.append(URLQueryItem(name: "ts", value: String(timestampUnix)))
        if let nick = nickname?.trimmingCharacters(in: .whitespacesAndNewlines), !nick.isEmpty {
            items.append(URLQueryItem(name: "n", value: nick))
        }

        components.queryItems = items
        return components.string ?? ""
    }

    /// Explains why a pasted contact card was rejected, or returns `nil` if valid for DM setup.
    public static func diagnoseCardError(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let parsed = parseContactCard(trimmed) {
            return parsed.dmPublicKeyB58.isEmpty ? "Contact card is missing a DM public key." : nil
        }
        let lower = trimmed.lowercased()
        if let uri = extractUri(in: trimmed, prefixLower: "nighthawk://card?") {
            if URLComponents(string: uri)?.queryItems?.contains(where: { $0.name.caseInsensitiveCompare("sig") == .orderedSame }) == true {
                return "Contact card signature verification failed. Ask your contact for a fresh card."
            }
            return "Invalid Nighthawk contact card URI."
        }
        if lower.hasPrefix("nighthawk://card") {
            return "Incomplete Nighthawk contact card URI."
        }
        if trimmed.hasPrefix("{") && trimmed.hasSuffix("}") {
            if trimmed.contains("\"sig\"") {
                return "Contact card JSON signature verification failed."
            }
            return "Invalid Nighthawk contact card JSON."
        }
        return "Paste a valid Nighthawk contact card (nighthawk://card?...) or 32-byte base58 DM public key."
    }

    /// Parses `nighthawk://card?...` (including embedded in text), JSON contact cards (`{"id":...}`),
    /// legacy `nighthawk://contact?...`, `!darkfi-dm-pubkey:<bs58>`, `drk:`/`darkfi:` URIs, and raw 32-byte Base58 DM keys.
    ///
    /// Signed `nighthawk://card?...` and JSON cards fail closed (`nil`) if Ed25519 signature verification fails.
    public static func parseContactCard(_ raw: String) -> NhidParsedCard? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let lower = trimmed.lowercased()
        if let uri = extractUri(in: trimmed, prefixLower: "nighthawk://card?") {
            guard let components = URLComponents(string: uri) else { return nil }
            return parseCardComponents(components)
        }
        if lower.hasPrefix("nighthawk://card") {
            return nil
        }

        if trimmed.hasPrefix("{") && trimmed.hasSuffix("}") {
            return parseJsonCard(trimmed)
        }

        if let uri = extractUri(in: trimmed, prefixLower: "nighthawk://contact?"),
           let components = URLComponents(string: uri) {
            return parseLegacyContactComponents(components)
        }

        if let markerRange = trimmed.range(of: "!darkfi-dm-pubkey:") {
            let afterPrefix = trimmed[markerRange.upperBound...]
            let key = String(afterPrefix.prefix(while: { $0.isLetter || $0.isNumber }))
            if let decoded = decodeBase58(key), decoded.count == 32 {
                return NhidParsedCard(
                    dmPublicKeyB58: key,
                    capabilities: ["dm"],
                    sourceKind: "share_line"
                )
            }
        }

        if lower.hasPrefix("drk:") || lower.hasPrefix("darkfi:") {
            return parseDrkAddressUri(trimmed)
        }

        if !trimmed.contains(where: \.isWhitespace),
           let decoded = decodeBase58(trimmed),
           decoded.count == 32 {
            return NhidParsedCard(
                dmPublicKeyB58: trimmed,
                capabilities: ["dm"],
                sourceKind: "raw_dm_key"
            )
        }

        return nil
    }

    /// Symmetric 10x5-digit safety number derived over sorted NH IDs via SHA-256.
    /// Material format matches Android `NhidBridge.safetyNumberForNhids`.
    public static func safetyNumberForNhids(localNhid: String, peerNhid: String) -> String {
        let a = localNhid.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = peerNhid.trimmingCharacters(in: .whitespacesAndNewlines)
        let ordered = [a, b].sorted()
        let material = "nighthawk-nhid-safety-v1|\(ordered[0])|\(ordered[1])"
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

    /// Strictly decode a Bech32m `nhid1…` string into its 32-byte Ed25519 public key.
    public static func decodeNhidEd25519PublicKey(_ nhid: String) -> Data? {
        let trimmed = nhid.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let hasLower = trimmed.contains { $0 >= "a" && $0 <= "z" }
        let hasUpper = trimmed.contains { $0 >= "A" && $0 <= "Z" }
        if hasLower && hasUpper { return nil }
        let lower = trimmed.lowercased()
        guard let sepIdx = lower.lastIndex(of: "1") else { return nil }
        let hrp = String(lower[..<sepIdx])
        guard hrp == nhidHrp else { return nil }
        let dataPart = lower[lower.index(after: sepIdx)...]
        guard dataPart.count >= 6 else { return nil }

        var values: [UInt8] = []
        values.reserveCapacity(dataPart.count)
        for ch in dataPart {
            guard let idx = bech32Charset.firstIndex(of: ch) else { return nil }
            values.append(UInt8(idx))
        }
        guard bech32Polymod(hrpExpand(hrp), values) == bech32mConst else { return nil }
        let payload5 = Array(values.dropLast(6))
        guard let bytes = convertBits5To8(payload5),
              bytes.count == 33,
              bytes[0] == nhidPayloadVersion else {
            return nil
        }
        return Data(bytes[1...])
    }
}

// MARK: - Parsing, Signature Verification & Base58 Helpers
private extension NighthawkIdentityBridge {
    static func extractUri(in text: String, prefixLower: String) -> String? {
        let lower = text.lowercased()
        guard let startRange = lower.range(of: prefixLower) else { return nil }
        let startIdx = text.index(text.startIndex, offsetBy: lower.distance(from: lower.startIndex, to: startRange.lowerBound))
        let rest = text[startIdx...]
        let endIdx = rest.firstIndex(where: \.isWhitespace) ?? rest.endIndex
        let rawToken = String(rest[..<endIdx])
        let trailingPunct = CharacterSet(charactersIn: ".,;)>]\"'")
        return rawToken.trimmingCharacters(in: trailingPunct)
    }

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
        var seen = Set<String>()
        return raw
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    static func verifyCardSignature(
        nhid: String,
        dmPublicKeyB58: String,
        dmEpoch: UInt64,
        capabilities: [String],
        timestampUnix: UInt64,
        nickname: String?,
        sigB64Url: String
    ) -> Bool {
        guard let pkData = decodeNhidEd25519PublicKey(nhid),
              let dmBytes = decodeBase58(dmPublicKeyB58), dmBytes.count == 32,
              let sigData = decodeBase64UrlNoPad(sigB64Url), sigData.count == 64,
              let verifyingKey = try? Curve25519.Signing.PublicKey(rawRepresentation: pkData) else {
            return false
        }
        let canonical = canonicalCardBytes(
            nhid: nhid.trimmingCharacters(in: .whitespacesAndNewlines),
            dmPublicB58: dmPublicKeyB58.trimmingCharacters(in: .whitespacesAndNewlines),
            dmEpoch: dmEpoch,
            capCsv: capabilities.joined(separator: ","),
            timestampUnix: timestampUnix,
            cleanNick: nickname?.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        return verifyingKey.isValidSignature(sigData, for: canonical)
    }

    static func canonicalCardBytes(
        nhid: String,
        dmPublicB58: String,
        dmEpoch: UInt64,
        capCsv: String,
        timestampUnix: UInt64,
        cleanNick: String?
    ) -> Data {
        var out = Data()
        out.append(domainCardSig)
        out.append(Data(nhid.utf8))
        out.append(0)
        out.append(Data(dmPublicB58.utf8))
        out.append(0)
        out.append(Data(String(dmEpoch).utf8))
        out.append(0)
        out.append(Data(capCsv.utf8))
        out.append(0)
        out.append(Data(String(timestampUnix).utf8))
        out.append(0)
        out.append(Data((cleanNick ?? "").utf8))
        out.append(0)
        return out
    }

    static func decodeBase64UrlNoPad(_ raw: String) -> Data? {
        var s = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let rem = s.count % 4
        if rem == 2 {
            s.append("==")
        } else if rem == 3 {
            s.append("=")
        } else if rem == 1 {
            return nil
        }
        return Data(base64Encoded: s)
    }

    static func parseCardComponents(_ components: URLComponents) -> NhidParsedCard? {
        let items = components.queryItems ?? []
        let nhid = queryValue(items, names: "id", "nhid", "nh_id")
        let rawDm = queryValue(items, names: "k", "dm", "pubkey", "key", "dm_pubkey", "dmPublicKey") ?? ""
        let dm = (decodeBase58(rawDm)?.count == 32) ? rawDm : ""
        let ep = queryValue(items, names: "e", "ep", "epoch", "dm_epoch", "dmEpoch").flatMap { UInt64($0) }
        let nick = queryValue(items, names: "n", "nick", "nickname", "name", "label")
        let caps = parseCapabilities(queryValue(items, names: "cap", "caps", "capabilities"))
        let ts = queryValue(items, names: "ts", "timestamp").flatMap { UInt64($0) }
        let sig = queryValue(items, names: "sig")
        let drRaw = queryValue(items, names: "dr")
        let drFlag = drRaw == "1" || drRaw?.caseInsensitiveCompare("true") == .orderedSame
        guard nhid != nil || !dm.isEmpty else { return nil }

        let verified: Bool
        if let sig {
            guard let reqNhid = nhid,
                  !dm.isEmpty,
                  let reqEpoch = ep,
                  let reqTs = ts,
                  verifyCardSignature(
                      nhid: reqNhid,
                      dmPublicKeyB58: dm,
                      dmEpoch: reqEpoch,
                      capabilities: caps,
                      timestampUnix: reqTs,
                      nickname: nick,
                      sigB64Url: sig
                  ) else {
                return nil
            }
            verified = true
        } else {
            verified = false
        }

        return NhidParsedCard(
            nhid: nhid,
            dmPublicKeyB58: dm,
            dmEpoch: ep,
            nickname: nick,
            walletAddress: nil,
            capabilities: caps,
            ratchetCapable: caps.contains("dr") || drFlag,
            timestampUnix: ts,
            signatureVerified: verified,
            sourceKind: "card_uri"
        )
    }

    static func parseLegacyContactComponents(_ components: URLComponents) -> NhidParsedCard? {
        let items = components.queryItems ?? []
        let nhid = queryValue(items, names: "id", "nhid", "nh_id")
        let nick = queryValue(items, names: "n", "nick", "nickname", "name", "label")
        let dm = queryValue(items, names: "k", "dm", "pubkey", "key", "dm_pubkey", "dmPublicKey") ?? ""
        let addr = queryValue(items, names: "addr", "address", "wallet", "walletAddress")
        let ep = queryValue(items, names: "e", "ep", "epoch", "dm_epoch", "dmEpoch").flatMap { UInt64($0) }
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
            ratchetCapable: drFlag || caps.contains("dr"),
            sourceKind: "legacy_contact_uri"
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

        func uint64Field(_ keys: [String]) -> UInt64? {
            for key in keys {
                if let num = dict[key] as? NSNumber {
                    if num.int64Value >= 0 {
                        return num.uint64Value
                    }
                } else if let str = dict[key] as? String, let parsed = UInt64(str) {
                    return parsed
                }
            }
            return nil
        }

        let nhid = stringField("id", "nhid", "nh_id")
        let rawDm = stringField("k", "dm", "dmPublicKey", "dm_pubkey", "pubkey") ?? ""
        let dm = (decodeBase58(rawDm)?.count == 32) ? rawDm : ""
        guard nhid != nil || !dm.isEmpty else { return nil }

        let nick = stringField("n", "nick", "nickname", "name", "label")
        let addr = stringField("addr", "address", "walletAddress")
        let epoch = uint64Field(["e", "ep", "epoch", "dmEpoch", "dm_epoch"])
        let ts = uint64Field(["ts", "timestampUnix", "timestamp"])
        let sig = stringField("sig")

        var caps: [String] = []
        for key in ["cap", "caps", "capabilities"] {
            if let arr = dict[key] as? [String] {
                var seen = Set<String>()
                caps = arr
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                    .filter { !$0.isEmpty && seen.insert($0).inserted }
                break
            } else if let str = dict[key] as? String {
                caps = parseCapabilities(str)
                break
            }
        }
        let drFlag = (dict["dr"] as? Bool == true)
            || ((dict["dr"] as? String) == "1")
            || ((dict["dr"] as? String)?.caseInsensitiveCompare("true") == .orderedSame)

        let verified: Bool
        if let sig {
            guard let reqNhid = nhid,
                  !dm.isEmpty,
                  let reqEpoch = epoch,
                  let reqTs = ts,
                  verifyCardSignature(
                      nhid: reqNhid,
                      dmPublicKeyB58: dm,
                      dmEpoch: reqEpoch,
                      capabilities: caps,
                      timestampUnix: reqTs,
                      nickname: nick,
                      sigB64Url: sig
                  ) else {
                return nil
            }
            verified = true
        } else {
            verified = false
        }

        return NhidParsedCard(
            nhid: nhid,
            dmPublicKeyB58: dm,
            dmEpoch: epoch,
            nickname: nick,
            walletAddress: addr,
            capabilities: caps,
            ratchetCapable: caps.contains("dr") || drFlag,
            timestampUnix: ts,
            signatureVerified: verified,
            sourceKind: "json_card"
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
        return NhidParsedCard(dmPublicKeyB58: "", walletAddress: address, sourceKind: "wallet_invoice")
    }

    static func hrpExpand(_ hrp: String) -> [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(hrp.count * 2 + 1)
        for byte in hrp.utf8 {
            out.append(byte >> 5)
        }
        out.append(0)
        for byte in hrp.utf8 {
            out.append(byte & 31)
        }
        return out
    }

    static func bech32Polymod(_ hrpExp: [UInt8], _ values: [UInt8]) -> UInt32 {
        let gen: [UInt32] = [0x3b6a57b2, 0x26508e6d, 0x1ea119fa, 0x3d4233dd, 0x2a1462b3]
        var chk: UInt32 = 1
        func step(_ v: UInt8) {
            let top = chk >> 25
            chk = ((chk & 0x1ffffff) << 5) ^ UInt32(v)
            for i in 0..<5 where ((top >> i) & 1) != 0 {
                chk ^= gen[i]
            }
        }
        for v in hrpExp { step(v) }
        for v in values { step(v) }
        return chk
    }

    static func convertBits5To8(_ data: [UInt8]) -> [UInt8]? {
        var acc: UInt32 = 0
        var bits = 0
        var out: [UInt8] = []
        for value in data {
            if (value >> 5) != 0 { return nil }
            acc = (acc << 5) | UInt32(value)
            bits += 5
            while bits >= 8 {
                bits -= 8
                out.append(UInt8((acc >> bits) & 0xff))
            }
        }
        if bits >= 5 || ((acc << (8 - bits)) & 0xff) != 0 {
            return nil
        }
        return out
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
