//
//  I18nFixesTests.swift
//  stealthTests
//
//  Localization of previously hardcoded English UI strings, and the DAO
//  yes-share percent marker that must stay identical in every locale.
//

import Generated
import Utils
import XCTest
@testable import Home
@testable import SendFlow
@testable import TransactionDetail

final class I18nFixesTests: XCTestCase {
    func testYesShareFormatSpecifiersMatchEnglishInEveryLocale() throws {
        let english = try stringsValue(locale: "en", key: "nighthawk.daoHub.yesShare")
        let englishSpecifiers = formatSpecifiers(in: english)
        XCTAssertEqual(englishSpecifiers, ["%%"], english)

        for locale in try localeCodes() where locale != "en" {
            let value = try stringsValue(locale: locale, key: "nighthawk.daoHub.yesShare")
            XCTAssertEqual(
                formatSpecifiers(in: value),
                englishSpecifiers,
                "\(locale) yesShare format specifiers must match en.lproj: \(value)"
            )
            XCTAssertTrue(
                value.contains("%%") || value.contains("%"),
                "\(locale) dropped the percent marker: \(value)"
            )
        }
    }

    func testNewUiKeysExistInEveryLocaleWithMatchingSpecifiers() throws {
        let keys = [
            "nighthawk.sync.method.unifOmr",
            "nighthawk.sync.method.trialDecrypt",
            "nighthawk.sync.method.trialDecryptShort",
            "nighthawk.sync.method.scanning",
            "nighthawk.sync.method.fetching",
            "nighthawk.calls.sasCompare",
            "nighthawk.chat.transportSessionDirect",
            "nighthawk.chat.transportMesh",
            "nighthawk.transferTab.addMemo.replyTo",
            "nighthawk.settingsTab.display.appearance.title",
            "nighthawk.settingsTab.display.appearance.dark",
            "nighthawk.settingsTab.display.appearance.light",
            "nighthawk.settingsTab.display.appearance.system",
            "nighthawk.settingsTab.display.theme.dark",
            "nighthawk.walletTab.testnetBadge"
        ]
        for key in keys {
            let english = try stringsValue(locale: "en", key: key)
            let englishSpecifiers = formatSpecifiers(in: english)
            for locale in try localeCodes() {
                let value = try stringsValue(locale: locale, key: key)
                XCTAssertFalse(value.isEmpty, "\(locale) missing \(key)")
                XCTAssertEqual(
                    formatSpecifiers(in: value),
                    englishSpecifiers,
                    "\(locale) \(key) format specifiers must match en.lproj"
                )
            }
            if key == "nighthawk.sync.method.unifOmr" {
                XCTAssertEqual(english, "UnifOMR v4")
            }
            if key == "nighthawk.settingsTab.display.theme.dark" {
                XCTAssertEqual(english, "Stealth")
                for locale in try localeCodes() {
                    XCTAssertEqual(
                        try stringsValue(locale: locale, key: key),
                        "Stealth",
                        "\(locale) must use the canonical Stealth theme name"
                    )
                }
            }
        }
    }

    func testSyncMethodNamesComeFromL10n() {
        XCTAssertEqual(DarkfiSyncMethod.unifOmr.displayName, L10n.Nighthawk.Sync.Method.unifOmr)
        XCTAssertEqual(DarkfiSyncMethod.trialDecrypt.displayName, L10n.Nighthawk.Sync.Method.trialDecrypt)
        XCTAssertEqual(DarkfiSyncMethod.unknown.displayName, L10n.General.unknown)
        XCTAssertEqual(DarkfiSyncMethod.unifOmr.shortLabel, L10n.Nighthawk.Sync.Method.unifOmr)
        XCTAssertEqual(DarkfiSyncMethod.trialDecrypt.shortLabel, L10n.Nighthawk.Sync.Method.trialDecryptShort)
        XCTAssertEqual(DarkfiSyncMethod.unifOmr.displayName, "UnifOMR v4")
    }

    func testSyncStatusPhaseHintsAreLocalized() {
        XCTAssertEqual(
            SyncStatusView.syncMethodPhaseHint(
                lightwalletdConnected: false,
                lightSyncStatusMessage: "UnifOMR 1/2 scanning"
            ),
            " · \(L10n.Nighthawk.Chat.Status.notConnected)"
        )
        XCTAssertEqual(
            SyncStatusView.syncMethodPhaseHint(
                lightwalletdConnected: true,
                lightSyncStatusMessage: "UnifOMR 1/2 scanning"
            ),
            " · \(L10n.Nighthawk.Sync.Method.scanning)"
        )
        XCTAssertEqual(
            SyncStatusView.syncMethodPhaseHint(
                lightwalletdConnected: true,
                lightSyncStatusMessage: "UnifOMR 2/2 fetching"
            ),
            " · \(L10n.Nighthawk.Sync.Method.fetching)"
        )
    }

    func testCallSafetyCodeCopyIsLocalized() {
        XCTAssertEqual(
            L10n.Nighthawk.Calls.sasCompare("1234"),
            "Code 1234 · compare with your contact"
        )
    }

