//
//  HomeTests.swift
//  stealthTests
//
//  Reducer tests for Home tab selection and initial state.
//

import Combine
import ComposableArchitecture
import DarkfiCore
import Models
@testable import Pasteboard
import Utils
import XCTest
@testable import Home
@testable import SDKSynchronizer

@MainActor
final class HomeTests: XCTestCase {
    override func invokeTest() {
        withDependencies {
            HomeTestSupport.configureDependencies(&$0)
        } operation: {
            super.invokeTest()
        }
    }

    func testInitialSelectedTab_IsChat() {
        withDependencies {
            HomeTestSupport.configureDependencies(&$0)
        } operation: {
            let state = Home.State(receiveAddress: nil)
            XCTAssertEqual(state.selectedTab, .chat)
        }
    }

    func testInitialSelectedTab_IsWalletWhenStored() {
        withDependencies {
            HomeTestSupport.configureDependencies(&$0)
        } operation: {
            let state = Home.State(receiveAddress: nil, selectedTab: .wallet)
            XCTAssertEqual(state.selectedTab, .wallet)
        }
    }

    func testTabSelected_UpdatesSelectedTab() async {
        let store = TestStore(
            initialState: HomeTestSupport.makeState(),
            reducer: Home.init
        ) {
            HomeTestSupport.configureDependencies(&$0)
        }
        store.exhaustivity = .off

        await store.send(.tabSelected(.dex)) { state in
            state.selectedTab = .dex
        }
        await store.send(.tabSelected(.daoHub)) { state in
            state.selectedTab = .daoHub
        }
        await store.send(.tabSelected(.chat)) { state in
            state.selectedTab = .chat
        }
        await store.send(.tabSelected(.settings)) { state in
            state.selectedTab = .settings
        }
        await store.send(.tabSelected(.wallet)) { state in
            state.selectedTab = .wallet
        }
    }

    func testViewAddressesTapped_PresentsAddressesSheet() async {
        let store = TestStore(
            initialState: HomeTestSupport.makeState(),
            reducer: Home.init
        ) {
            HomeTestSupport.configureDependencies(&$0)
        }
        store.exhaustivity = .off

        await store.send(.wallet(.delegate(.showAddresses))) {
            $0.destination = .addresses(.init(receiveAddress: nil, showCloseButton: false))
        }
    }

    func testEachFailedSendIsShownOnceInAnAlert() async {
        let seen = LockIsolated<[String]>([])
        let store = TestStore(initialState: HomeTestSupport.makeState(), reducer: Home.init) {
            HomeTestSupport.configureDependencies(&$0)
            $0.userStoredPreferences.seenFailedSends = { seen.value }
            $0.userStoredPreferences.setSeenFailedSends = { seen.setValue($0) }
        }
        store.exhaustivity = .off
        func event(_ id: String, _ status: TransactionState.Status) -> WalletEvent {
            WalletEvent(transaction: TransactionState(fee: 0, id: id, status: status, drkAmount: 0))
        }
        let events = [event("new", .failed), event("sent", .sending), event("old", .failed)]

        await store.send(.updateWalletEvents(events))
        XCTAssertEqual(store.state.failedSendInAlert, "old")
        XCTAssertNotNil(store.state.alert)
        XCTAssertEqual(seen.value, [], "not seen until it is closed")

        await store.send(.alert(.dismiss))
        XCTAssertEqual(store.state.failedSendInAlert, "new")
        await store.send(.alert(.dismiss))
        XCTAssertNil(store.state.alert)
        XCTAssertEqual(seen.value, ["old", "new"])

        await store.send(.updateWalletEvents(events))
        XCTAssertNil(store.state.alert, "told once")
    }

