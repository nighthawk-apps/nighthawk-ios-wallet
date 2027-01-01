//
//  ReceiveAndSecretUxTests.swift
//  stealthTests
//
//  Receive address generation, DM secret masking, seed confirmation visibility,
//  and empty transaction history reachability.
//

import Combine
import ComposableArchitecture
import Generated
import MnemonicClient
import Models
import RecoveryPhraseDisplay
import SwiftUI
import UIKit
import Utils
import WalletStorage
import XCTest
@testable import Home
@testable import Receive
@testable import SDKSynchronizer

@MainActor
final class ReceiveAndSecretUxTests: XCTestCase {
    private let freshAddress = "darkfi1fresh_receive_address"
    private let previousAddress = "darkfi1previous_receive_address"
    /// Placeholder secret used only to assert the field is masked. Not a real key.
    private let maskedSecret = "masked-dm-secret-placeholder"

    func testGenerateNewAddressTappedDerivesAndStoresFreshAddress() async {
        let store = TestStore(
            initialState: Receive.State(
                receiveAddress: DarkfiAddress(stringEncoded: previousAddress)
            ),
            reducer: Receive.init
        )

        await store.send(.generateNewAddressTapped) {
            $0.isGenerating = true
        }
        await store.receive(\.delegate.generateNewAddress)
        await store.send(.newAddressGenerated(freshAddress)) {
            $0.isGenerating = false
            $0.generatedAddress = self.freshAddress
            $0.receiveAddress = DarkfiAddress(stringEncoded: self.freshAddress)
            $0.toast = .newAddressGenerated
        }
    }

    func testGenerateNewAddressFailureSurfacesToast() async {
        let store = TestStore(
            initialState: Receive.State(
                receiveAddress: DarkfiAddress(stringEncoded: previousAddress)
            ),
            reducer: Receive.init
        )

        await store.send(.generateNewAddressTapped) {
            $0.isGenerating = true
        }
        await store.receive(\.delegate.generateNewAddress)
        await store.send(.generateAddressFailed) {
            $0.isGenerating = false
            $0.toast = .generateFailed
        }
        XCTAssertNil(store.state.generatedAddress)
        XCTAssertEqual(store.state.receiveAddress?.stringEncoded, previousAddress)
    }

    func testShowQrAndCopyAreIgnoredWhileGenerating() async {
        var initial = Receive.State(
            receiveAddress: DarkfiAddress(stringEncoded: previousAddress)
        )
        initial.isGenerating = true
        let store = TestStore(initialState: initial, reducer: Receive.init)

        await store.send(.showQrCodeTapped)
        await store.send(.copyAddressTapped)
        await store.send(.closeButtonTapped)
        XCTAssertTrue(store.state.isGenerating)
        XCTAssertNil(store.state.toast)
    }

