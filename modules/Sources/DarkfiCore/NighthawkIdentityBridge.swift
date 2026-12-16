//
//  NighthawkIdentityBridge.swift
//  DarkfiCore
//
//  FFI-ready bridge for Nighthawk Identity (nhid1...), contact cards (nighthawk://card),
//  Ed25519 signature verification over canonical Rust card bytes, and symmetric NHID safety numbers.
//
//  NHID derivation, card signing, card verification, and safety numbers all run in
//  blackhawk (`DarkfiCore.xcframework`). Only a card blackhawk verified carries an
//  NHID, DM epoch, capabilities, or ML-KEM-768 key; unsigned inputs import a bare
//  32-byte DarkFi/DarkIRC DM key and nothing else.
//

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
    /// ML-KEM-768 key (base64url) from a signed card: post-quantum DMs. Nil for unsigned imports.
    public let pqPublicB64: String?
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
        pqPublicB64: String? = nil,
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
        self.pqPublicB64 = pqPublicB64
        self.timestampUnix = timestampUnix
        self.signatureVerified = signatureVerified
        self.sourceKind = sourceKind
    }

    /// Only a signed card's ML-KEM key puts a contact on the post-quantum Double Ratchet.
    public var ratchetCapable: Bool { pqPublicB64 != nil }
}

public enum NighthawkIdentityBridge {
    public static let defaultCapabilities: [String] = ["dm", "dr", "pq", "rtc-audio", "rtc-video"]

    private static let nhidHrp = "nhid"
    private static let nhidPayloadVersion: UInt8 = 0x01
    private static let bech32mConst: UInt32 = 0x2bc830a3
    private static let bech32Charset = Array("qpzry9x8gf2tvdw0s3jn54khce6mua7l")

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