    func testNymStatusLabelIsLocalizedAndNotTheRawEnum() {
        XCTAssertEqual(
            TorNetwork.State.NymStatus.stopped.localizedLabel,
            L10n.Nighthawk.Sync.Message.stopped
        )
        XCTAssertEqual(
            TorNetwork.State.NymStatus.bootstrapping.localizedLabel,
            L10n.Nighthawk.Chat.routeBootstrapping
        )
        XCTAssertEqual(
            TorNetwork.State.NymStatus.connected.localizedLabel,
            L10n.Nighthawk.Chat.Status.connected
        )
        XCTAssertEqual(
            TorNetwork.State.NymStatus.failed.localizedLabel,
            L10n.Nighthawk.Chat.Status.failedShort
        )
    }

    func testChatTransportDiagnosticsUseLocalizedTokens() {
        let summary = ChatView.localizedTransportSnapshotSummary(
            kind: "nym",
            phase: "ready",
            socksPort: 9050,
            sessionDirect: true,
            mesh: true
        )
        XCTAssertFalse(summary.contains("sessionDirect"), summary)
        XCTAssertTrue(summary.contains(L10n.Nighthawk.Chat.transportSessionDirect), summary)
        XCTAssertTrue(summary.contains(L10n.Nighthawk.Chat.transportMesh), summary)
    }

    func testAddMemoReplyToSuffixIsLocalized() {
        var state = AddMemo.State(receiveAddress: DarkfiAddress(stringEncoded: "drk1self"))
        state.memo = "Kaffee & Kuchen"
        state.isIncludeReplyToChecked = true
        XCTAssertEqual(
            state.fullMemo,
            "Kaffee & Kuchen\n\(L10n.Nighthawk.TransferTab.AddMemo.replyTo("drk1self"))"
        )
    }

    /// Copy must recover the address from a memo written in any shipped language.
    func testReplyToAddressParsesEveryLocalePrefix() throws {
        let address = "drk1self"
        XCTAssertEqual(
            TransactionDetail.replyToAddress(in: "hello\nReply to: \(address)"),
            address
        )
        for locale in try localeCodes() {
            let format = try stringsValue(locale: locale, key: "nighthawk.transferTab.addMemo.replyTo")
            let memo = "hello\n\(format.replacingOccurrences(of: "%@", with: address))"
            XCTAssertEqual(
                TransactionDetail.replyToAddress(in: memo),
                address,
                "\(locale) memo was not parsed: \(memo)"
            )
            XCTAssertEqual(
                ReplyToMemo.address(in: memo),
                address,
                "\(locale) shared parser missed: \(memo)"
            )
        }
    }

    /// Restore must strip a reply-to suffix saved under any shipped language.
    func testRestoreAcceptsEveryLocaleReplyToSuffix() throws {
        let address = "drk1self"
        for locale in try localeCodes() {
            let format = try stringsValue(locale: locale, key: "nighthawk.transferTab.addMemo.replyTo")
            let stored = "Kaffee & Kuchen\n\(format.replacingOccurrences(of: "%@", with: address))"
            var state = AddMemo.State(receiveAddress: DarkfiAddress(stringEncoded: address))
            state.restore(memo: stored)
            XCTAssertEqual(state.memo, "Kaffee & Kuchen", "\(locale) suffix stayed in the memo")
            XCTAssertTrue(state.isIncludeReplyToChecked, "\(locale) reply-to checkbox stayed off")
        }
    }

    /// These assertions fail on the unfixed sources, which still embed English.
    func testFlaggedSourcesNoLongerHardcodeEnglish() throws {
        let root = repoRoot()
        let forbidden: [(String, [String])] = [
            (
                "modules/Sources/Features/Home/Wallet/Views/SyncStatusView.swift",
                ["\" · not connected\"", "\" · scanning\"", "\" · fetching\""]
            ),
            (
                "modules/Sources/Features/Home/Chat/ChatView+Calls.swift",
                ["compare with your contact"]
            ),
            (
                "modules/Sources/Utils/DarkfiTypes.swift",
                ["return \"Trial decryption\"", "return \"Trial\""]
            ),
            (
                "modules/Sources/Features/Home/NighthawkSettings/TorNetwork/TorNetworkView.swift",
                ["nymStatus.rawValue"]
            ),
            (
                "modules/Sources/Features/Home/Chat/ChatView.swift",
                ["\" · sessionDirect\"", "\" · mesh\""]
            ),
            (
                "modules/Sources/Features/SendFlow/AddMemo/AddMemo.swift",
                ["receiveAddress.map { \"\\nReply to: \\($0.stringEncoded)\" }"]
            )
        ]
        for (relative, needles) in forbidden {
            let source = try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
            for needle in needles {
                XCTAssertFalse(source.contains(needle), "\(relative) still contains \(needle)")
            }
        }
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
                domain: "I18nFixesTests",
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

    private func formatSpecifiers(in value: String) -> [String] {
        var specs: [String] = []
        var index = value.startIndex
        while index < value.endIndex {
            guard value[index] == "%" else {
                index = value.index(after: index)
                continue
            }
            let next = value.index(after: index)
            guard next < value.endIndex else {
                specs.append("%")
                break
            }
            if value[next] == "%" {
                specs.append("%%")
                index = value.index(after: next)
                continue
            }
            var cursor = next
            while cursor < value.endIndex, "0123456789$-+".contains(value[cursor]) {
                cursor = value.index(after: cursor)
            }
            if cursor < value.endIndex {
                specs.append("%" + String(value[next...cursor]))
                index = value.index(after: cursor)
            } else {
                specs.append("%")
                break
            }
        }
        return specs
    }
}
