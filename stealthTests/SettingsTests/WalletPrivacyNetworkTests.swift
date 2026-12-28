//
//  WalletPrivacyNetworkTests.swift
//  stealthTests
//
//  Wallet network preference (Nym default) and the Nym SOCKS endpoint rewrite.
//

@testable import DarkfiCore
import Generated
@testable import Models
import SwiftUI
import UIComponents
import UserDefaults
import UserPreferencesStorage
import Utils
import XCTest

final class WalletPrivacyNetworkTests: XCTestCase {
    private var defaults: UserDefaults!
    private var storage: UserPreferencesStorage!

    override func setUp() {
        super.setUp()
        let suite = "WalletPrivacyNetworkTests"
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: suite)
        storage = UserPreferencesStorage(
            icon: .default,
            defaultTheme: .default,
            currency: .off,
            selectedScreenMode: .keepOn,
            selectedSyncNotificationFrequency: .off,
            biometricsEnabled: false,
            bandit: false,
            firstSync: true,
            useCustomLightwalletd: false,
            selectedCustomLightwalletdServer: nil,
            userDefaults: .live(userDefaults: defaults)
        )
    }

    func testFreshInstallDefaultsToNym() {
        XCTAssertEqual(storage.walletPrivacyNetwork, .nym)
        XCTAssertFalse(storage.torForWalletEnabled)
    }

    func testNetworkRoundTrip() {
        storage.setWalletPrivacyNetwork(.tor)
        XCTAssertEqual(storage.walletPrivacyNetwork, .tor)
        XCTAssertTrue(storage.torForWalletEnabled)

        storage.setWalletPrivacyNetwork(.direct)
        XCTAssertEqual(storage.walletPrivacyNetwork, .direct)
        XCTAssertFalse(storage.torForWalletEnabled)
    }

    func testUnknownStoredValueFallsBackToNym() {
        defaults.set("i2p", forKey: UserPreferencesStorage.Constants.darkfiWalletPrivacyNetwork.rawValue)
        XCTAssertEqual(storage.walletPrivacyNetwork, .nym)
    }

    func testRemoteEndpointGoesThroughNymSocksPort() {
        let url = TorDarkfidEndpoint.toConnectUrl(
            endpoint: "https://lw.example:9067",
            torEnabled: true,
            socksPort: NighthawkSetting.PrivacyNetwork.nymSocksPort
        )
        XCTAssertEqual(url, "socks5://127.0.0.1:1080/lw.example:9067")
    }

    func testLoopbackEndpointStaysDirectUnderNym() {
        let url = TorDarkfidEndpoint.toConnectUrl(
            endpoint: "tcp://127.0.0.1:9067",
            torEnabled: true,
            socksPort: NighthawkSetting.PrivacyNetwork.nymSocksPort
        )
        XCTAssertEqual(url, "tcp://127.0.0.1:9067")
    }
}

final class ThemeParityTests: XCTestCase {
    func testLightAndMidnightAreSelectable() {
        XCTAssertEqual(NighthawkSetting.Theme.allCases, [.default, .cyberpunk, .dark, .midnight, .light, .paper])
        XCTAssertEqual(NighthawkSetting.Theme.light.colorScheme, .light)
        XCTAssertEqual(NighthawkSetting.Theme.midnight.colorScheme, .dark)
        XCTAssertEqual(NighthawkSetting.Theme.light.paletteOverride, .light)
        XCTAssertEqual(NighthawkSetting.Theme.midnight.paletteOverride, .midnight)
        XCTAssertNil(NighthawkSetting.Theme.light.drawnLook)
        XCTAssertNil(NighthawkSetting.Theme.midnight.drawnLook)
    }