    func testReceiveViewGenerateButtonCallsAddressDependency() {
        let store = Store(
            initialState: ReceiveScreenHost.State(
                receive: Receive.State(
                    receiveAddress: DarkfiAddress(stringEncoded: previousAddress)
                )
            )
        ) {
            ReceiveScreenHost()
        } withDependencies: {
            $0.sdkSynchronizer = .inert
            $0.sdkSynchronizer.generateNewAddress = { self.freshAddress }
        }

        let host = ReceiveViewTestHarness.host(
            ReceiveView(store: store.scope(state: \.receive, action: \.receive))
        )
        XCTAssertNotNil(
            host.view.findReceiveSubview(accessibilityIdentifier: "nighthawk.receive.generateNewAddress"),
            "Receive screen must offer a New Address action"
        )
        host.view.tapReceiveSubview(accessibilityIdentifier: "nighthawk.receive.generateNewAddress")
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))

        XCTAssertEqual(store.receive.generatedAddress, freshAddress)
        XCTAssertEqual(store.receive.receiveAddress?.stringEncoded, freshAddress)
        XCTAssertNotNil(
            host.view.findReceiveSubview(accessibilityIdentifier: "nighthawk.receive.generatedAddress")
        )
        let generatedLabel = host.view.receiveAccessibilityLabel(
            identifier: "nighthawk.receive.generatedAddress"
        )
        XCTAssertEqual(generatedLabel, freshAddress)
        XCTAssertFalse(generatedLabel?.isEmpty ?? true)
    }

    func testHomePersistsGeneratedReceiveAddress() async {
        var initial = HomeTestSupport.makeState()
        initial.$walletInfo.withLock {
            $0.receiveAddress = DarkfiAddress(stringEncoded: previousAddress)
        }
        initial.chat.receiveAddress = previousAddress
        initial.transfer.destination = .receive(
            .init(receiveAddress: DarkfiAddress(stringEncoded: previousAddress))
        )
        let store = TestStore(initialState: initial, reducer: Home.init) {
            HomeTestSupport.configureDependencies(&$0)
            $0.sdkSynchronizer.generateNewAddress = { self.freshAddress }
            $0.sdkSynchronizer.getAddress = {
                DarkfiAddress(stringEncoded: self.freshAddress)
            }
        }
        store.exhaustivity = .off

        await store.send(.transfer(.destination(.presented(.receive(.generateNewAddressTapped)))))
        await store.receive(\.transfer.destination.receive.newAddressGenerated)
        XCTAssertEqual(store.state.walletInfo.receiveAddress?.stringEncoded, freshAddress)
        XCTAssertEqual(store.state.chat.receiveAddress, freshAddress)
    }

    func testGeneratedReceiveAddressSurvivesPinnedAddressReload() async {
        var initial = HomeTestSupport.makeState()
        initial.$walletInfo.withLock {
            $0.receiveAddress = DarkfiAddress(stringEncoded: previousAddress)
        }
        initial.chat.receiveAddress = previousAddress
        initial.transfer.destination = .receive(
            .init(receiveAddress: DarkfiAddress(stringEncoded: previousAddress))
        )
        let store = TestStore(initialState: initial, reducer: Home.init) {
            HomeTestSupport.configureDependencies(&$0)
            $0.sdkSynchronizer.generateNewAddress = { self.freshAddress }
            $0.sdkSynchronizer.getAddress = {
                DarkfiAddress(stringEncoded: self.freshAddress)
            }
        }
        store.exhaustivity = .off

        await store.send(.transfer(.destination(.presented(.receive(.generateNewAddressTapped)))))
        await store.receive(\.transfer.destination.receive.newAddressGenerated)
        await store.send(.receiveAddressLoaded(DarkfiAddress(stringEncoded: freshAddress)))
        await store.receive(\.delegate.receiveAddressResponse)

        XCTAssertEqual(
            store.state.walletInfo.receiveAddress?.stringEncoded,
            freshAddress,
            "Pinned-address reload must keep the generated receive address"
        )
        XCTAssertEqual(store.state.chat.receiveAddress, freshAddress)
    }

    func testGeneratedReceiveAddressSurvivesUpToDateSynchronizerRefresh() async {
        var initial = HomeTestSupport.makeState()
        initial.$walletInfo.withLock {
            $0.receiveAddress = DarkfiAddress(stringEncoded: previousAddress)
        }
        initial.chat.receiveAddress = previousAddress
        initial.transfer.destination = .receive(
            .init(receiveAddress: DarkfiAddress(stringEncoded: previousAddress))
        )
        let store = TestStore(initialState: initial, reducer: Home.init) {
            HomeTestSupport.configureDependencies(&$0)
            $0.sdkSynchronizer.generateNewAddress = { self.freshAddress }
            $0.sdkSynchronizer.getAddress = {
                DarkfiAddress(stringEncoded: self.freshAddress)
            }
            $0.sdkSynchronizer.listTokenBalances = { [] }
            $0.sdkSynchronizer.getAllTransactions = { [] }
            $0.sdkSynchronizer.latestState = {
                SynchronizerState(syncStatus: .upToDate, confirmedBalance: 1, latestBlockHeight: 10)
            }
        }
        store.exhaustivity = .off

        await store.send(.transfer(.destination(.presented(.receive(.generateNewAddressTapped)))))
        await store.receive(\.transfer.destination.receive.newAddressGenerated)

        let upToDate = SynchronizerState(
            syncStatus: .upToDate,
            confirmedBalance: 1,
            latestBlockHeight: 10
        )
        await store.send(.synchronizerStateChanged(upToDate))
        await store.receive(\.receiveAddressLoaded)

        XCTAssertEqual(
            store.state.walletInfo.receiveAddress?.stringEncoded,
            freshAddress,
            "Up-to-date sync refresh must keep the generated receive address"
        )
        XCTAssertEqual(store.state.chat.receiveAddress, freshAddress)
    }

    func testShowQrAfterPinnedReloadUsesGeneratedAddress() async {
        var initial = HomeTestSupport.makeState()
        initial.$walletInfo.withLock {
            $0.receiveAddress = DarkfiAddress(stringEncoded: previousAddress)
        }
        initial.chat.receiveAddress = previousAddress
        initial.transfer.destination = .receive(
            .init(receiveAddress: DarkfiAddress(stringEncoded: previousAddress))
        )
        let store = TestStore(initialState: initial, reducer: Home.init) {
            HomeTestSupport.configureDependencies(&$0)
            $0.sdkSynchronizer.generateNewAddress = { self.freshAddress }
            $0.sdkSynchronizer.getAddress = {
                DarkfiAddress(stringEncoded: self.freshAddress)
            }
        }
        store.exhaustivity = .off

        await store.send(.transfer(.destination(.presented(.receive(.generateNewAddressTapped)))))
        await store.receive(\.transfer.destination.receive.newAddressGenerated)
        await store.send(.receiveAddressLoaded(DarkfiAddress(stringEncoded: freshAddress)))
        await store.receive(\.delegate.receiveAddressResponse)
        await store.send(.transfer(.destination(.presented(.receive(.showQrCodeTapped)))))
        await store.receive(\.wallet.delegate.showAddresses)

        XCTAssertEqual(
            store.state.destination?.addresses?.receiveAddress?.stringEncoded,
            freshAddress,
            "Show QR must open Addresses with the generated receive address"
        )
    }

    func testHomeOnAppearKeepsPinnedGeneratedReceiveAddress() async {
        var initial = HomeTestSupport.makeState()
        initial.$walletInfo.withLock {
            $0.receiveAddress = DarkfiAddress(stringEncoded: freshAddress)
        }
        initial.chat.receiveAddress = freshAddress
        let store = TestStore(initialState: initial, reducer: Home.init) {
            HomeTestSupport.configureDependencies(&$0)
            $0.sdkSynchronizer.getAddress = {
                DarkfiAddress(stringEncoded: self.freshAddress)
            }
            $0.sdkSynchronizer.listTokenBalances = { [] }
            $0.sdkSynchronizer.stateStream = { Empty().eraseToAnyPublisher() }
            $0.userStoredPreferences.fiatCurrency = { .off }
        }
        store.exhaustivity = .off

        await store.send(.onAppear)
        await store.receive(\.receiveAddressLoaded)

        XCTAssertEqual(store.state.walletInfo.receiveAddress?.stringEncoded, freshAddress)
        XCTAssertEqual(store.state.chat.receiveAddress, freshAddress)
    }

    /// Home never observed `.newAddressGenerated`. `getAddress()` already returns
    /// the pin, matching a Receive sheet dismissed while generation was in flight.
    func testPinnedAddressReloadReplacesStalePrimaryWhenHomeMissedGeneration() async {
        var initial = HomeTestSupport.makeState()
        initial.$walletInfo.withLock {
            $0.receiveAddress = DarkfiAddress(stringEncoded: previousAddress)
        }
        initial.chat.receiveAddress = previousAddress
        let store = TestStore(initialState: initial, reducer: Home.init) {
            HomeTestSupport.configureDependencies(&$0)
        }
        store.exhaustivity = .off

        await store.send(.receiveAddressLoaded(DarkfiAddress(stringEncoded: freshAddress)))
        await store.receive(\.delegate.receiveAddressResponse)

        XCTAssertEqual(
            store.state.walletInfo.receiveAddress?.stringEncoded,
            freshAddress,
            "Reload must adopt the pinned receive address even when Home still holds the primary"
        )
        XCTAssertEqual(store.state.chat.receiveAddress, freshAddress)
    }

    /// Receive was dismissed after New Address pinned `freshAddress`, so Home
    /// never copied `.newAddressGenerated`. The next up-to-date refresh must
    /// adopt the address `getAddress()` now returns.
    func testDismissedReceiveGenerationAppliesPinnedAddressOnSyncRefresh() async {
        var initial = HomeTestSupport.makeState()
        initial.$walletInfo.withLock {
            $0.receiveAddress = DarkfiAddress(stringEncoded: previousAddress)
        }
        initial.chat.receiveAddress = previousAddress
        let store = TestStore(initialState: initial, reducer: Home.init) {
            HomeTestSupport.configureDependencies(&$0)
            $0.sdkSynchronizer.getAddress = {
                DarkfiAddress(stringEncoded: self.freshAddress)
            }
            $0.sdkSynchronizer.listTokenBalances = { [] }
            $0.sdkSynchronizer.getAllTransactions = { [] }
            $0.sdkSynchronizer.latestState = {
                SynchronizerState(syncStatus: .upToDate, confirmedBalance: 1, latestBlockHeight: 10)
            }
        }
        store.exhaustivity = .off

        let upToDate = SynchronizerState(
            syncStatus: .upToDate,
            confirmedBalance: 1,
            latestBlockHeight: 10
        )
        await store.send(.synchronizerStateChanged(upToDate))
        await store.receive(\.receiveAddressLoaded)

        XCTAssertEqual(
            store.state.walletInfo.receiveAddress?.stringEncoded,
            freshAddress,
            "Sync refresh after a dismissed New Address must advertise the pinned address"
        )
        XCTAssertEqual(store.state.chat.receiveAddress, freshAddress)
    }

    func testDismissedReceiveSheetReloadsPinnedAddress() async {
        var initial = HomeTestSupport.makeState()
        initial.$walletInfo.withLock {
            $0.receiveAddress = DarkfiAddress(stringEncoded: previousAddress)
        }
        initial.chat.receiveAddress = previousAddress
        initial.transfer.destination = .receive(
            .init(receiveAddress: DarkfiAddress(stringEncoded: previousAddress))
        )
        let store = TestStore(initialState: initial, reducer: Home.init) {
            HomeTestSupport.configureDependencies(&$0)
            $0.sdkSynchronizer.getAddress = {
                DarkfiAddress(stringEncoded: self.freshAddress)
            }
        }
        store.exhaustivity = .off

        await store.send(.transfer(.destination(.dismiss)))
        await store.receive(\.receiveAddressLoaded)

        XCTAssertEqual(
            store.state.walletInfo.receiveAddress?.stringEncoded,
            freshAddress,
            "Closing Receive must reload the pinned address into walletInfo"
        )
        XCTAssertEqual(store.state.chat.receiveAddress, freshAddress)
    }

    func testNilAddressReloadDoesNotClearExistingReceiveAddress() async {
        var initial = HomeTestSupport.makeState()
        initial.$walletInfo.withLock {
            $0.receiveAddress = DarkfiAddress(stringEncoded: previousAddress)
        }
        initial.chat.receiveAddress = previousAddress
        let store = TestStore(initialState: initial, reducer: Home.init) {
            HomeTestSupport.configureDependencies(&$0)
        }
        store.exhaustivity = .off

        await store.send(.receiveAddressLoaded(nil))
        await store.receive(\.delegate.receiveAddressResponse)

        XCTAssertEqual(store.state.walletInfo.receiveAddress?.stringEncoded, previousAddress)
        XCTAssertEqual(store.state.chat.receiveAddress, previousAddress)
    }

    func testReceiveAddressResolutionPrefersPinnedGeneratedAddress() {
        XCTAssertEqual(
            ReceiveAddressResolution.current(pinned: freshAddress, primary: previousAddress),
            freshAddress
        )
        XCTAssertEqual(
            ReceiveAddressResolution.current(pinned: nil, primary: previousAddress),
            previousAddress
        )
        XCTAssertEqual(
            ReceiveAddressResolution.current(pinned: "  ", primary: previousAddress),
            previousAddress
        )
        XCTAssertNil(ReceiveAddressResolution.current(pinned: nil, primary: nil))
    }

    func testPinnedReceiveAddressSurvivesProcessRelaunch() throws {
        let suite = "ReceiveAndSecretUxTests.pin.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            WalletHandleManager.shared.clearPinnedReceiveAddress()
            WalletHandleManager.shared.replacePinnedReceiveAddressStorageForTesting(.standard)
            defaults.removePersistentDomain(forName: suite)
        }

        WalletHandleManager.shared.replacePinnedReceiveAddressStorageForTesting(defaults)
        WalletHandleManager.shared.clearPinnedReceiveAddress()
        WalletHandleManager.shared.pinReceiveAddress(freshAddress)

        XCTAssertEqual(
            WalletHandleManager.shared.currentReceiveAddress(primary: previousAddress),
            freshAddress
        )
        XCTAssertEqual(PinnedReceiveAddressStore.load(defaults: defaults), freshAddress)

        // Kill the process: in-memory pin is gone, durable storage remains.
        WalletHandleManager.shared.discardInMemoryPinnedReceiveAddressForTesting()
        XCTAssertEqual(
            WalletHandleManager.shared.currentReceiveAddress(primary: previousAddress),
            freshAddress,
            "Relaunch must restore the generated receive address over primaryDepositAddress"
        )
        XCTAssertEqual(
            ReceiveAddressResolution.current(
                pinned: WalletHandleManager.shared.pinnedReceiveAddress(),
                primary: previousAddress
            ),
            freshAddress
        )
    }

    func testClearedPinnedReceiveAddressDoesNotReturnAfterRelaunch() throws {
        let suite = "ReceiveAndSecretUxTests.pinClear.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            WalletHandleManager.shared.clearPinnedReceiveAddress()
            WalletHandleManager.shared.replacePinnedReceiveAddressStorageForTesting(.standard)
            defaults.removePersistentDomain(forName: suite)
        }

        WalletHandleManager.shared.replacePinnedReceiveAddressStorageForTesting(defaults)
        WalletHandleManager.shared.pinReceiveAddress(freshAddress)
        WalletHandleManager.shared.clearPinnedReceiveAddress()
        WalletHandleManager.shared.discardInMemoryPinnedReceiveAddressForTesting()

        XCTAssertNil(PinnedReceiveAddressStore.load(defaults: defaults))
        XCTAssertEqual(
            WalletHandleManager.shared.currentReceiveAddress(primary: previousAddress),
            previousAddress
        )
    }

    func testShowQrDuringGenerationKeepsReceiveOpenUntilPinLands() async {
        let gate = GenerationGate()
        var initial = HomeTestSupport.makeState()
        initial.$walletInfo.withLock {
            $0.receiveAddress = DarkfiAddress(stringEncoded: previousAddress)
        }
        initial.chat.receiveAddress = previousAddress
        initial.transfer.destination = .receive(
            .init(receiveAddress: DarkfiAddress(stringEncoded: previousAddress))
        )
        let store = TestStore(initialState: initial, reducer: Home.init) {
            HomeTestSupport.configureDependencies(&$0)
            $0.sdkSynchronizer.generateNewAddress = {
                await gate.waitUntilReleased()
                return self.freshAddress
            }
            $0.sdkSynchronizer.getAddress = {
                DarkfiAddress(stringEncoded: self.freshAddress)
            }
        }
        store.exhaustivity = .off

        await store.send(.transfer(.destination(.presented(.receive(.generateNewAddressTapped)))))
        await gate.waitUntilStarted()
        await store.send(.transfer(.destination(.presented(.receive(.showQrCodeTapped)))))

        XCTAssertNotNil(
            store.state.transfer.destination?.receive,
            "Show QR must stay blocked while New Address is still deriving"
        )
        XCTAssertNil(store.state.destination?.addresses)
        XCTAssertEqual(store.state.walletInfo.receiveAddress?.stringEncoded, previousAddress)

        gate.release()
        await store.receive(\.receiveAddressGenerated)
        await store.receive(\.transfer.destination.receive.newAddressGenerated)
        await store.send(.transfer(.destination(.presented(.receive(.showQrCodeTapped)))))
        await store.receive(\.wallet.delegate.showAddresses)

        XCTAssertEqual(
            store.state.destination?.addresses?.receiveAddress?.stringEncoded,
            freshAddress,
            "Show QR after generation must open Addresses with the pinned address"
        )
        XCTAssertEqual(store.state.chat.receiveAddress, freshAddress)
    }

    func testDismissDuringGenerationAppliesPinnedAddressWhenDeriveFinishes() async {
        let gate = GenerationGate()
        var initial = HomeTestSupport.makeState()
        initial.$walletInfo.withLock {
            $0.receiveAddress = DarkfiAddress(stringEncoded: previousAddress)
        }
        initial.chat.receiveAddress = previousAddress
        initial.transfer.destination = .receive(
            .init(receiveAddress: DarkfiAddress(stringEncoded: previousAddress))
        )
        let store = TestStore(initialState: initial, reducer: Home.init) {
            HomeTestSupport.configureDependencies(&$0)
            $0.sdkSynchronizer.generateNewAddress = {
                await gate.waitUntilReleased()
                return self.freshAddress
            }
            $0.sdkSynchronizer.getAddress = {
                DarkfiAddress(stringEncoded: self.previousAddress)
            }
        }
        store.exhaustivity = .off

        await store.send(.transfer(.destination(.presented(.receive(.generateNewAddressTapped)))))
        await gate.waitUntilStarted()
        await store.send(.transfer(.destination(.dismiss)))

        XCTAssertNil(store.state.transfer.destination)
        XCTAssertEqual(
            store.state.walletInfo.receiveAddress?.stringEncoded,
            previousAddress,
            "Dismiss during generation must not advertise the new address before the pin lands"
        )

        gate.release()
        await store.receive(\.receiveAddressGenerated)
        await store.receive(\.receiveAddressLoaded)

        XCTAssertEqual(
            store.state.walletInfo.receiveAddress?.stringEncoded,
            freshAddress,
            "Home must adopt the generated address even when Receive was dismissed mid-derive"
        )
        XCTAssertEqual(store.state.chat.receiveAddress, freshAddress)
    }

    func testInitialReceiveAddressStillLoadsWhenMissing() async {
        let store = TestStore(initialState: HomeTestSupport.makeState(), reducer: Home.init) {
            HomeTestSupport.configureDependencies(&$0)
        }
        store.exhaustivity = .off

        await store.send(.receiveAddressLoaded(DarkfiAddress(stringEncoded: previousAddress)))
        XCTAssertEqual(store.state.walletInfo.receiveAddress?.stringEncoded, previousAddress)
        XCTAssertEqual(store.state.chat.receiveAddress, previousAddress)
    }

    func testAddContactSheetMasksDmSecretByDefault() {
        var dialog = ChatSettings.AddContactDialog.State()
        dialog.mySecretKey = maskedSecret
        let store = Store(initialState: dialog) {
            ChatSettings.AddContactDialog()
        }
        let host = ReceiveViewTestHarness.host(ChatSettingsAddContactSheet(store: store))
        let fields = textFields(in: host.view)

        XCTAssertFalse(fields.isEmpty, "Add-contact sheet should expose text fields")
        XCTAssertTrue(
            fields.contains(where: \.isSecureTextEntry),
            "DM secret must use a secure field by default"
        )
        for field in fields where field.text == maskedSecret {
            XCTAssertTrue(
                field.isSecureTextEntry,
                "DM secret must not appear in a cleartext field"
            )
        }
        let hasIdentifier =
            host.view.findReceiveSubview(accessibilityIdentifier: "nighthawk.chatSettings.myDmSecret") != nil
            || fields.contains(where: { $0.isSecureTextEntry && $0.text == maskedSecret })
        XCTAssertTrue(hasIdentifier, "DM secret SecureField should be present and masked")
        let revealLabel = host.view.receiveAccessibilityLabel(
            identifier: "nighthawk.chatSettings.revealDmSecret"
        )
        XCTAssertEqual(revealLabel, L10n.Nighthawk.SettingsTab.ChatSettings.revealDmSecret)
        XCTAssertFalse(revealLabel?.isEmpty ?? true)
    }

    func testHdLookaheadCapsDerivationAtFiveExtraAddresses() {
        let primary = previousAddress
        XCTAssertEqual(HdReceiveLookahead.window, 5)
        XCTAssertTrue(
            HdReceiveLookahead.canDeriveNewAddress(listed: [primary], primary: primary)
        )

        var listed = [primary]
        for index in 1...4 {
            listed.append("darkfi1hd_extra_\(index)")
            XCTAssertTrue(
                HdReceiveLookahead.canDeriveNewAddress(listed: listed, primary: primary),
                "HD extra \(index) is still inside the restore lookahead window"
            )
        }

        listed.append("darkfi1hd_extra_5")
        XCTAssertEqual(
            HdReceiveLookahead.extraHdAddresses(listed: listed, primary: primary).count,
            5
        )
        XCTAssertFalse(
            HdReceiveLookahead.canDeriveNewAddress(listed: listed, primary: primary),
            "A sixth extra HD address would sit past HD_LOOKAHEAD and be unrecoverable"
        )

        listed.append("darkfi1hd_extra_6")
        XCTAssertFalse(
            HdReceiveLookahead.canDeriveNewAddress(listed: listed, primary: primary)
        )
        let reused = HdReceiveLookahead.reuseAddress(
            listed: listed,
            primary: primary,
            current: "darkfi1hd_extra_5"
        )
        XCTAssertEqual(reused, "darkfi1hd_extra_1")
        XCTAssertNotEqual(reused, "darkfi1hd_extra_6")
        XCTAssertTrue(
            HdReceiveLookahead.extraHdAddresses(listed: listed, primary: primary)
                .prefix(HdReceiveLookahead.window)
                .contains(reused ?? "")
        )
    }

    func testHdLookaheadReuseWrapsInsideTheFiveAddressWindow() {
        let primary = previousAddress
        let extras = (1...5).map { "darkfi1hd_extra_\($0)" }
        let listed = [primary] + extras

        XCTAssertEqual(
            HdReceiveLookahead.reuseAddress(
                listed: listed,
                primary: primary,
                current: extras[0]
            ),
            extras[1]
        )
        XCTAssertEqual(
            HdReceiveLookahead.reuseAddress(
                listed: listed,
                primary: primary,
                current: extras[4]
            ),
            extras[0]
        )
        XCTAssertEqual(
            HdReceiveLookahead.reuseAddress(
                listed: listed,
                primary: primary,
                current: primary
            ),
            extras[0]
        )
    }

    func testHomeReusesLookaheadAddressInsteadOfDerivingPastWindow() async {
        let extras = (1...5).map { "darkfi1hd_extra_\($0)" }
        let listed = [previousAddress] + extras
        let probe = LookaheadProbe()
        var initial = HomeTestSupport.makeState()
        initial.$walletInfo.withLock {
            $0.receiveAddress = DarkfiAddress(stringEncoded: extras[4])
        }
        initial.chat.receiveAddress = extras[4]
        initial.transfer.destination = .receive(
            .init(receiveAddress: DarkfiAddress(stringEncoded: extras[4]))
        )
        let store = TestStore(initialState: initial, reducer: Home.init) {
            HomeTestSupport.configureDependencies(&$0)
            $0.sdkSynchronizer.listAddresses = { listed }
            $0.sdkSynchronizer.generateNewAddress = {
                probe.deriveCount += 1
                return "darkfi1hd_extra_6"
            }
            $0.sdkSynchronizer.pinReceiveAddress = { probe.pinned = $0 }
        }
        store.exhaustivity = .off

        await store.send(.transfer(.destination(.presented(.receive(.generateNewAddressTapped)))))
        await store.receive(\.transfer.destination.receive.newAddressGenerated)
        await store.receive(\.transfer.destination.receive.showLookaheadLimit)

        XCTAssertEqual(probe.deriveCount, 0, "Must not derive HD index 6 past HD_LOOKAHEAD")
        XCTAssertEqual(probe.pinned, extras[0])
        XCTAssertEqual(store.state.walletInfo.receiveAddress?.stringEncoded, extras[0])
        XCTAssertEqual(store.state.chat.receiveAddress, extras[0])
        XCTAssertEqual(
            store.state.transfer.destination?.receive?.toast,
            .lookaheadLimitReached
        )
    }

    func testShowLookaheadLimitSurfacesRestoreWarning() async {
        let store = TestStore(
            initialState: Receive.State(
                receiveAddress: DarkfiAddress(stringEncoded: previousAddress)
            ),
            reducer: Receive.init
        )

        await store.send(.showLookaheadLimit) {
            $0.toast = .lookaheadLimitReached
        }
    }

    func testSeedConfirmationStaysOnScreenWithoutScrolling() {
        let phrase = RecoveryPhrase.testPhrase.joined(separator: " ")
        var storage = WalletStorageClient.noOp
        storage.exportWallet = {
            StoredWallet(
                language: .english,
                seedPhrase: SeedPhrase(phrase),
                version: 1,
                birthday: Birthday(42)
            )
        }
        var mnemonicClient = MnemonicClient.mock
        mnemonicClient.asWords = { $0.components(separatedBy: " ") }

        let store = Store(initialState: RecoveryPhraseDisplay.State(flow: .onboarding)) {
            RecoveryPhraseDisplay()
        } withDependencies: {
            $0.walletStorage = storage
            $0.mnemonic = mnemonicClient
            $0.userStoredPreferences = .liveValue
        }

        let size = CGSize(width: 393, height: 568)
        let host = ReceiveViewTestHarness.host(
            RecoveryPhraseDisplayView(store: store),
            size: size
        )
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))

        let continueFrame = host.view.frameOfReceiveAccessibilityElement(
            identifier: "nighthawk.recoveryPhrase.continue"
        )
        let confirmFrame = host.view.frameOfReceiveAccessibilityElement(
            identifier: "nighthawk.recoveryPhrase.confirmSaved"
        )
        XCTAssertNotNil(continueFrame, "Continue must be reachable on the seed screen")
        XCTAssertNotNil(confirmFrame, "Seed confirmation checkbox must be reachable")

        if let continueFrame {
            XCTAssertGreaterThan(continueFrame.height, 0)
            XCTAssertTrue(
                host.view.bounds.intersects(continueFrame),
                "Continue must sit on screen without a hidden scroll"
            )
            XCTAssertLessThanOrEqual(continueFrame.maxY, host.view.bounds.maxY + 1)
        }
        if let confirmFrame {
            XCTAssertTrue(
                host.view.bounds.intersects(confirmFrame),
                "Seed confirmation checkbox must sit on screen without a hidden scroll"
            )
        }
    }

    func testWalletHistoryRemainsReachableWhenThereAreNoEvents() {
        var walletState = Wallet.State()
        walletState.isFirstSync = false
        walletState.$walletInfo.withLock { info in
            info.walletEvents = []
            info.synchronizerStatusSnapshot = SyncStatusSnapshot(.upToDate)
        }
        let store = Store(initialState: walletState) {
            Wallet()
        } withDependencies: {
            HomeTestSupport.configureDependencies(&$0)
        }

        let host = withDependencies {
            HomeTestSupport.configureDependencies(&$0)
        } operation: {
            ReceiveViewTestHarness.host(WalletView(store: store))
        }

        XCTAssertNotNil(
            host.view.findReceiveSubview(
                accessibilityIdentifier: "nighthawk.wallet.viewTransactionHistory"
            ),
            "Transaction history must stay reachable when the wallet has no events"
        )
        XCTAssertNotNil(
            host.view.findReceiveSubview(accessibilityIdentifier: "nighthawk.wallet.historyEmpty"),
            "Empty wallet history must show a localized empty state"
        )
        let emptyLabel = host.view.receiveAccessibilityLabel(
            identifier: "nighthawk.wallet.historyEmpty"
        )
        XCTAssertEqual(emptyLabel, L10n.Nighthawk.WalletTab.noTransactions)
        XCTAssertFalse(emptyLabel?.isEmpty ?? true)
    }

    func testTransactionHistoryShowsEmptyStateWhenThereAreNoEvents() {
        let store = Store(
            initialState: TransactionHistory.State(latestFiatPrice: nil, initialEvents: [])
        ) {
            TransactionHistory()
        } withDependencies: {
            HomeTestSupport.configureDependencies(&$0)
        }

        let host = withDependencies {
            HomeTestSupport.configureDependencies(&$0)
        } operation: {
            ReceiveViewTestHarness.host(TransactionHistoryView(store: store))
        }

        XCTAssertNotNil(
            host.view.findReceiveSubview(accessibilityIdentifier: "nighthawk.transactionHistory.empty"),
            "Transaction history must show a localized empty state"
        )
        let emptyLabel = host.view.receiveAccessibilityLabel(
            identifier: "nighthawk.transactionHistory.empty"
        )
        XCTAssertEqual(emptyLabel, L10n.Nighthawk.TransactionHistory.empty)
        XCTAssertFalse(emptyLabel?.isEmpty ?? true)
    }

    private func textFields(in view: UIView) -> [UITextField] {
        var fields: [UITextField] = []
        if let field = view as? UITextField {
            fields.append(field)
        }
        for subview in view.subviews {
            fields.append(contentsOf: textFields(in: subview))
        }
        return fields
    }
}