    func testChatOutboxStoreAndChatReducerDeliveryStateTransitions() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("HomeOutboxTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let fileURL = dir.appendingPathComponent("outbox.enc")

        let outbox1 = ChatOutboxStore(fileURL: fileURL)
        let queuedId = await outbox1.enqueue(id: "queued-123", channel: "#nighthawk", text: "offline hello")
        XCTAssertEqual(queuedId, "queued-123")
        await outbox1.updateDelivery(id: queuedId, delivery: "sending")
        let inProcess = await outbox1.loadAll()
        XCTAssertEqual(inProcess.first?.delivery, "sending")

        // Stale in-flight "sending" claims reset to "queued" on restart so they are never stranded.
        let outbox2 = ChatOutboxStore(fileURL: fileURL)
        let loaded = await outbox2.loadAll()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first?.delivery, "queued")
        await outbox2.remove(id: queuedId)
        let afterRemove = await outbox2.loadAll()
        XCTAssertTrue(afterRemove.isEmpty)

        var initialState = Chat.State()
        initialState.connectionState = .disconnected
        let channel = initialState.channels[0]
        initialState.selectedChannel = channel
        initialState.composedMessage = "queued msg"

        let chatStore = TestStore(
            initialState: initialState,
            reducer: Chat.init
        ) {
            HomeTestSupport.configureDependencies(&$0)
        }
        chatStore.exhaustivity = .off

        await chatStore.send(.sendMessage) { state in
            state.composedMessage = ""
        }
        let queuedMsg = try XCTUnwrap(chatStore.state.channelMessages[channel.name]?.last)
        XCTAssertTrue(queuedMsg.id.hasPrefix("queued-"))

        await chatStore.send(.markOutgoingSent(id: queuedMsg.id, channel: channel.name))
        let sentMsg = try XCTUnwrap(chatStore.state.channelMessages[channel.name]?.last)
        XCTAssertTrue(sentMsg.id.hasPrefix("local-"))
        XCTAssertEqual(chatStore.state.messages.last?.id, sentMsg.id)

        await chatStore.send(.markOutgoingFailed(id: sentMsg.id, channel: channel.name))
        let failedMsg = try XCTUnwrap(chatStore.state.channelMessages[channel.name]?.last)
        XCTAssertTrue(failedMsg.id.hasPrefix("failed-"))
        XCTAssertEqual(chatStore.state.messages.last?.id, failedMsg.id)

        // Retrying a failed message removes the old failed bubble in-place and resends directly
        // without clobbering the composer draft.
        await chatStore.send(.retryOutgoing(channel: channel.name, text: "queued msg"))
        let remainingFailed = (chatStore.state.channelMessages[channel.name] ?? [])
            .filter { $0.id.hasPrefix("failed-") }
        XCTAssertTrue(remainingFailed.isEmpty)
        XCTAssertEqual(chatStore.state.channelMessages[channel.name]?.count, 1)
        XCTAssertEqual(chatStore.state.composedMessage, "")

        await chatStore.send(.newDmTapped)
        XCTAssertNotNil(chatStore.state.newDmConversation)

