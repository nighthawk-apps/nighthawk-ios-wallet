//
//  ReplyToMemoTests.swift
//  stealthTests
//
//  Reply-to memos stay on the English wire prefix so older clients can
//  copy the address, while parse still accepts every localized prefix
//  written by earlier builds.
//

import Generated
import Utils
import XCTest
@testable import SendFlow
@testable import TransactionDetail

final class ReplyToMemoTests: XCTestCase {
    private let address = "drk1self"

    func testWritingAReplyToMemoAlwaysEmitsEnglishPrefix() throws {
        var state = AddMemo.State(receiveAddress: DarkfiAddress(stringEncoded: address))
        state.memo = "Kaffee & Kuchen"
        state.isIncludeReplyToChecked = true

        XCTAssertEqual(ReplyToMemo.line(for: address), "Reply to: \(address)")
        XCTAssertEqual(ReplyToMemo.suffix(for: address), "\nReply to: \(address)")
        XCTAssertEqual(state.fullMemo, "Kaffee & Kuchen\nReply to: \(address)")
        XCTAssertTrue(state.fullMemo.contains("Reply to:"), state.fullMemo)

        let currentLocalized = L10n.Nighthawk.TransferTab.AddMemo.replyTo(address)
        if currentLocalized != "Reply to: \(address)" {
            XCTAssertFalse(
                state.fullMemo.contains(currentLocalized),
                "wrote the current locale prefix instead of English: \(state.fullMemo)"
            )
        }

        for locale in try localeCodes() {
            let format = try stringsValue(locale: locale, key: ReplyToMemo.localizationKey)
            let localizedLine = format.replacingOccurrences(of: "%@", with: address)
            guard localizedLine != "Reply to: \(address)" else { continue }
            XCTAssertFalse(
                state.fullMemo.contains(localizedLine),
                "\(locale) prefix leaked into the written memo: \(state.fullMemo)"
            )
        }
    }

    func testParsingExtractsAddressFromEnglishAndGermanPrefixes() {
        XCTAssertEqual(
            ReplyToMemo.address(in: "hello\nReply to: \(address)"),
            address
        )
        XCTAssertEqual(
            TransactionDetail.replyToAddress(in: "hello\nReply to: \(address)"),
            address
        )
        XCTAssertEqual(
            ReplyToMemo.address(in: "hello\nAntwort an: \(address)"),
            address
        )
        XCTAssertEqual(
            TransactionDetail.replyToAddress(in: "Kaffee\nAntwort an: \(address)"),
            address
        )
    }

    func testParsingExtractsAddressFromEveryLocalizedPrefix() throws {
        XCTAssertTrue(
            ReplyToMemo.prefixes().contains("Reply to:"),
            "parser dropped the English wire prefix: \(ReplyToMemo.prefixes())"
        )
        XCTAssertTrue(
            ReplyToMemo.prefixes().contains("Antwort an:"),
            "parser dropped the German prefix: \(ReplyToMemo.prefixes())"
        )

        let currentLocalized = L10n.Nighthawk.TransferTab.AddMemo.replyTo(address)
        XCTAssertEqual(
            ReplyToMemo.address(in: "hello\n\(currentLocalized)"),
            address,
            "current locale prefix was not parsed: \(currentLocalized)"
        )

        for locale in try localeCodes() {
            let format = try stringsValue(locale: locale, key: ReplyToMemo.localizationKey)
            let memo = "hello\n\(format.replacingOccurrences(of: "%@", with: address))"
            XCTAssertEqual(
                ReplyToMemo.address(in: memo),
                address,
                "\(locale) memo was not parsed: \(memo)"
            )
            XCTAssertEqual(
                TransactionDetail.replyToAddress(in: memo),
                address,
                "\(locale) TransactionDetail parser missed: \(memo)"
            )
        }
    }

    func testParsingReturnsNilForNonReplyMemos() {
        XCTAssertNil(ReplyToMemo.address(in: ""))
        XCTAssertNil(ReplyToMemo.address(in: "hello"))
        XCTAssertNil(ReplyToMemo.address(in: "Kaffee & Kuchen"))
        XCTAssertNil(ReplyToMemo.address(in: "please reply when you can"))
        XCTAssertNil(ReplyToMemo.address(in: "Reply to:"))
        XCTAssertNil(ReplyToMemo.address(in: "Antwort an:"))
        XCTAssertNil(ReplyToMemo.address(in: "Reply to:   "))
        XCTAssertNil(TransactionDetail.replyToAddress(in: "hello"))
        XCTAssertNil(TransactionDetail.replyToAddress(in: "no address here"))
    }

    private func repoRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func localeCodes() throws -> [String] {
        let resources = repoRoot()
            .appendingPathComponent("modules/Sources/Generated/Resources")
        let names = try FileManager.default.contentsOfDirectory(atPath: resources.path)
        return names.compactMap { name in
            guard name.hasSuffix(".lproj") else { return nil }
            return String(name.dropLast(".lproj".count))
        }.sorted()
    }

    private func stringsValue(locale: String, key: String) throws -> String {
        let url = repoRoot()
            .appendingPathComponent("modules/Sources/Generated/Resources/\(locale).lproj/Localizable.strings")
        let text = try String(contentsOf: url, encoding: .utf8)
        let prefix = "\"\(key)\" = \""
        guard let line = text.split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
            .first(where: { $0.hasPrefix(prefix) })
        else {
            throw NSError(
                domain: "ReplyToMemoTests",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "\(locale) missing \(key)"]
            )
        }
        var value = String(line.dropFirst(prefix.count))
        if value.hasSuffix("\";") {
            value = String(value.dropLast(2))
        }
        return value
    }
}