    func testSystemThemeIsCyberpunkWhenDarkAndPaperWhenLight() {
        XCTAssertEqual(NighthawkSetting.Theme.default.resolved(systemIsDark: true), .cyberpunk)
        XCTAssertEqual(NighthawkSetting.Theme.default.resolved(systemIsDark: false), .paper)
        // An explicit choice ignores the system appearance.
        XCTAssertEqual(NighthawkSetting.Theme.cyberpunk.resolved(systemIsDark: false), .cyberpunk)
        XCTAssertEqual(NighthawkSetting.Theme.light.resolved(systemIsDark: true), .light)
        XCTAssertEqual(NighthawkSetting.Theme.cyberpunk.drawnLook, .chalk)
        XCTAssertEqual(NighthawkSetting.Theme.paper.drawnLook, .pencil)
        XCTAssertEqual(NighthawkSetting.Theme.cyberpunk.paletteOverride, .cyberpunk)
        XCTAssertEqual(NighthawkSetting.Theme.paper.colorScheme, .light)
    }

    /// Non-view color tokens read `currentTheme`. It must hold the resolved
    /// theme from launch, or a light-mode System theme would mix Paper colors
    /// with Cyberpunk accents and lines.
    @MainActor
    func testCurrentThemeSnapshotHoldsResolvedThemeFromLaunch() {
        let shared = NighthawkThemeController.shared.theme
        defer { _ = NighthawkThemeController(stored: shared, systemIsDark: true) }

        let light = NighthawkThemeController(stored: .default, systemIsDark: false)
        XCTAssertEqual(light.theme, .paper)
        XCTAssertEqual(NighthawkThemeController.currentTheme, .paper)
        XCTAssertEqual(ColorAsset.paletteOverride, .paper)
        XCTAssertEqual(NighthawkThemeController.currentTheme.drawnLook, .pencil)

        let dark = NighthawkThemeController(stored: .default, systemIsDark: true)
        XCTAssertEqual(dark.theme, .cyberpunk)
        XCTAssertEqual(NighthawkThemeController.currentTheme, .cyberpunk)
        XCTAssertEqual(ColorAsset.paletteOverride, .cyberpunk)
    }
}

final class PaymentRequestUriTests: XCTestCase {
    func testLinkHasADotWhenTheAmountWasTypedWithAComma() {
        let uri = PaymentRequestUri.build(address: "drk1abc", amount: "7,25", memo: nil, separator: ",")
        XCTAssertEqual(uri, "drk:drk1abc?amount=7.25")
        XCTAssertEqual(PaymentRequestUri.parse(uri)?.amount.flatMap(DrkAmount.from(decimalString:)), 725_000_000)
    }

    func testInvoiceIncludesAmountAndMemo() {
        let uri = PaymentRequestUri.build(address: "drk1abc", amount: "1.5", memo: "lunch & tea", separator: ".")
        XCTAssertTrue(uri.hasPrefix("drk:drk1abc?"))
        XCTAssertTrue(uri.contains("amount=1.5"))
        XCTAssertTrue(uri.contains("memo="))
        XCTAssertFalse(uri.contains("memo=lunch & tea"))
        let parsed = PaymentRequestUri.parse(uri)
        XCTAssertEqual(parsed?.address, "drk1abc")
        XCTAssertEqual(parsed?.amount, "1.5")
        XCTAssertEqual(parsed?.memo, "lunch & tea")
    }

    func testBareAddressWhenAmountAndMemoAreBlank() {
        XCTAssertEqual(PaymentRequestUri.build(address: "drk1abc", amount: "  ", memo: nil), "drk:drk1abc")
    }
}

final class DeviceAddressBookTests: XCTestCase {
    override func tearDown() {
        DeviceAddressBook.removeAll()
        NighthawkContactStore.removeAll()
        super.tearDown()
    }

