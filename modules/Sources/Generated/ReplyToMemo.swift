import Foundation

/// Reply-to line appended to a payment memo.
///
/// The sender always writes the English wire form `Reply to:` so v3.5.01
/// clients and other locales can parse it. Copy and restore still match
/// every shipped translation, plus the current locale, so a memo written
/// by a localized build still yields the reply address.
public enum ReplyToMemo {
    public static let localizationKey = "nighthawk.transferTab.addMemo.replyTo"
    public static let englishFormat = "Reply to: %@"

    /// Line written into the memo for `address`. Always the English wire form.
    public static func line(for address: String) -> String {
        fill(englishFormat, address: address)
    }

    /// Suffix written into the memo for `address`. Always the English wire form.
    public static func suffix(for address: String) -> String {
        "\n\(line(for: address))"
    }

    /// Every shipped reply-to suffix for `address`, longest first.
    public static func suffixes(for address: String) -> [String] {
        unique(([suffix(for: address)] + allFormats().map { "\n\(fill($0, address: address))" })
            .sorted { $0.count > $1.count })
    }

    /// Prefixes that can precede the address, longest first.
    public static func prefixes() -> [String] {
        unique(allFormats().map(prefix(from:)).sorted { $0.count > $1.count })
    }

    /// Address after any known reply-to prefix in `memo`.
    public static func address(in memo: String) -> String? {
        for prefix in prefixes() {
            let components = memo.components(separatedBy: prefix)
            if components.count == 2 {
                let address = components[1].trimmingCharacters(in: .whitespacesAndNewlines)
                if !address.isEmpty {
                    return address
                }
            }
        }
        return nil
    }

    static func fill(_ format: String, address: String) -> String {
        format.replacingOccurrences(of: "%@", with: address)
    }

    static func prefix(from format: String) -> String {
        fill(format, address: "")
            .trimmingCharacters(in: .whitespaces)
    }

    static func allFormats() -> [String] {
        var formats: [String] = []
        var seen = Set<String>()
        func append(_ format: String) {
            guard format.contains("%@"), seen.insert(format).inserted else { return }
            formats.append(format)
        }
        append(englishFormat)
        append(L10n.Nighthawk.TransferTab.AddMemo.replyTo("%@"))
        for bundle in localeBundles() {
            append(
                bundle.localizedString(
                    forKey: localizationKey,
                    value: englishFormat,
                    table: "Localizable"
                )
            )
        }
        return formats
    }

    private static func localeBundles() -> [Bundle] {
        let root = stringsBundle()
        var names = Set(root.localizations)
        if let resourcePath = root.resourcePath,
           let contents = try? FileManager.default.contentsOfDirectory(atPath: resourcePath) {
            for name in contents where name.hasSuffix(".lproj") {
                names.insert(String(name.dropLast(".lproj".count)))
            }
        }
        if let urls = root.urls(forResourcesWithExtension: "lproj", subdirectory: nil) {
            for url in urls {
                names.insert(url.deletingPathExtension().lastPathComponent)
            }
        }
        var bundles: [Bundle] = []
        for name in names where name != "Base" {
            if let path = root.path(forResource: name, ofType: "lproj"),
               let bundle = Bundle(path: path) {
                bundles.append(bundle)
            }
        }
        return bundles
    }

    private static func stringsBundle() -> Bundle {
        #if SWIFT_PACKAGE
        return Bundle.module
        #else
        return Bundle(for: ReplyToMemoBundleToken.self)
        #endif
    }

    private static func unique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { seen.insert($0).inserted }
    }
}

private final class ReplyToMemoBundleToken {}