        ChatHistoryStore.clearAll()
        await ChatOutboxStore.shared.clearAll()
    }

    /// The receipt says what was really sent. A payment in another token, or one that was closed, has none.
    func testAChatReceiptFollowsThePaymentThatWasSent() async throws {
        let paid = TransactionState(fee: 0, id: "txid_999", status: .sending, drkAmount: -300_000_000)
        func homeAfterPay() async -> TestStoreOf<Home> {
            let store = TestStore(initialState: Home.State(receiveAddress: nil), reducer: Home.init) {
                HomeTestSupport.configureDependencies(&$0)
            }
            store.exhaustivity = .off
            await store.send(.chat(.delegate(
                .payInvoice(address: "drk1dest", amount: "2.5", memo: "coffee", receiptFor: "bob")
            )))
            return store
        }

        let store = await homeAfterPay()
        await store.send(.transfer(.destination(.presented(.send(.binding(.set(\.amountToSendInput, "3")))))))
        await store.send(.transfer(.destination(.presented(.send(.sendTransactionSuccess(paid))))))
        await store.receive { action in
            guard case let .chat(.postBroadcastedReceipt(receipt, contactLabel)) = action else { return false }
            return contactLabel == "bob" && receipt.amount == "3" && receipt.memo == "coffee"
                && receipt.txId == "txid_999" && receipt.phase == .broadcasted
        }
        XCTAssertNil(store.state.chatPayment)

        let token = await homeAfterPay()
        await token.send(.transfer(.destination(.presented(.send(.tokenSelected("GOLD"))))))
        await token.send(.transfer(.destination(.presented(.send(.sendTransactionSuccess(paid))))))
        XCTAssertNil(token.state.chatPayment)
        XCTAssertTrue(token.state.chat.dmMessages.isEmpty)

        let closed = await homeAfterPay()
        XCTAssertNotNil(closed.state.chatPayment)
        await closed.send(.transfer(.destination(.presented(.send(.closeButtonTapped)))))
        XCTAssertNil(closed.state.chatPayment)
    }

    /// A rescan that fails has changed nothing: the wallet goes on, and shows its progress as before.
    func testAFailedRescanLeavesTheWalletAsItWas() async {
        for fails in [true, false] {
            let marked = LockIsolated(false)
            let store = TestStore(initialState: HomeTestSupport.makeState(), reducer: Home.init) {
                HomeTestSupport.configureDependencies(&$0)
                $0.userStoredPreferences.setIsFirstSync = { _ in marked.setValue(true) }
                $0.sdkSynchronizer.stateStream = { Empty(completeImmediately: false).eraseToAnyPublisher() }
                $0.sdkSynchronizer.rewind = {
                    fails
                        ? Fail(error: DarkfiError(message: "busy")).eraseToAnyPublisher()
                        : Just(()).setFailureType(to: Error.self).eraseToAnyPublisher()
                }
            }
            store.exhaustivity = .off
            let listening = await store.send(.listenForSynchronizerUpdates)
            await store.send(.settings(.delegate(.rescan)))
            await store.receive(\.rescanDone)
            XCTAssertEqual(marked.value, !fails)
            XCTAssertEqual(store.state.alert != nil, fails)
            if fails { XCTAssertFalse(listening.isCancelled) }
            await store.send(.cancelSynchronizerUpdates)
        }
    }

    /// Removing a contact in the chat settings deletes its messages from the phone too, and no other thread.
    func testRemovingAContactInTheChatSettingsDeletesItsMessages() async throws {
        ChatHistoryStore.clearAll()
        defer { ChatHistoryStore.clearAll() }
        let contacts = ["alice", "bob"].map {
            DmContact(id: "\($0)-id", contactLabel: $0, theirPublicB58: "peer", mySecretB58: "secret", myPublicB58: "mine")
        }
        let threads = Dictionary(uniqueKeysWithValues: contacts.map { contact in
            (contact.id, [Chat.State.Message(
                id: "\(contact.id)-1",
                sender: contact.contactLabel,
                content: "hello",
                channel: contact.contactLabel,
                timestamp: Date(timeIntervalSince1970: 1),
                isOutgoing: false,
                failedToDecrypt: false
            )])
        })
        ChatHistoryStore.save(
            channels: [:],
            dms: threads,
            readMarks: [
                "dm:alice-id": .init(id: "alice-id-1", timestamp: Date(timeIntervalSince1970: 1)),
                "dm:bob-id": .init(id: "bob-id-1", timestamp: Date(timeIntervalSince1970: 1))
            ]
        )
        ChatEncryptedFileStore.diskQueue.sync {}

        // The chat page has not read its history yet.
        var state = Home.State(receiveAddress: nil)
        state.chat.dmContacts = contacts
        state.settings.foldDetail = .chatSettings(ChatSettings.State())
        let store = TestStore(initialState: state, reducer: Home.init) {
            HomeTestSupport.configureDependencies(&$0)
        }
        store.exhaustivity = .off
        await store.send(.settings(.foldDetail(.presented(.chatSettings(.syncDmContacts(contacts))))))
        await store.send(.settings(.foldDetail(.presented(.chatSettings(.removeContact("alice-id"))))))
        await store.receive { action in
            guard case let .chat(.dmContactRemoved(id)) = action else { return false }
            return id == "alice-id"
        }

        XCTAssertEqual(store.state.chat.dmContacts.map(\.id), ["bob-id"])
        ChatEncryptedFileStore.diskQueue.sync {}
        XCTAssertEqual(Array(ChatHistoryStore.load().dms.keys), ["bob-id"])
        XCTAssertEqual(Array(ChatHistoryStore.load().readMarks.keys), ["dm:bob-id"])
    }

    func testDeviceAddressBookCaseSensitiveBase58AndContactInviteUri() {
        DeviceAddressBook.removeAll()
        NighthawkContactStore.removeAll()
        defer {
            DeviceAddressBook.removeAll()
            NighthawkContactStore.removeAll()
        }

        _ = DeviceAddressBook.upsert(label: "old", address: "Drk1abc")
        let distinct = DeviceAddressBook.upsert(label: "Ada", address: "drk1abc")
        XCTAssertEqual(distinct.count, 2)

        let replaced = DeviceAddressBook.upsert(label: "AdaNew", address: "drk1abc")
        XCTAssertEqual(replaced.count, 2)
        XCTAssertEqual(replaced.first?.label, "AdaNew")

        let key = "4wBqpZM9xaSheZzJSMawUKKwhdpChKbZ5eu5ky4Vigw"
        let uri = NighthawkContacts.contactCardUri(
            nhId: "nhid1spoof",
            dmPublicKey: key,
            nickname: "Ada"
        )
        XCTAssertEqual(uri, key)
        let parsed = NighthawkContacts.parseInvite(uri ?? "")
        XCTAssertEqual(parsed?.dmPublicKey, key)
        XCTAssertEqual(parsed?.nickname, "")
        XCTAssertNil(parsed?.nhId)
        XCTAssertNil(parsed?.walletAddress)
    }

    func testSyncStatusWaveHiddenWhenDisconnectedOrIdle() {
        // Connecting already shows the wave (startup flight), at zero progress.
        let connecting = SyncStatusView.waveProgress(for: SyncStatusSnapshot(.unprepared, ""))
        XCTAssertEqual(connecting?.progress ?? -1, 0, accuracy: 0.001)
        XCTAssertEqual(connecting?.active, true)
        XCTAssertNil(SyncStatusView.waveProgress(for: SyncStatusSnapshot(.error("offline"), "")))
        XCTAssertNil(SyncStatusView.waveProgress(for: SyncStatusSnapshot(.stopped, "")))
        XCTAssertNil(SyncStatusView.waveProgress(for: SyncStatusSnapshot(.upToDate, "")))

        let syncing = SyncStatusView.waveProgress(for: SyncStatusSnapshot(.syncing(progress: 0.4), ""))
        XCTAssertEqual(syncing?.progress ?? -1, 0.4, accuracy: 0.001)
        XCTAssertEqual(syncing?.active, true)
    }

    func testFlowStreamStartupFlightScansUntilRealProgress() {
        let tracker = FlowStreamTracker()
        func step(_ height: Int64, _ nowMs: Double) -> FlowGrid {
            tracker.ingest(
                scannedHeight: height,
                unifomr: false,
                statusMessage: "",
                nowMs: nowMs,
                startupFlight: true
            )
        }

        // Until the height moves, the grid sweeps a scan position and shows no work.
        let flights = (0...4).map { step(500, Double($0) * 1000) }
        XCTAssertEqual(flights.map(\.flight), [0, 1, 2, 3, 4])
        for grid in flights {
            for name in FlowRowName.allCases {
                XCTAssertEqual(grid.row(name).level, 0, accuracy: 0.001)
            }
        }
        XCTAssertTrue(tracker.inStartupFlight)

        // Real progress ends the scan and fills the network row.
        let burst = step(510, 5000)
        XCTAssertNil(burst.flight)
        XCTAssertFalse(tracker.inStartupFlight)
        XCTAssertGreaterThan(burst.row(.network).level, 0.9)

        // Inside the hold the wave keeps flowing at the measured rate.
        XCTAssertGreaterThan(step(510, 6000).row(.network).level, 0.9)

        // Past the hold, the network level drops but its peak stays as a tint.
        let quiet = step(510, 7000)
        XCTAssertLessThan(quiet.row(.network).level, 0.05)
        XCTAssertGreaterThan(quiet.row(.network).peak, 0.9)
    }

    func testFlowStreamWorkRowsTrailTheNetworkAndOmrNeedsUnifOMR() {
        let tracker = FlowStreamTracker()
        _ = tracker.ingest(scannedHeight: 0, unifomr: false, statusMessage: "", nowMs: 0)
        let burst = tracker.ingest(scannedHeight: 10, unifomr: false, statusMessage: "trial", nowMs: 1000)
        XCTAssertGreaterThan(burst.row(.network).level, 0.9)
        XCTAssertGreaterThan(burst.row(.decrypt).level, 0)
        XCTAssertGreaterThan(burst.row(.tree).level, 0)
        XCTAssertEqual(burst.row(.omr).level, 0, accuracy: 0.001)

        // Decryption and hashing drain a backlog, so they keep going after the download stops.
        let trailing = tracker.ingest(scannedHeight: 10, unifomr: false, statusMessage: "trial", nowMs: 3000)
        XCTAssertLessThan(trailing.row(.network).level, 0.05)
        XCTAssertGreaterThan(trailing.row(.decrypt).level, 0)
        XCTAssertGreaterThan(trailing.row(.tree).level, 0)
        XCTAssertEqual(trailing.row(.omr).level, 0, accuracy: 0.001)

        let omrTracker = FlowStreamTracker()
        _ = omrTracker.ingest(scannedHeight: 0, unifomr: true, statusMessage: "UnifOMR 2/2", nowMs: 0)
        let omr = omrTracker.ingest(
            scannedHeight: 4,
            unifomr: true,
            statusMessage: "UnifOMR 2/2 digest",
            nowMs: 1000
        )
        XCTAssertGreaterThan(omr.row(.omr).level, 0.9)
        XCTAssertEqual(
            FlowStreamTracker.omrWeight(unifomr: false, statusMessage: "UnifOMR"),
            0,
            accuracy: 0.001
        )
        XCTAssertGreaterThan(
            FlowStreamTracker.omrWeight(unifomr: true, statusMessage: "UnifOMR 2/2 digest"),
            FlowStreamTracker.omrWeight(unifomr: true, statusMessage: "scanning")
        )
        XCTAssertGreaterThan(
            FlowStreamTracker.omrWeight(unifomr: true, statusMessage: "compact PIR query"),
            FlowStreamTracker.omrWeight(unifomr: true, statusMessage: "scanning")
        )
        XCTAssertGreaterThan(
            FlowStreamTracker.omrWeight(unifomr: true, statusMessage: "uploading session key"),
            FlowStreamTracker.omrWeight(unifomr: true, statusMessage: "scanning")
        )
    }

    func testFlowStreamFlowsDuringTheHoldThenPauses() {
        let tracker = FlowStreamTracker()
        func step(_ height: Int64, _ nowMs: Double) {
            _ = tracker.ingest(scannedHeight: height, unifomr: false, statusMessage: "", nowMs: nowMs)
        }
        step(0, 0)
        step(4, 1000)
        var t = 1000.0
        for _ in 0..<5 {
            t += FlowStreamTracker.columnMs
            let before = tracker.advances
            step(4, t)
            XCTAssertEqual(tracker.advances, before + 1, "every column in the hold flows")
        }
        XCTAssertEqual(tracker.recentRates().network, 4 * 768, accuracy: 1)
        while true {
            t += FlowStreamTracker.columnMs
            let before = tracker.advances
            step(4, t)
            if tracker.advances == before { break }
        }
        let paused = tracker.advances
        for _ in 0..<10 {
            t += FlowStreamTracker.columnMs
            step(4, t)
        }
        XCTAssertEqual(tracker.advances, paused, "idle samples add no columns")
        t += FlowStreamTracker.columnMs
        step(8, t)
        XCTAssertEqual(tracker.advances, paused + 1)
        let expected = 4 * 768 / ((t - 1000) / 1000)
        XCTAssertEqual(tracker.recentRates().network, expected / Double(FlowStreamTracker.peakHold), accuracy: 1)
    }

    func testDeriveSyncStatusMapsRustStatesCorrectly() {
        func makeLight(
            status: String,
            tip: Int64 = 100,
            scanned: Int64 = 100,
            mismatch: Bool = false,
            fallbackReason: SyncFallbackReason = .none,
            omrOverflowHeight: UInt32? = nil,
            clueKeyStatus: ClueKeyStatus = .unknown
        ) -> DrkLightSyncState {
            DrkLightSyncState(
                status: status,
                syncType: "Trial decryption",
                statusMessage: status,
                syncTypeMessage: "",
                scannedHeight: scanned,
                chainTip: tip,
                omrAvailable: false,
                syncMethod: .trialDecrypt,
                fallbackReason: fallbackReason,
                fallbackUserMessage: "",
                omrOverflowHeight: omrOverflowHeight,
                clueKeyStatus: clueKeyStatus,
                protoVersionMismatch: mismatch
            )
        }

        XCTAssertEqual(
            WalletHandleManager.deriveSyncStatus(light: makeLight(status: "Connecting"), fallback: .unprepared),
            .syncing(progress: 0.05)
        )
        XCTAssertEqual(
            WalletHandleManager.deriveSyncStatus(
                light: makeLight(status: "Syncing", tip: 100, scanned: 50),
                fallback: .unprepared
            ),
            .syncing(progress: 0.5)
        )
        XCTAssertEqual(
            WalletHandleManager.deriveSyncStatus(
                light: makeLight(status: "Scanning", tip: 100, scanned: 50),
                fallback: .unprepared
            ),
            .syncing(progress: 0.5)
        )
        XCTAssertEqual(
            WalletHandleManager.deriveSyncStatus(light: makeLight(status: "Retrying"), fallback: .unprepared),
            .syncing(progress: 0.05)
        )
        XCTAssertEqual(
            WalletHandleManager.deriveSyncStatus(light: makeLight(status: "Disconnected"), fallback: .upToDate),
            .unprepared
        )
        XCTAssertEqual(
            WalletHandleManager.deriveSyncStatus(light: makeLight(status: "Synced"), fallback: .unprepared),
            .upToDate
        )
        XCTAssertEqual(
            WalletHandleManager.deriveSyncStatus(
                light: makeLight(status: "Error", fallbackReason: .omrWindowOverflow, omrOverflowHeight: 0),
                fallback: .upToDate
            ),
            .error("Error")
        )
        XCTAssertEqual(
            WalletHandleManager.deriveSyncStatus(
                light: makeLight(status: "Synced", mismatch: true),
                fallback: .upToDate
            ),
            .error("Synced")
        )
    }

    func testWalletAutoRetryTriggersOnAppearOnlyWhenDisconnected() async {
        var disconnectedState = Wallet.State()
        disconnectedState.$walletInfo.withLock { info in
            info.synchronizerState = SynchronizerState(syncStatus: .unprepared, lightwalletdConnected: false)
            info.synchronizerStatusSnapshot = SyncStatusSnapshot.snapshotFor(state: info.synchronizerState)
        }
        let storeDisconnected = TestStore(initialState: disconnectedState, reducer: Wallet.init) {
            HomeTestSupport.configureDependencies(&$0)
        }
        storeDisconnected.exhaustivity = .off
        await storeDisconnected.send(.refreshPreferences)
        await storeDisconnected.receive(.delegate(.retryConnectionIfDisconnected))

        var connectedState = Wallet.State()
        connectedState.$walletInfo.withLock { info in
            info.synchronizerState = SynchronizerState(syncStatus: .upToDate, lightwalletdConnected: true)
            info.synchronizerStatusSnapshot = SyncStatusSnapshot.snapshotFor(state: info.synchronizerState)
        }
        let storeConnected = TestStore(initialState: connectedState, reducer: Wallet.init) {
            HomeTestSupport.configureDependencies(&$0)
        }
        storeConnected.exhaustivity = .off
        await storeConnected.send(.refreshPreferences)
        await storeConnected.finish()
    }

    func testWalletSyncPrivacyPurgesLegacyStrictOmrKeyWithoutMigration() throws {
        let suiteName = "test.unifomr.v4.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set(true, forKey: "nighthawk.strictOmrOnly")
        XCTAssertFalse(WalletSyncPrivacy.unifOmrV4Enabled(defaults: defaults))
        XCTAssertNil(defaults.object(forKey: "nighthawk.strictOmrOnly"))

        WalletSyncPrivacy.setUnifomrV4Enabled(true, defaults: defaults)
        XCTAssertTrue(WalletSyncPrivacy.unifOmrV4Enabled(defaults: defaults))
        XCTAssertEqual(defaults.bool(forKey: WalletSyncPrivacy.unifOmrV4Key), true)
    }

    func testOverflowAtBlockZeroHaltsWithoutAutoRetryAndSwitchCallsCore() async {
        let setEnabledCalls = LockIsolated<[Bool]>([])
        var haltedState = Wallet.State()
        haltedState.$walletInfo.withLock { info in
            info.synchronizerState = SynchronizerState(
                syncStatus: .error("Paused"),
                activeSyncMethod: .unifOmr,
                fallbackReason: "omrWindowOverflow",
                scannedHeight: 42,
                omrOverflowHeight: 0,
                clueKeyStatus: .directoryFull
            )
            info.synchronizerStatusSnapshot = SyncStatusSnapshot.snapshotFor(state: info.synchronizerState)
        }
        XCTAssertTrue(haltedState.walletInfo.synchronizerState.isOmrWindowOverflow)
        XCTAssertTrue(haltedState.walletInfo.synchronizerState.isOmrHalted)
        XCTAssertEqual(haltedState.walletInfo.synchronizerState.overflowDisplayHeight, 0)
        XCTAssertFalse(haltedState.isDisconnectedForAutoRetry)

        let store = TestStore(initialState: haltedState, reducer: Wallet.init) {
            HomeTestSupport.configureDependencies(&$0)
            $0.sdkSynchronizer.setUnifomrV4Enabled = { enabled in
                setEnabledCalls.withValue { $0.append(enabled) }
            }
            $0.pasteboard = PasteboardClient(
                setString: { _ in
                    XCTFail("notice transaction IDs must never be copied")
                },
                getString: { nil }
            )
        }
        store.exhaustivity = .off
        await store.send(.switchToTrialDecryptionTapped)
        await store.send(.copyTransactionId("notice:\(String(repeating: "a", count: 64))"))
        await store.finish()
        XCTAssertEqual(setEnabledCalls.value, [false])
    }

    func testOmr4ContactPaymentSendsNoticeInsteadOfLegacyReceipt() async {
        let bob = DmContact(
            id: "bob-id",
            contactLabel: "bob",
            theirPublicB58: "peer",
            mySecretB58: "secret",
            myPublicB58: "mine",
            pqPublicB64: "pq",
            nhId: "nhid1bob",
            dmEpoch: 1,
            capabilities: ["dm", "dr", "pq", "omr4"],
            signatureVerified: true
        )
        let paid = TransactionState(fee: 0, id: "txid_omr4", status: .sending, drkAmount: -300_000_000)
        var state = Home.State(receiveAddress: nil)
        state.chat.dmContacts = [bob]
        let store = TestStore(initialState: state, reducer: Home.init) {
            HomeTestSupport.configureDependencies(&$0)
            $0.sdkSynchronizer.sendPaymentNotice = { _, _ in }
        }
        store.exhaustivity = .off
        await store.send(.chat(.delegate(
            .payInvoice(address: "drk1dest", amount: "2.5", memo: "coffee", receiptFor: "bob")
        )))
        await store.send(.transfer(.destination(.presented(.send(.binding(.set(\.amountToSendInput, "3")))))))
        await store.send(.transfer(.destination(.presented(.send(.sendTransactionSuccess(paid))))))
        await store.receive(.chat(.sendPaymentNotice(contactLabel: "bob", txHash: "txid_omr4")))
        XCTAssertNil(store.state.chatPayment)
    }
}