    func testUpsertComparesBase58AddressesCaseSensitively() {
        DeviceAddressBook.removeAll()
        let first = DeviceAddressBook.upsert(label: "old", address: "Drk1abc")
        XCTAssertEqual(first.count, 1)

        // Base58 is case-sensitive: "drk1abc" is distinct from "Drk1abc".
        let distinct = DeviceAddressBook.upsert(label: "Ada", address: "drk1abc")
        XCTAssertEqual(distinct.count, 2)
        XCTAssertEqual(distinct[0].label, "Ada")
        XCTAssertEqual(distinct[0].address, "drk1abc")

        // Exact same Base58 case replaces existing entry.
        let replaced = DeviceAddressBook.upsert(label: "AdaNew", address: "drk1abc")
        XCTAssertEqual(replaced.count, 2)
        XCTAssertEqual(replaced[0].label, "AdaNew")
        XCTAssertEqual(DeviceAddressBook.load().count, 2)
    }

    func testNighthawkContactStoreAllowsWalletOnlyAndContactInviteUri() {
        NighthawkContactStore.removeAll()
        let walletOnly = NighthawkContact(
            id: "bob",
            nickname: "Bob",
            dmPublicKey: "",
            walletAddress: "fRGoBKrJuxKutPqQVGu6Mpp94uEREg6yDG9MZponXoJ1KzMGEeSAtjxm"
        )
        let saved = NighthawkContactStore.upsert(walletOnly)
        XCTAssertEqual(saved.count, 1)
        XCTAssertEqual(saved.first?.nickname, "Bob")
        XCTAssertEqual(
            DeviceAddressBook.load().first?.address,
            "fRGoBKrJuxKutPqQVGu6Mpp94uEREg6yDG9MZponXoJ1KzMGEeSAtjxm"
        )

        let key = "4wBqpZM9xaSheZzJSMawUKKwhdpChKbZ5eu5ky4Vigw"
        let uri = NighthawkContacts.contactCardUri(dmPublicKey: key, nickname: "Ada")
        XCTAssertEqual(uri, key)
        let parsed = NighthawkContacts.parseInvite(uri ?? "")
        XCTAssertEqual(parsed?.dmPublicKey, key)
        XCTAssertEqual(parsed?.nickname, "")
        XCTAssertNil(parsed?.walletAddress)
    }
}

final class FudOfferTests: XCTestCase {
    func testParseAndPolicy() {
        let uri = FudUri.parse("fud://Abcd12/notes.txt")
        XCTAssertEqual(uri?.infoHash, "Abcd12")
        XCTAssertEqual(uri?.fileName, "notes.txt")
        XCTAssertNil(FudUri.parse("fud://ab/../x"))
        XCTAssertEqual(
            FudTransferPolicy.decide(enabled: true, privateTransport: true, meshOn: false, uri: uri),
            .allowed
        )
        XCTAssertEqual(
            FudTransferPolicy.decide(enabled: false, privateTransport: true, meshOn: false, uri: uri),
            .disabled
        )
        XCTAssertEqual(
            FudTransferPolicy.decide(enabled: true, privateTransport: false, meshOn: false, uri: uri),
            .needsPrivateTransport
        )
        XCTAssertEqual(FudUri.find(in: "see fud://abcd/file.bin thanks")?.fileName, "file.bin")
    }

    func testQueueWritesJson() throws {
        let uri = try XCTUnwrap(FudUri.parse("fud://abcd/file.bin"))
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let file = try FudOfferInbox.queue(uri: uri, directory: dir)
        let data = try Data(contentsOf: file)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        XCTAssertEqual(json?["infoHash"] as? String, "abcd")
        XCTAssertEqual(json?["fileName"] as? String, "file.bin")
        try? FileManager.default.removeItem(at: dir)
    }
}

final class NymConnectionTests: XCTestCase {
    /// Another app holds port 1080, so Rust listens elsewhere. Price quotes and calls go there.
    func testNymTrafficFollowsTheProxyToAnotherPort() {
        let moved = #"{"kind":"nym","phase":"ready","mesh":false,"socksPort":51234}"#
        XCTAssertEqual(DarkfiFfiSafe.nymDialPort(1080, snapshotJson: moved), 51_234)

        let tor = #"{"kind":"tor","phase":"ready","mesh":false,"socksPort":9050}"#
        let direct = #"{"kind":"direct","phase":"ready","mesh":false,"socksPort":null}"#
        for other in [tor, direct, ""] {
            XCTAssertEqual(DarkfiFfiSafe.nymDialPort(1080, snapshotJson: other), 1080)
        }
    }