/// Parent stand-in for Home: Receive asks for a new address, the host derives it.
@Reducer
private struct ReceiveScreenHost {
    @ObservableState
    struct State: Equatable {
        var receive: Receive.State
    }

    enum Action {
        case receive(Receive.Action)
    }

    @Dependency(\.sdkSynchronizer) var sdkSynchronizer

    var body: some ReducerOf<Self> {
        Scope(state: \.receive, action: \.receive) {
            Receive()
        }
        Reduce { _, action in
            guard case .receive(.delegate(.generateNewAddress)) = action else {
                return .none
            }
            return .run { send in
                let address = try await self.sdkSynchronizer.generateNewAddress()
                await send(.receive(.newAddressGenerated(address)))
            }
        }
    }
}

/// Records whether New Address derived a fresh HD index or reused a lookahead address.
private final class LookaheadProbe: @unchecked Sendable {
    var deriveCount = 0
    var pinned: String?
}

/// Holds `generateNewAddress` until the test has tapped Show QR or dismissed Receive.
private final class GenerationGate: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Never>?
    private var started = false
    private var released = false

    func waitUntilReleased() async {
        await withCheckedContinuation { continuation in
            lock.lock()
            started = true
            if released {
                lock.unlock()
                continuation.resume()
                return
            }
            self.continuation = continuation
            lock.unlock()
        }
    }

    func waitUntilStarted() async {
        for _ in 0..<200 {
            lock.lock()
            let isStarted = started
            lock.unlock()
            if isStarted { return }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    func release() {
        lock.lock()
        released = true
        let continuation = self.continuation
        self.continuation = nil
        lock.unlock()
        continuation?.resume()
    }
}
