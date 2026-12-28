import Foundation
import Utils

/// `drk:` payment invoice URI. Amount and memo are optional query items.
/// Memo is UTF-8 then standard base64 in the query item.
public enum PaymentRequestUri {
    public struct Parsed: Equatable {
        public let address: String
        public let amount: String?
        public let memo: String?

        public init(address: String, amount: String? = nil, memo: String? = nil) {
            self.address = address
            self.amount = amount
            self.memo = memo
        }
    }

    /// `amount` is what the user typed, with the decimal `separator` of the phone's
    /// region. One that is not a positive number is left out. The link always has a
    /// dot as decimal separator.
    public static func build(
        address: String,
        amount: String?,
        memo: String?,
        separator: String = Locale.current.decimalSeparator ?? "."
    ) -> String {
        let cleanAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)
        var parts = ["drk:\(cleanAddress)"]
        var query: [String] = []
        if let amount = amount?.trimmingCharacters(in: .whitespacesAndNewlines),
           let value = DrkAmount.fromDecimalString(amount, separator: separator), (1...maxAmount).contains(value) {
            query.append("amount=\(value.inputDecimalString())")
        }
        if let memo = memo?.trimmingCharacters(in: .whitespacesAndNewlines), !memo.isEmpty {
            let data = Data(memo.utf8)
            let b64 = data.base64EncodedString()
            query.append("memo=\(percentEncode(b64))")
        }
        if !query.isEmpty {
            parts.append("?")
            parts.append(query.joined(separator: "&"))
        }
        return parts.joined()
    }

    /// First `drk:` / `darkfi:` token in a chat line.
    public static func find(in text: String) -> Parsed? {
        for token in text.split(whereSeparator: { $0.isWhitespace || $0 == "\n" }) {
            let raw = String(token).trimmingCharacters(in: CharacterSet(charactersIn: ".,;)]}"))
            let lower = raw.lowercased()
            guard lower.hasPrefix("drk:") || lower.hasPrefix("darkfi:") else { continue }
            if let parsed = parse(raw), !parsed.address.isEmpty {
                return parsed
            }
        }
        return nil
    }

    /// Nil for a link that a wallet could read in two ways or that asks for an impossible amount.
    /// A memo that cannot be read is left out. Text without the scheme is taken as a bare address,
    /// which the caller checks.
    public static func parse(_ raw: String) -> Parsed? {
        let input = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { return nil }
        guard let scheme = ["drk:", "darkfi:"].first(where: { input.lowercased().hasPrefix($0) }) else {
            return Parsed(address: input)
        }

        let rest = input.dropFirst(scheme.count)
        let parts = (rest.hasPrefix("//") ? rest.dropFirst(2) : rest)
            .split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let address = String(parts[0]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard isAddressShaped(address),
              let query = queryItems(parts.count > 1 ? parts[1] : "") else { return nil }
        // This wallet would pay the request in DRK.
        if let token = query["token"], !token.isEmpty, token.uppercased() != "DRK" { return nil }

        var amount: String?
        if let text = query["amount"], !text.isEmpty {
            guard let value = atomicAmount(text) else { return nil }
            amount = value.inputDecimalString()
        }
        return Parsed(address: address, amount: amount, memo: query["memo"].flatMap(memoText))
    }

    private static let maxAddressLength = 256
    private static let maxAmountLength = 64
    /// 21 million DRK.
    private static let maxAmount: DrkAmount = 21_000_000 * 100_000_000

    private static func isAddressShaped(_ address: String) -> Bool {
        !address.isEmpty && address.count <= maxAddressLength
            && !address.contains(where: \.isWhitespace) && !hasControlCharacter(address)
    }

    private static func hasControlCharacter(_ text: String) -> Bool {
        text.unicodeScalars.contains { $0.properties.generalCategory == .control }
    }

    private static func atomicAmount(_ text: String) -> DrkAmount? {
        guard text.count <= maxAmountLength,
              let value = DrkAmount.from(decimalString: text), (1...maxAmount).contains(value) else { return nil }
        return value
    }

    /// The query by lowercase name. Nil when a name comes twice, because then two wallets could read
    /// two different amounts.
    private static func queryItems(_ query: Substring) -> [String: String]? {
        var items: [String: String] = [:]
        for pair in query.split(separator: "&") {
            let keyValue = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            let value = keyValue.count > 1 ? keyValue[1] : ""
            let name = (keyValue[0].removingPercentEncoding ?? keyValue[0]).lowercased()
            guard items.updateValue(value.removingPercentEncoding ?? value, forKey: name) == nil else { return nil }
        }
        return items
    }

    private static func memoText(_ encoded: String) -> String? {
        guard let data = decodeBase64OrBase64Url(encoded), !data.isEmpty, data.count <= Memo.maxBytes,
              let text = String(data: data, encoding: .utf8), !hasControlCharacter(text) else { return nil }
        return text
    }

    private static func decodeBase64OrBase64Url(_ raw: String) -> Data? {
        let plain = raw
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
            .trimmingCharacters(in: CharacterSet(charactersIn: "="))
        return Data(base64Encoded: plain.padding(toLength: (plain.count + 3) / 4 * 4, withPad: "=", startingAt: 0))
    }

    private static func percentEncode(_ value: String) -> String {
        // RFC 3986 unreserved only. Base64 uses '+', '/', and '=', which query
        // parsers treat as spaces or separators when they are left raw.
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}