    /// The names in the snapshot are the ones that Rust writes.
    func testTheDialPortComesFromRust() {
        defer { TransportHooks.apply(kind: 2, nymPort: 1080, torPort: 9050) }
        TransportHooks.apply(kind: 0, nymPort: 1234, torPort: 9050)
        XCTAssertEqual(DarkfiFfiSafe.nymDialPort(1080), 1234)
        TransportHooks.apply(kind: 1, nymPort: 1234, torPort: 9050)
        XCTAssertEqual(DarkfiFfiSafe.nymDialPort(1080), 1080)
    }

    /// Every one of these updates dropped the Nym tunnel, the one at launch included.
    func testOnlyAMoveToAnotherNetworkCounts() {
        var moves = NetworkMoves()
        XCTAssertFalse(moves.isMove(online: true, interface: "en0"), "the network the app started on")
        XCTAssertFalse(moves.isMove(online: true, interface: "en0"), "a detail of the same path")
        XCTAssertTrue(moves.isMove(online: true, interface: "pdp_ip0"), "Wi-Fi to mobile data")

        XCTAssertFalse(moves.isMove(online: false, interface: ""), "nothing to connect to")
        XCTAssertTrue(moves.isMove(online: true, interface: "pdp_ip0"), "back after a gap")
        XCTAssertFalse(moves.isMove(online: true, interface: "pdp_ip0"))
    }

    func testAnAppThatStartsOfflineHasNoTunnelToDrop() {
        var moves = NetworkMoves()
        XCTAssertFalse(moves.isMove(online: false, interface: ""))
        XCTAssertFalse(moves.isMove(online: true, interface: "en0"))
    }
}

/// The dark theme reads the Nighthawk colors from the asset catalog. A color set
/// with only Light and Dark entries has no default, so `UIColor(named:)` returns
/// nil under the light appearance and the SwiftGen accessor stops the app at
/// launch. Every color must load for every appearance.
final class ThemeColorAssetTests: XCTestCase {
    private let nighthawkColors: [ColorAsset] = [
        Asset.Colors.Nighthawk.accent, Asset.Colors.Nighthawk.accentDeep,
        Asset.Colors.Nighthawk.accentMuted, Asset.Colors.Nighthawk.accentPressed,
        Asset.Colors.Nighthawk.calloutFill, Asset.Colors.Nighthawk.calloutOn,
        Asset.Colors.Nighthawk.charcoalDeep, Asset.Colors.Nighthawk.charcoalRaised,
        Asset.Colors.Nighthawk.dangerous, Asset.Colors.Nighthawk.darkNavy,
        Asset.Colors.Nighthawk.elevated, Asset.Colors.Nighthawk.error,
        Asset.Colors.Nighthawk.moonlit, Asset.Colors.Nighthawk.navy,
        Asset.Colors.Nighthawk.parmaviolet, Asset.Colors.Nighthawk.peach,
        Asset.Colors.Nighthawk.richBlack, Asset.Colors.Nighthawk.secondaryFill,
        Asset.Colors.Nighthawk.steelBorder, Asset.Colors.Nighthawk.steelBorderMuted,
        Asset.Colors.Nighthawk.textBody, Asset.Colors.Nighthawk.textHeader,
        Asset.Colors.Nighthawk.textMuted
    ]

    func testNighthawkColorsLoadUnderEveryAppearance() {
        for style in [UIUserInterfaceStyle.unspecified, .light, .dark] {
            UITraitCollection(userInterfaceStyle: style).performAsCurrent {
                for asset in nighthawkColors {
                    XCTAssertNotNil(UIColor(asset: asset), "\(asset.name) with style \(style.rawValue)")
                }
            }
        }
    }
}
