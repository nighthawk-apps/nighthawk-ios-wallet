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
           let value = DrkAmount.fromDecimalString(amount, separator: separator), value > 0 {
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

    public static func parse(_ raw: String) -> Parsed? {
        let input = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { return nil }

        let withoutScheme: String
        if input.lowercased().hasPrefix("drk:") {
            withoutScheme = String(input.dropFirst(4))
        } else if input.lowercased().hasPrefix("darkfi:") {
            withoutScheme = String(input.dropFirst(7))
        } else {
            // Bare address candidate
            return Parsed(address: input)
        }

        let clean = withoutScheme.hasPrefix("//") ? String(withoutScheme.dropFirst(2)) : withoutScheme
        let parts = clean.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let address = String(parts[0]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else { return nil }

        var amount: String?
        var memo: String?

        if parts.count > 1 {
            let queryString = String(parts[1])
            let pairs = queryString.split(separator: "&")
            for pair in pairs {
                let keyValue = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                let key = String(keyValue[0]).lowercased()
                let val = keyValue.count > 1 ? String(keyValue[1]) : ""
                let decodedVal = val.removingPercentEncoding ?? val

                if key == "amount" && !decodedVal.isEmpty {
                    amount = decodedVal
                } else if key == "memo" && !decodedVal.isEmpty {
                    // Try base64 / unpadded base64url decoding first
                    if let data = decodeBase64OrBase64Url(decodedVal),
                       let text = String(data: data, encoding: .utf8),
                       !text.isEmpty {
                        memo = text
                    } else {
                        // Fallback to plain percent-decoded text
                        memo = decodedVal
                    }
                }
            }
        }

        return Parsed(address: address, amount: amount, memo: memo)
    }

    private static func decodeBase64OrBase64Url(_ raw: String) -> Data? {
        var normalized = raw
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = normalized.count % 4
        if remainder == 2 {
            normalized.append("==")
        } else if remainder == 3 {
            normalized.append("=")
        } else if remainder == 1 {
            return nil
        }
        return Data(base64Encoded: normalized)
    }

    private static func percentEncode(_ value: String) -> String {
        // RFC 3986 unreserved only. Base64 uses '+', '/', and '=', which query
        // parsers treat as spaces or separators when they are left raw.
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}