    /// Formats the signed `nighthawk://card?...` contact card (blackhawk signs it, including the
    /// ML-KEM key) when `nhidRoot` is present and derives the DM key. Without a root there is nothing
    /// to sign, so this returns the bare 32-byte Base58 DM key that stock DarkFi/DarkIRC clients
    /// import. Never emits an unsigned `nighthawk://contact?` URI and never embeds a `drk:` address.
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
           trimmedDm.isEmpty || trimmedDm == derived.dmPublicKeyB58,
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
        let effectiveDm = !trimmedDm.isEmpty ? trimmedDm : (derived?.dmPublicKeyB58 ?? "")
        return isDmPublicKey(effectiveDm) ? effectiveDm : ""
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
        if lower.contains("nighthawk://contact") {
            return "Unsigned contact links carry no verified identity. Ask your contact for a signed card or their DM key."
        }
        if trimmed.hasPrefix("{") && trimmed.hasSuffix("}") {
            if trimmed.contains("\"sig\"") {
                return "Contact card JSON signature verification failed."
            }
            return "Invalid Nighthawk contact card JSON."
        }
        return "Paste a valid Nighthawk contact card (nighthawk://card?...) or 32-byte base58 DM public key."
    }

    /// Parses a contact. Every input goes through blackhawk's `parseContactCard`:
    ///
    /// - Signed `nighthawk://card?...` URIs (also embedded in text) and JSON cards are verified by
    ///   blackhawk and fail closed (`nil`). Only these carry an NHID, DM epoch, capabilities, and
    ///   the ML-KEM-768 key, so only these can show a safety number or use the post-quantum ratchet.
    /// - Unsigned inputs (`nighthawk://contact?k=...`, `!darkfi-dm-pubkey:<bs58>`, a raw Base58 key)
    ///   import nothing but a validated 32-byte DarkFi/DarkIRC DM public key: no NHID, epoch, PQ key,
    ///   nickname, or capabilities beyond `dm`, whatever the link claims.
    /// - `drk:` / `darkfi:` invoices give a wallet address only, never a DM identity.
    public static func parseContactCard(_ raw: String) -> NhidParsedCard? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lower = trimmed.lowercased()
        let looksSigned = lower.contains("nighthawk://card") || (trimmed.hasPrefix("{") && trimmed.hasSuffix("}"))
        guard let card = try? DarkfiCore.parseContactCard(raw: trimmed) else { return nil }
        if card.signatureVerified {
            return verifiedCard(card)
        }
        // A card blackhawk could not verify is rejected, never downgraded to an unsigned import.
        guard !looksSigned, card.sourceKind != "card_uri", card.sourceKind != "card_json" else { return nil }
        return unsignedImport(card, trimmedInput: trimmed)
    }

    /// Symmetric 10x5-digit safety number, computed by blackhawk so every platform shows the
    /// same number for the same pair. Empty when either ID is malformed.
    public static func safetyNumberForNhids(localNhid: String, peerNhid: String) -> String {
        let local = localNhid.trimmingCharacters(in: .whitespacesAndNewlines)
        let peer = peerNhid.trimmingCharacters(in: .whitespacesAndNewlines)
        guard decodeNhidEd25519PublicKey(local) != nil, decodeNhidEd25519PublicKey(peer) != nil else { return "" }
        return (try? DarkfiCore.safetyNumberForNhids(localNhid: local, peerNhid: peer)) ?? ""
    }

    /// Length of an ML-KEM-768 public key.
    public static let mlKem768PublicKeyLength = 1184

    /// A stored post-quantum key that is not a 1184-byte base64url ML-KEM-768 key.
    public struct InvalidPqKey: Error {}

    /// The ML-KEM-768 card key as the bytes `registerDmContact` expects; nil for stock contacts
    /// that never had one. A key that is present but damaged throws: registering it as nil
    /// would make the contact a stock saltbox contact with no post-quantum protection.
    public static func pqKeyBytes(_ pqPublicB64: String?) throws -> [UInt8]? {
        guard let pqPublicB64 else { return nil }
        guard let data = decodeBase64UrlNoPad(pqPublicB64), data.count == mlKem768PublicKeyLength else {
            throw InvalidPqKey()
        }
        return [UInt8](data)
    }

    /// True for a 32-byte Base58 DarkFi/DarkIRC DM public key.
    public static func isDmPublicKey(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, (32...44).contains(trimmed.count) else { return false }
        return decodeBase58(trimmed)?.count == 32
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
        for char in dataPart {
            guard let idx = bech32Charset.firstIndex(of: char) else { return nil }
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

    static func decodeBase64UrlNoPad(_ raw: String) -> Data? {
        var padded = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let rem = padded.count % 4
        if rem == 2 {
            padded.append("==")
        } else if rem == 3 {
            padded.append("=")
        } else if rem == 1 {
            return nil
        }
        return Data(base64Encoded: padded)
    }

    /// A signed card blackhawk verified: it must name a well-formed NHID and a 32-byte DM key.
    static func verifiedCard(_ card: ParsedContactCard) -> NhidParsedCard? {
        let nhid = card.nhid?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let dmKey = card.dmPublicB58?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard decodeNhidEd25519PublicKey(nhid) != nil, isDmPublicKey(dmKey) else { return nil }
        // Blackhawk already refuses a signed card with a bad ML-KEM key. Refuse here too rather
        // than keep the card and drop its key.
        let pqKey = card.pqPublicB64
        do { _ = try pqKeyBytes(pqKey) } catch { return nil }
        return NhidParsedCard(
            nhid: nhid,
            dmPublicKeyB58: dmKey,
            dmEpoch: card.dmEpoch,
            nickname: card.nick,
            walletAddress: card.walletAddress,
            capabilities: card.capabilities,
            pqPublicB64: pqKey,
            timestampUnix: card.timestampUnix,
            signatureVerified: true,
            sourceKind: card.sourceKind
        )
    }

    /// Anything unsigned yields a bare DM key (or a `drk:` wallet address), stripped of every
    /// identity claim the input made.
    static func unsignedImport(_ card: ParsedContactCard, trimmedInput: String) -> NhidParsedCard? {
        let dmKey = card.dmPublicB58?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !dmKey.isEmpty {
            guard isDmPublicKey(dmKey) else { return nil }
            // blackhawk finds a key anywhere in free text; only a whole-input key counts here.
            if card.sourceKind == "raw_dm_key" && trimmedInput != dmKey { return nil }
            return NhidParsedCard(
                dmPublicKeyB58: dmKey,
                capabilities: ["dm"],
                signatureVerified: false,
                sourceKind: card.sourceKind
            )
        }
        let lower = trimmedInput.lowercased()
        guard lower.hasPrefix("drk:") || lower.hasPrefix("darkfi:"),
              let address = card.walletAddress?.trimmingCharacters(in: .whitespacesAndNewlines),
              !address.isEmpty else {
            return nil
        }
        return NhidParsedCard(dmPublicKeyB58: "", walletAddress: address, signatureVerified: false, sourceKind: card.sourceKind)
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
