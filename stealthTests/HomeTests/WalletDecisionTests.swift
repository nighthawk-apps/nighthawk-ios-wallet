//
//  WalletDecisionTests.swift
//  stealthTests
//
//  Wallet hub action order and the testnet-only header pill.
//

import ComposableArchitecture
import Generated
import SwiftUI
import Utils
import XCTest
@testable import Home

@MainActor
final class WalletDecisionTests: XCTestCase {
    override func invokeTest() {
        withDependencies {
            HomeTestSupport.configureDependencies(&$0)
        } operation: {
            super.invokeTest()
        }
    }

    func testPrimaryWalletActionsAreSendReceiveRequest() {
        XCTAssertEqual(WalletPrimaryAction.allCases, [.send, .receive, .request])
        XCTAssertEqual(WalletPrimaryAction.send.title, L10n.Nighthawk.WalletTab.actionSend)
        XCTAssertEqual(WalletPrimaryAction.receive.title, L10n.Nighthawk.WalletTab.actionReceive)
        XCTAssertEqual(WalletPrimaryAction.request.title, L10n.Nighthawk.WalletTab.actionRequest)
    }

    func testWalletActionChipsAppearInSendReceiveRequestOrder() {
        let store = Store(initialState: Wallet.State()) { Wallet() }
        let host = HomeViewTestHarness.host(
            WalletView(store: store)
                .environment(\.layoutDirection, .leftToRight)
        )
        guard
            let send = HomeViewTestHarness.firstNode(
                in: host.view,
                identifier: "nighthawk.wallet.action.send"
            ),
            let receive = HomeViewTestHarness.firstNode(
                in: host.view,
                identifier: "nighthawk.wallet.action.receive"
            ),
            let request = HomeViewTestHarness.firstNode(
                in: host.view,
                identifier: "nighthawk.wallet.action.request"
            )
        else {
            XCTFail("Wallet is missing Send, Receive, or Request")
            return
        }
        let sendX = send.frame(in: host.view).minX
        let receiveX = receive.frame(in: host.view).minX
        let requestX = request.frame(in: host.view).minX
        XCTAssertLessThan(sendX, receiveX, "Send should sit left of Receive")
        XCTAssertLessThan(receiveX, requestX, "Receive should sit left of Request")
    }

    func testTestnetPillShowsOnTestnetAndHidesOnMainnet() {
        XCTAssertTrue(WalletNetworkBadge.showsTestnetPill(network: .testnet))
        XCTAssertFalse(WalletNetworkBadge.showsTestnetPill(network: .mainnet))
        XCTAssertEqual(DarkfiNetwork.active(), .testnet)
    }

    func testWalletHeaderShowsAccessibleTestnetPillOnTestnetBuild() {
        let store = Store(initialState: Wallet.State()) { Wallet() }
        let host = HomeViewTestHarness.host(WalletView(store: store))
        guard let pill = HomeViewTestHarness.firstNode(
            in: host.view,
            identifier: "nighthawk.wallet.testnetBadge"
        ) else {
            XCTFail("Testnet wallet header is missing the Testnet pill")
            return
        }
        XCTAssertEqual(pill.label, L10n.Nighthawk.WalletTab.testnetBadge)
        XCTAssertFalse(pill.label.isEmpty)
    }

    func testTestnetPillGrowsWithDynamicTypeAndStaysVisible() {
        let store = Store(initialState: Wallet.State()) { Wallet() }
        let defaultHost = HomeViewTestHarness.host(
            WalletView(store: store)
                .environment(\.dynamicTypeSize, .large)
                .environment(\.sizeCategory, .large)
        )
        guard let defaultPill = HomeViewTestHarness.firstNode(
            in: defaultHost.view,
            identifier: "nighthawk.wallet.testnetBadge"
        ) else {
            XCTFail("Wallet is missing the Testnet pill")
            return
        }
        let defaultHeight = defaultPill.frame(in: defaultHost.view).height

        let xxlHost = HomeViewTestHarness.host(
            WalletView(store: store)
                .environment(\.dynamicTypeSize, .accessibility3)
                .environment(\.sizeCategory, .accessibilityExtraLarge)
        )
        guard let xxlPill = HomeViewTestHarness.firstNode(
            in: xxlHost.view,
            identifier: "nighthawk.wallet.testnetBadge"
        ) else {
            XCTFail("Wallet is missing the Testnet pill at accessibility-extra-large")
            return
        }
        let xxlFrame = xxlPill.frame(in: xxlHost.view)
        XCTAssertGreaterThanOrEqual(
            xxlFrame.height,
            defaultHeight,
            "Testnet pill ignored Dynamic Type, default: \(defaultHeight), XXL: \(xxlFrame.height)"
        )
        XCTAssertGreaterThan(xxlFrame.width, 0)
        XCTAssertGreaterThan(xxlFrame.height, 0)
        XCTAssertGreaterThanOrEqual(xxlFrame.minX, xxlHost.view.bounds.minX - 0.5)
        XCTAssertLessThanOrEqual(xxlFrame.maxX, xxlHost.view.bounds.maxX + 0.5)
        XCTAssertGreaterThanOrEqual(xxlFrame.minY, xxlHost.view.bounds.minY - 0.5)
        XCTAssertLessThanOrEqual(xxlFrame.maxY, xxlHost.view.bounds.maxY + 0.5)
    }
}
