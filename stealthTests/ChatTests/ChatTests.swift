//
//  ChatTests.swift
//  stealthTests
//
//  Tests for Chat reducer — connection states, message sending, channel selection.
//

import Combine
import ComposableArchitecture
import DarkfiCore
import Generated
import Models
import SDKSynchronizer
import Security
import Utils
import WalletStorage
import XCTest
@testable import Home
@testable import stealth_testnet

@MainActor
class ChatTests: XCTestCase {
    // MARK: - Connection State Tests
    
    func testInitialState_IsDisconnected() async throws {
        let store = TestStore(
            initialState: Chat.State(),
            reducer: Chat.init
        )
        
        XCTAssertEqual(store.state.connectionState, .disconnected)
        XCTAssertEqual(store.state.embeddedNodeStatus, .notUsed)
        XCTAssertFalse(store.state.connectionState.isConnected)
        XCTAssertNil(store.state.diagnosticDetail)
    }
    
    func testConnectionStateError_SetsDiagnosticDetail() async throws {
        let store = TestStore(
            initialState: Chat.State(),
            reducer: Chat.init
        )
        
        await store.send(.connectionStateChanged(.error)) { state in
            state.connectionState = .error
            state.diagnosticDetail = "Chat could not connect. Check your network, then tap Retry."
        }
    }

    func testConnectionStateError_PreservesSpecificDiagnostic() async throws {
        let store = TestStore(
            initialState: Chat.State(),
            reducer: Chat.init
        )

        await store.send(.ircBridgeError("socks timeout")) { state in
            state.diagnosticDetail = "socks timeout"
        }
        await store.send(.connectionStateChanged(.error)) { state in
            state.connectionState = .error
        }
    }

    func testDmBack_ClearsSelectedContact() async throws {
        var initialState = Chat.State()
        let contact = DmContact(
            id: "c1",
            contactLabel: "alice",
            theirPublicB58: "peer",
            mySecretB58: "secret",
            myPublicB58: "mine"
        )
        initialState.selectedDmContact = contact
        initialState.messages = [
            .init(sender: "alice", content: "hi", isOutgoing: false)
        ]
        let store = TestStore(
            initialState: initialState,
            reducer: Chat.init
        )
        await store.send(.dmBackTapped) { state in
            state.selectedDmContact = nil
            state.messages = []
        }
    }
    
    func testConnectionStateConnected_ClearsDiagnosticDetail() async throws {
        var initialState = Chat.State()
        initialState.diagnosticDetail = "Some old error"
        
        let store = TestStore(
            initialState: initialState,
            reducer: Chat.init
        )
        
        await store.send(.connectionStateChanged(.connectedDirect)) { state in
            state.connectionState = .connectedDirect
            state.diagnosticDetail = nil
            state.selectedChannel = state.channels.first
        }
        // Connecting starts the outbox resend loop, which runs until it is cancelled.
        await store.skipInFlightEffects()
    }
    
    func testConnectionState_IsConnectedProperty() {
        XCTAssertTrue(Chat.State.ConnectionState.connectedDirect.isConnected)
        XCTAssertTrue(Chat.State.ConnectionState.connectedViaTor.isConnected)
        XCTAssertTrue(Chat.State.ConnectionState.connectedViaNym.isConnected)
        XCTAssertFalse(Chat.State.ConnectionState.disconnected.isConnected)
        XCTAssertFalse(Chat.State.ConnectionState.connecting.isConnected)
        XCTAssertFalse(Chat.State.ConnectionState.error.isConnected)
        XCTAssertFalse(Chat.State.ConnectionState.degraded.isConnected)
    }
    
    func testConnectionState_Labels() {
        XCTAssertEqual(Chat.State.ConnectionState.disconnected.label, "Offline")
        XCTAssertEqual(Chat.State.ConnectionState.connecting.label, "Connecting…")
        XCTAssertEqual(Chat.State.ConnectionState.startingDaemon.label, "Starting chat…")
        XCTAssertEqual(Chat.State.ConnectionState.waitingForDagSync.label, "Syncing messages…")
        XCTAssertEqual(Chat.State.ConnectionState.connectedDirect.label, "Connected (direct)")
        XCTAssertEqual(Chat.State.ConnectionState.connectedViaTor.label, "Connected (Tor)")
        XCTAssertEqual(Chat.State.ConnectionState.connectedViaNym.label, "Connected (Nym)")
        XCTAssertEqual(Chat.State.ConnectionState.degraded.label, "Degraded")
        XCTAssertEqual(Chat.State.ConnectionState.error.label, "Not connected")
    }
    
    func testEmbeddedNodeStatus_Labels() {
        XCTAssertEqual(Chat.State.EmbeddedNodeStatus.notUsed.label, "Offline")
        XCTAssertEqual(Chat.State.EmbeddedNodeStatus.starting.label, "Starting chat…")
        XCTAssertEqual(Chat.State.EmbeddedNodeStatus.waitingForPeers.label, "Looking for peers…")
        XCTAssertEqual(Chat.State.EmbeddedNodeStatus.syncingDag.label, "Syncing messages…")
        XCTAssertEqual(Chat.State.EmbeddedNodeStatus.ready.label, "Ready")
        XCTAssertEqual(Chat.State.EmbeddedNodeStatus.failed.label, "Failed")
    }
    
    func testEmbeddedNodeStatusChanged() async throws {
        let store = TestStore(
            initialState: Chat.State(),
            reducer: Chat.init
        )
        
        await store.send(.embeddedNodeStatusChanged(.starting)) { state in
            state.embeddedNodeStatus = .starting
        }
        
        await store.send(.embeddedNodeStatusChanged(.ready)) { state in
            state.embeddedNodeStatus = .ready
        }
    }
    
    // MARK: - Channel Selection Tests
    
    func testChannelSelected_ClearsMessages() async throws {
        var initialState = Chat.State()
        initialState.connectionState = .connectedDirect
        initialState.selectedChannel = initialState.channels.first
        initialState.messages = [
            .init(sender: "alice", content: "hello", isOutgoing: false)
        ]
        
        let secondChannel = initialState.channels[1]
        
        let store = TestStore(
            initialState: initialState,
            reducer: Chat.init
        )
        
        await store.send(.channelSelected(secondChannel)) { state in
            state.selectedChannel = secondChannel
            state.messages = []
        }
    }

    func testChannelSwitch_RestoresComposerDraft() async throws {
        var initialState = Chat.State()
        let first = initialState.channels[0]
        let second = initialState.channels[1]
        initialState.selectedChannel = first
        initialState.composedMessage = "for-first"

        let store = TestStore(
            initialState: initialState,
            reducer: Chat.init
        )

        await store.send(.channelSelected(second)) { state in
            state.composerDrafts["ch:\(first.id)"] = "for-first"
            state.selectedChannel = second
            state.composedMessage = ""
        }

        await store.send(.channelSelected(first)) { state in
            state.selectedChannel = first
            state.composedMessage = "for-first"
        }
    }
    
    // MARK: - Message Tests
    
    func testSendHelp_AppendsSystemMessageWithoutNetwork() async throws {
        var initialState = Chat.State()
        initialState.connectionState = .connectedDirect
        initialState.selectedChannel = initialState.channels.first
        initialState.composedMessage = "/help"

        let store = TestStore(
            initialState: initialState,
            reducer: Chat.init
        )
        store.exhaustivity = .off

        await store.send(.sendMessage) { state in
            state.composedMessage = ""
        }
        XCTAssertEqual(store.state.messages.count, 1)
        XCTAssertEqual(store.state.messages.first?.sender, "System")
        XCTAssertTrue(store.state.messages.first?.content.contains("/nick") ?? false)
    }
    
    func testSlashMsgAndSlashMe_AreShownAndWaitForTheConnection() async throws {
        await ChatOutboxStore.shared.clearAll()
        var state = Chat.State()
        state.nickname = "me"
        let channel = try XCTUnwrap(state.channels.first)
        state.selectedChannel = channel
        state.dmContacts = [
            DmContact(id: "alice-id", contactLabel: "Alice", theirPublicB58: "peer", mySecretB58: "secret", myPublicB58: "mine")
        ]
        let store = TestStore(initialState: state, reducer: Chat.init)
        store.exhaustivity = .off

        await store.send(.binding(.set(\.composedMessage, "/msg alice /clear is just text")))
        await store.send(.sendMessage)
        await store.send(.binding(.set(\.composedMessage, "/me waves")))
        await store.send(.sendMessage)
        await store.finish()

        let direct = try XCTUnwrap(store.state.dmMessages["alice-id"]?.last)
        XCTAssertEqual(direct.content, "/clear is just text")
        XCTAssertTrue(direct.isOutgoing)
        let action = try XCTUnwrap(store.state.channelMessages[channel.name]?.last)
        XCTAssertEqual(action.content, "* me waves")
        let queued = await ChatOutboxStore.shared.loadAll()
        XCTAssertEqual(queued.map(\.channel), ["Alice", channel.name])
        XCTAssertEqual(queued.map(\.text), ["/clear is just text", "* me waves"])
        await ChatOutboxStore.shared.clearAll()
    }

    func testSlashMsg_FindsAContactWhoseNameHasSpaces() {
        for (arg, target, text) in [
            ("Friend B via msg", "Friend B", "via msg"),
            ("\"Friend B\" via msg", "Friend B", "via msg"),
            ("friend b\nvia msg", "friend b", "via msg"),
            ("Friend Bob hi", "Friend", "Bob hi"),
            ("#dev  two  words", "#dev", "two  words"),
            ("Friend B", "Friend B", ""),
            ("  ", "", "")
        ] {
            let split = Chat.splitMessageTarget(arg, contactNames: ["Friend", "Friend B", ""])
            XCTAssertEqual(split.target, target, arg)
            XCTAssertEqual(split.text, text, arg)
        }
    }

    func testSendMessage_EmptyText_DoesNothing() async throws {
        var initialState = Chat.State()
        initialState.connectionState = .connectedDirect
        initialState.selectedChannel = initialState.channels.first
        initialState.composedMessage = "   "
        
        let store = TestStore(
            initialState: initialState,
            reducer: Chat.init
        )
        
        await store.send(.sendMessage)
        // No state change expected — empty message is ignored
    }
    
    func testSendMessage_NoChannel_DoesNothing() async throws {
        var initialState = Chat.State()
        initialState.connectionState = .connectedDirect
        initialState.selectedChannel = nil
        initialState.composedMessage = "hello"
        
        let store = TestStore(
            initialState: initialState,
            reducer: Chat.init
        )
        
        await store.send(.sendMessage)
    }
    
    func testMessageReceived_AppendsToSelectedChannel() async throws {
        var initialState = Chat.State()
        initialState.connectionState = .connectedDirect
        let channel = initialState.channels[0]
        initialState.selectedChannel = channel

        let store = TestStore(
            initialState: initialState,
            reducer: Chat.init
        )

        let msg1 = Chat.State.Message(
            sender: "bob",
            content: "hey",
            channel: channel.name,
            isOutgoing: false
        )

        await store.send(.messageReceived(msg1)) { state in
            state.seenEventIds.insert(msg1.id)
            state.dagSyncCount = 1
            var bucket = state.channelMessages[channel.name] ?? []
            bucket.append(msg1)
            state.channelMessages[channel.name] = bucket
            state.messages.append(msg1)
        }
    }
    
    // MARK: - Default Channels
    
    func testInitialChannels() {
        let state = Chat.State()
        let expected = DarkfiChatDefaults.defaultPublicChannels
        XCTAssertEqual(state.channels.count, expected.count)
        XCTAssertEqual(state.channels.map(\.name), expected)
        XCTAssertEqual(expected.first, "#nighthawk")
        XCTAssertEqual(state.selectedChannel?.name, "#nighthawk")
    }

    // MARK: - DM Keychain storage & FFI registration

    /// Re-saving a verified PQ contact with the same DM key from an unsigned source only renames
    /// it: the ML-KEM key and NHID stay. A changed key gets nothing from the old card.
    func testUnsignedSameKeyResaveKeepsTheVerifiedPqKey() async throws {
        let storageDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("DarkircCryptoStorePq-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: storageDir) }
        let mine = generateDmKeypair()
        let root = Data(repeating: 7, count: 32)
        let bob = try XCTUnwrap(NighthawkIdentityBridge.deriveNhIdentity(nhidRoot: root))
        let card = NighthawkIdentityBridge.formatContactCard(
            nhidRoot: root,
            nhid: bob.nhid,
            dmPublicKeyB58: bob.dmPublicKeyB58,
            nickname: "Bob"
        )
        let parsed = try XCTUnwrap(NighthawkIdentityBridge.parseContactCard(card))
        XCTAssertTrue(parsed.signatureVerified)
        let pq = try XCTUnwrap(parsed.pqPublicB64)

        let store = DarkircCryptoStore(
            storageDirectory: storageDir,
            keychainService: "com.nighthawkapps.darkfi.test.\(UUID().uuidString)",
            keychainAccount: "test_contacts"
        )
        let first = try await store.addContact(
            contactLabel: "Bob",
            theirPublicB58: parsed.dmPublicKeyB58,
            mySecretB58: mine.secretB58,
            myPublicB58: mine.publicB58,
            pqPublicB64: pq,
            nhId: parsed.nhid,
            dmEpoch: parsed.dmEpoch,
            capabilities: parsed.capabilities,
            signatureVerified: true
        )
        let resaved = try await store.addContact(
            contactLabel: "bob",
            theirPublicB58: parsed.dmPublicKeyB58,
            mySecretB58: mine.secretB58,
            myPublicB58: mine.publicB58
        )
        XCTAssertEqual(resaved.contactLabel, "bob")
        XCTAssertEqual(resaved.pqPublicB64, pq)
        XCTAssertEqual(resaved.nhId, parsed.nhid)
        XCTAssertTrue(resaved.signatureVerified)

        // Unsigned replacement of a verified contact with a different key is refused.
        let other = generateDmKeypair()
        do {
            _ = try await store.addContact(
                contactLabel: "bob",
                theirPublicB58: other.publicB58,
                mySecretB58: mine.secretB58,
                myPublicB58: mine.publicB58
            )
            XCTFail("Expected unsigned replacement of verified contact key to throw")
        } catch {
            // Expected.
        }
        let unchanged = await store.findContact(byLabel: "bob")
        XCTAssertEqual(unchanged?.theirPublicB58, parsed.dmPublicKeyB58)
        XCTAssertEqual(unchanged?.pqPublicB64, pq)
        XCTAssertEqual(unchanged?.nhId, parsed.nhid)
        XCTAssertEqual(unchanged?.signatureVerified, true)

        // A newer card of the same Nighthawk ID changes the key, keeps the id, and clears queued outbox messages.
        let bob2 = try XCTUnwrap(NighthawkIdentityBridge.deriveNhIdentity(nhidRoot: root, dmEpoch: 1))
        let card2 = NighthawkIdentityBridge.formatContactCard(
            nhidRoot: root,
            nhid: bob2.nhid,
            dmPublicKeyB58: bob2.dmPublicKeyB58,
            dmEpoch: 1,
            nickname: "bob"
        )
        let parsed2 = try XCTUnwrap(NighthawkIdentityBridge.parseContactCard(card2))
        let queuedOutboxId = await ChatOutboxStore.shared.enqueue(channel: "bob", text: "old-key-msg")
        defer {
            Task { await ChatOutboxStore.shared.remove(id: queuedOutboxId) }
        }
        NighthawkContactStore.upsert(
            NighthawkContact(id: "bob", nickname: "bob", dmPublicKey: parsed.dmPublicKeyB58, walletAddress: "bobs-address"),
            syncAddressBook: false
        )
        let rekeyed = try await store.addContact(
            contactLabel: "bob",
            theirPublicB58: parsed2.dmPublicKeyB58,
            mySecretB58: mine.secretB58,
            myPublicB58: mine.publicB58,
            pqPublicB64: parsed2.pqPublicB64,
            nhId: parsed2.nhid,
            dmEpoch: parsed2.dmEpoch,
            capabilities: parsed2.capabilities,
            signatureVerified: true
        )
        XCTAssertEqual(rekeyed.theirPublicB58, parsed2.dmPublicKeyB58)
        let remainingOutbox = await ChatOutboxStore.shared.loadAll().filter { $0.id == queuedOutboxId }
        XCTAssertTrue(remainingOutbox.isEmpty)
        // The messages belong to the id.
        XCTAssertEqual([resaved.id, rekeyed.id], [first.id, first.id])
        // The card shows that it is the same person, so payments still go to the same address.
        XCTAssertEqual(NighthawkContactStore.findByNick("bob")?.walletAddress, "bobs-address")

        // Nothing shows who owns the new key of an unverified contact, so it does not replace the old one.
        func saveCarol(_ key: String) async throws {
            _ = try await store.addContact(
                contactLabel: "carol",
                theirPublicB58: key,
                mySecretB58: mine.secretB58,
                myPublicB58: mine.publicB58
            )
        }
        try await saveCarol(other.publicB58)
        NighthawkContactStore.upsert(
            NighthawkContact(id: "carol", nickname: "carol", dmPublicKey: other.publicB58, walletAddress: "carols-address"),
            syncAddressBook: false
        )
        let newKey = generateDmKeypair().publicB58
        do {
            try await saveCarol(newKey)
            XCTFail("Expected a different key for an unverified contact to throw")
        } catch {
            XCTAssertEqual(error as? KeychainWriteError, .status(errSecDuplicateItem))
        }
        let carol = await store.findContact(byLabel: "carol")
        XCTAssertEqual(carol?.theirPublicB58, other.publicB58)
        XCTAssertEqual(NighthawkContactStore.findByNick("carol")?.walletAddress, "carols-address")
        // The user removes the contact first. The new one does not get the old address.
        await store.removeContact(byLabel: "carol")
        try await saveCarol(newKey)
        XCTAssertEqual(NighthawkContactStore.findByNick("carol")?.dmPublicKey, newKey)
        XCTAssertNil(NighthawkContactStore.findByNick("carol")?.walletAddress)

        // A name saved with an address only. A contact added later may be somebody else.
        NighthawkContactStore.upsert(
            NighthawkContact(id: "sam", nickname: "sam", dmPublicKey: "", walletAddress: "sams-address"),
            syncAddressBook: false
        )
        _ = try await store.addContact(
            contactLabel: "sam",
            theirPublicB58: generateDmKeypair().publicB58,
            mySecretB58: mine.secretB58,
            myPublicB58: mine.publicB58
        )
        XCTAssertNotNil(NighthawkContactStore.findByNick("sam"))
        XCTAssertNil(NighthawkContactStore.findByNick("sam")?.walletAddress)
        await store.clearAll()
    }

    func testCryptoStoreKeepsContactsInKeychainAndRegistersWithRust() async throws {
        let storageDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("DarkircCryptoStoreTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: storageDir) }

        let kp1 = generateDmKeypair()
        let kp2 = generateDmKeypair()
        let kp3 = generateDmKeypair()
        XCTAssertFalse(kp1.secretB58.isEmpty)
        XCTAssertFalse(kp2.publicB58.isEmpty)

        let service = "com.nighthawkapps.darkfi.test.\(UUID().uuidString)"
        let store = DarkircCryptoStore(
            storageDirectory: storageDir,
            keychainService: service,
            keychainAccount: "test_contacts"
        )
        _ = try await store.addContact(
            contactLabel: "alice_test",
            theirPublicB58: kp2.publicB58,
            mySecretB58: kp1.secretB58,
            myPublicB58: kp1.publicB58
        )
        let added = try await store.addContact(
            contactLabel: "bob_test",
            theirPublicB58: kp3.publicB58,
            mySecretB58: kp1.secretB58,
            myPublicB58: kp1.publicB58
        )
        XCTAssertEqual(added.contactLabel, "bob_test")

        // A fresh store on the same Keychain item sees both contacts; no secret is written to disk.
        let reloaded = DarkircCryptoStore(
            storageDirectory: storageDir,
            keychainService: service,
            keychainAccount: "test_contacts"
        )
        let contacts = await reloaded.allContacts()
        XCTAssertEqual(Set(contacts.map(\.contactLabel)), ["alice_test", "bob_test"])
        XCTAssertEqual(contacts.first { $0.contactLabel == "alice_test" }?.mySecretB58, kp1.secretB58)
        let diskFiles = (try? FileManager.default.contentsOfDirectory(atPath: storageDir.path)) ?? []
        XCTAssertFalse(diskFiles.contains { $0.hasSuffix(".json") })

        await reloaded.registerAllWithRust()
        await reloaded.removeContact(id: added.id)
        let remaining = await reloaded.allContacts()
        XCTAssertEqual(remaining.count, 1)

        await reloaded.clearAll()
        let afterClear = await reloaded.allContacts()
        XCTAssertTrue(afterClear.isEmpty)
        NighthawkContactStore.removeAll()
        DeviceAddressBook.removeAll()
    }

    // MARK: - ChatOutboxStore & State Transitions

    func testChatOutboxStorePersistsAndTransitionsDeliveryStates() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ChatOutboxTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let encryptedURL = dir.appendingPathComponent("outbox.enc")

        let outbox1 = ChatOutboxStore(fileURL: encryptedURL)
        let queuedId = await outbox1.enqueue(id: "queued-123", channel: "#nighthawk", text: "offline hello")
        XCTAssertEqual(queuedId, "queued-123")
        await outbox1.updateDelivery(id: queuedId, delivery: "sending")
        let inProcess = await outbox1.loadAll()
        XCTAssertEqual(inProcess.first?.delivery, "sending")

        // Reload from disk in a fresh instance: in-flight "sending" claims reset to "queued"
        // across process restart while encrypted persistence is preserved with no plaintext leak.
        let outbox2 = ChatOutboxStore(fileURL: encryptedURL)
        let loaded = await outbox2.loadAll()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first?.id, "queued-123")
        XCTAssertEqual(loaded.first?.delivery, "queued")
        XCTAssertTrue(FileManager.default.fileExists(atPath: encryptedURL.path))
        let diskBytes = try Data(contentsOf: encryptedURL)
        XCTAssertNil(String(data: diskBytes, encoding: .utf8)?.range(of: "offline hello"))

        await outbox2.remove(id: queuedId)
        let afterRemove = await outbox2.loadAll()
        XCTAssertTrue(afterRemove.isEmpty)

        _ = await outbox2.enqueue(channel: "Alice", text: "for Alice")
        _ = await outbox2.enqueue(channel: "Bob", text: "for Bob")
        await outbox2.removeAll(channel: "alice")
        let afterContactRemoved = await ChatOutboxStore(fileURL: encryptedURL).loadAll()
        XCTAssertEqual(afterContactRemoved.map(\.channel), ["Bob"])
    }

    func testChatReducer_OfflineSendQueuesAndTransitionsToSentOrFailed() async throws {
        var initialState = Chat.State()
        initialState.connectionState = .disconnected
        let channel = initialState.channels[0]
        initialState.selectedChannel = channel
        initialState.composedMessage = "queued msg"

        let store = TestStore(
            initialState: initialState,
            reducer: Chat.init
        )
        store.exhaustivity = .off

        await store.send(.sendMessage) { state in
            state.composedMessage = ""
        }
        let queuedMsg = try XCTUnwrap(store.state.channelMessages[channel.name]?.last)
        XCTAssertTrue(queuedMsg.id.hasPrefix("queued-"))

        await store.send(.markOutgoingSent(id: queuedMsg.id, channel: channel.name))
        let sentMsg = try XCTUnwrap(store.state.channelMessages[channel.name]?.last)
        XCTAssertTrue(sentMsg.id.hasPrefix("local-"))
        XCTAssertEqual(store.state.messages.last?.id, sentMsg.id)

        await store.send(.markOutgoingFailed(id: sentMsg.id, channel: channel.name))
        let failedMsg = try XCTUnwrap(store.state.channelMessages[channel.name]?.last)
        XCTAssertTrue(failedMsg.id.hasPrefix("failed-"))
        XCTAssertEqual(store.state.messages.last?.id, failedMsg.id)
        ChatHistoryStore.clearAll()
        await ChatOutboxStore.shared.clearAll()
    }

    /// A receipt in a public channel would tie the nickname to a payment, so only a private chat gets one.
    func testOnlyAPrivateChatIsToldAboutThePayment() async throws {
        var state = Chat.State()
        state.connectionState = .connectedDirect
        state.selectedChannel = state.channels[0]
        let bob = DmContact(id: "bob-id", contactLabel: "bob", theirPublicB58: "peer", mySecretB58: "secret", myPublicB58: "mine")
        state.dmContacts = [bob]
        let store = TestStore(initialState: state, reducer: Chat.init)

        // Typed with the separator of the region, sent on with a dot.
        let typed = "2\(Locale.current.decimalSeparator ?? ".")5"
        await store.send(.walletSend(address: "drk1dest", amount: typed, memo: "coffee", tip: false))
        await store.receive(.delegate(.payInvoice(address: "drk1dest", amount: "2.5", memo: "coffee", receiptFor: nil)))

        state.selectedTab = .direct
        state.selectedDmContact = bob
        let direct = TestStore(initialState: state, reducer: Chat.init)
        await direct.send(.payInvoiceTapped(address: "drk1dest", amount: "1.5", memo: nil))
        await direct.receive(.delegate(.payInvoice(address: "drk1dest", amount: "1.5", memo: nil, receiptFor: "bob")))
        // Nothing is said before the payment is out.
        XCTAssertTrue(direct.state.messages.isEmpty)
        XCTAssertTrue(direct.state.dmMessages.isEmpty)
    }

    /// A card can open over a channel, and its contact is saved from there. The text typed for the
    /// channel must not wait in the private chat, nor the messages of the channel show there.
    func testAnOpenedCardAndASavedContactLeaveTheChannelDraftBehind() async {
        var state = Chat.State()
        let channel = state.channels[0]
        let bob = DmContact(id: "bob-id", contactLabel: "bob", theirPublicB58: "peer", mySecretB58: "", myPublicB58: "mine")
        let line = Chat.State.Message(sender: "ann", content: "hi all", channel: channel.name)
        state.selectedChannel = channel
        state.channelMessages[channel.name] = [line]
        state.messages = [line]
        state.composedMessage = "for the channel"
        let store = TestStore(initialState: state, reducer: Chat.init) {
            $0.userStoredPreferences.dmPublicKey = { "mine" }
            $0.userStoredPreferences.dmSecretKey = { "secret" }
        }
        store.exhaustivity = .off

        await store.send(.openContactCard("not a card"))
        XCTAssertEqual(store.state.selectedTab, .direct)
        XCTAssertEqual(store.state.composedMessage, "")
        XCTAssertTrue(store.state.messages.isEmpty)
        await store.send(.newDmConversation(.presented(.contactSaved(bob))))
        XCTAssertEqual(store.state.composedMessage, "")
        await store.send(.tabSelected(.channels))
        XCTAssertEqual(store.state.composedMessage, "for the channel")
        await store.skipInFlightEffects(strict: false)
    }

    func testAPaymentRequestLeavesTheTypedTextInTheBox() async throws {
        await ChatOutboxStore.shared.clearAll()
        var state = Chat.State()
        let channel = try XCTUnwrap(state.channels.first)
        state.selectedChannel = channel
        state.receiveAddress = "drk1self"
        state.composedMessage = "half a sentence"
        let store = TestStore(initialState: state, reducer: Chat.init)
        store.exhaustivity = .off

        await store.send(.walletRequest(amount: "", memo: "lunch"))
        await store.finish()
        XCTAssertEqual(store.state.composedMessage, "half a sentence")
        let posted = try XCTUnwrap(store.state.channelMessages[channel.name]?.last)
        XCTAssertEqual(PaymentRequestUri.parse(posted.content)?.address, "drk1self")
        await ChatOutboxStore.shared.clearAll()
    }

    /// Next to the open thread the list stays on screen, so its count has to go at once.
    func testOpeningAThreadClearsItsUnreadCount() async {
        var state = Chat.State()
        let bob = DmContact(id: "bob-id", contactLabel: "bob", theirPublicB58: "peer", mySecretB58: "", myPublicB58: "mine")
        state.selectedTab = .direct
        state.dmContacts = [bob]
        state.dmConversations = [DmConversation(id: bob.id, contactLabel: bob.contactLabel, unreadCount: 3)]
        let store = TestStore(initialState: state, reducer: Chat.init)
        store.exhaustivity = .off

        await store.send(.dmContactSelected(bob))
        XCTAssertEqual(store.state.dmConversations.first?.unreadCount, 0)
        await store.skipInFlightEffects(strict: false)
    }

    func testAReceiptTooLongForOneMessageLeavesOutTheMemo() {
        var receipt = ChatReceipt(
            id: UUID().uuidString,
            phase: .broadcasted,
            amount: "1.5",
            address: "fRGoBKrJuxKutPqQVGu6Mpp94uEREg6yDG9MZponXoJ1KzMGEeSAtjxm",
            memo: "coffee",
            txId: String(repeating: "a", count: 64)
        )
        XCTAssertEqual(ChatReceiptCodec.parse(ChatReceiptCodec.encode(receipt)), receipt)
        receipt.memo = String(repeating: "x", count: 255)
        let short = ChatReceiptCodec.encode(receipt)
        XCTAssertLessThanOrEqual(short.utf8.count, 512)
        receipt.memo = nil
        XCTAssertEqual(ChatReceiptCodec.parse(short), receipt)
    }

    func testResolveDiskKeyKeepsExistingKey() {
        let existing = Data(repeating: 7, count: 32)
        var writes = 0
        let resolved = ChatEncryptedFileStore.resolveDiskKey(
            status: errSecSuccess,
            data: existing,
            randomBytes: {
                XCTFail("must not generate a replacement key")
                return nil
            },
            upsert: { _ in
                writes += 1
                return errSecSuccess
            }
        )
        XCTAssertEqual(resolved, existing)
        XCTAssertEqual(writes, 0)
    }

    func testResolveDiskKeyCreatesOnlyWhenMissingAndStored() {
        let created = Data(repeating: 4, count: 32)
        var writes = 0
        let resolved = ChatEncryptedFileStore.resolveDiskKey(
            status: errSecItemNotFound,
            data: nil,
            randomBytes: { created },
            upsert: { bytes in
                writes += 1
                XCTAssertEqual(bytes.count, 32)
                return errSecSuccess
            }
        )
        XCTAssertEqual(resolved, created)
        XCTAssertEqual(writes, 1)
    }

    func testResolveDiskKeyDoesNotCacheWhenUpsertFails() {
        var writes = 0
        let resolved = ChatEncryptedFileStore.resolveDiskKey(
            status: errSecItemNotFound,
            data: nil,
            randomBytes: { Data(repeating: 4, count: 32) },
            upsert: { _ in
                writes += 1
                return errSecAuthFailed
            }
        )
        XCTAssertNil(resolved)
        XCTAssertEqual(writes, 1)
    }

    func testResolveDiskKeyRefusesUnexpectedKeychainStatus() {
        let statuses: [OSStatus] = [
            errSecInteractionNotAllowed,
            errSecAuthFailed,
            errSecDuplicateItem,
            errSecSuccess
        ]
        for status in statuses {
            var writes = 0
            let data: Data? = status == errSecSuccess ? Data(repeating: 1, count: 16) : Data(repeating: 1, count: 32)
            let resolved = ChatEncryptedFileStore.resolveDiskKey(
                status: status,
                data: data,
                randomBytes: { Data(repeating: 4, count: 32) },
                upsert: { _ in
                    writes += 1
                    return errSecSuccess
                }
            )
            XCTAssertNil(resolved, "status \(status) must not create a key")
            XCTAssertEqual(writes, 0, "status \(status) must not write a key")
        }
    }

    func testResolveDiskKeyIgnoresShortRandomBytes() {
        var writes = 0
        let resolved = ChatEncryptedFileStore.resolveDiskKey(
            status: errSecItemNotFound,
            data: nil,
            randomBytes: { Data(repeating: 4, count: 16) },
            upsert: { _ in
                writes += 1
                return errSecSuccess
            }
        )
        XCTAssertNil(resolved)
        XCTAssertEqual(writes, 0)
    }

    // MARK: - NH Identity & Contact Card Tests

    func testChatSecureStorageNhidPersistenceAndRemoveAll() {
        let storage = ChatSecureStorage(keyPrefix: "test_\(UUID().uuidString)_")
        defer { storage.removeAll() }

        XCTAssertNil(storage.nhidRoot)
        XCTAssertNil(storage.nhidDisplay)
        XCTAssertEqual(storage.dmEpoch, 0)
        XCTAssertFalse(storage.nhidWalletBacked)

        let root = Data(repeating: 0xAB, count: 32)
        storage.setNhidRoot(root)
        storage.setNhidDisplay("nhid1testuser123")
        storage.setDmEpoch(7)
        storage.setNhidWalletBacked(true)

        XCTAssertEqual(storage.nhidRoot, root)
        XCTAssertEqual(storage.nhidDisplay, "nhid1testuser123")
        XCTAssertEqual(storage.dmEpoch, 7)
        XCTAssertTrue(storage.nhidWalletBacked)

        storage.removeAll()
        XCTAssertNil(storage.nhidRoot)
        XCTAssertNil(storage.nhidDisplay)
        XCTAssertEqual(storage.dmEpoch, 0)
        XCTAssertFalse(storage.nhidWalletBacked)
    }

    func testDmContactBackwardCompatibleCodable() throws {
        let legacyJson = """
        {
            "id": "legacy-1",
            "contactLabel": "alice",
            "theirPublicB58": "peerKey",
            "mySecretB58": "secKey",
            "myPublicB58": "pubKey",
            "createdAt": "2026-01-01T00:00:00Z"
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decodedLegacy = try decoder.decode(DmContact.self, from: Data(legacyJson.utf8))
        XCTAssertEqual(decodedLegacy.contactLabel, "alice")
        XCTAssertFalse(decodedLegacy.ratchetCapable)
        XCTAssertNil(decodedLegacy.nhId)
        XCTAssertNil(decodedLegacy.dmEpoch)
        XCTAssertEqual(decodedLegacy.capabilities, [])

        let modern = DmContact(
            id: "mod-1",
            contactLabel: "bob",
            theirPublicB58: "peerKey",
            mySecretB58: "secKey",
            myPublicB58: "pubKey",
            pqPublicB64: "pqKeyB64",
            nhId: "nhid1bob",
            dmEpoch: 5,
            capabilities: ["dm", "dr", "rtc-audio"],
            signatureVerified: true
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(modern)
        let decodedModern = try decoder.decode(DmContact.self, from: data)
        XCTAssertEqual(decodedModern.nhId, "nhid1bob")
        XCTAssertEqual(decodedModern.dmEpoch, 5)
        XCTAssertEqual(decodedModern.capabilities, ["dm", "dr", "rtc-audio"])
        XCTAssertEqual(decodedModern.pqPublicB64, "pqKeyB64")
        XCTAssertTrue(decodedModern.ratchetCapable)
    }

    func testChatCallActionsAreNoOpsUntilRtcWired() async {
        let store = TestStore(
            initialState: Chat.State(),
            reducer: Chat.init
        )
        await store.send(.audioCallTapped)
        await store.send(.videoCallTapped)
    }

    func testNewDmConversationInitFromContactCard() throws {
        // A signed card carries the contact's ML-KEM key, which puts the DM on the post-quantum ratchet.
        let root = Data(repeating: 9, count: 32)
        let identity = try XCTUnwrap(NighthawkIdentityBridge.deriveNhIdentity(nhidRoot: root, dmEpoch: 2))
        let card = NighthawkIdentityBridge.formatContactCard(
            nhidRoot: root,
            dmPublicKeyB58: identity.dmPublicKeyB58,
            dmEpoch: 2,
            nickname: "Peer"
        )
        let state = NewDmConversation.State(initialPeerPublicKey: card)
        XCTAssertEqual(state.theirPublicKey, identity.dmPublicKeyB58)
        XCTAssertEqual(state.contactLabel, "Peer")
        XCTAssertEqual(state.theirNhId, identity.nhid)
        XCTAssertEqual(state.theirDmEpoch, 2)
        XCTAssertTrue(state.theirSignatureVerified)
        XCTAssertEqual(state.theirCapabilities, NighthawkIdentityBridge.defaultCapabilities)
        XCTAssertEqual(try NighthawkIdentityBridge.pqKeyBytes(state.theirPqPublicB64)?.count, 1184)

        // A bare DM key (a stock DarkIRC contact) has no ML-KEM key and stays on plain saltbox.
        let plain = NewDmConversation.State(initialPeerPublicKey: identity.dmPublicKeyB58)
        XCTAssertEqual(plain.theirPublicKey, identity.dmPublicKeyB58)
        XCTAssertNil(plain.theirPqPublicB64)
    }

    func testChatSettingsMyContactInviteUriUsesCardWithoutDrk() throws {
        // With the NHID root, Chat Settings shares the signed card, ML-KEM key included, so a
        // contact added from its QR code lands on the post-quantum ratchet.
        let root = Data(repeating: 7, count: 32)
        let identity = try XCTUnwrap(NighthawkIdentityBridge.deriveNhIdentity(nhidRoot: root, dmEpoch: 4))
        var state = ChatSettings.State()
        state.myDmPublicKey = identity.dmPublicKeyB58
        state.myNhid = identity.nhid
        state.dmEpoch = 4
        state.myNickname = "me"
        state.myWalletAddress = "drk1secretwalletaddress"
        state.myContactCard = ChatSettings.signedContactCard(nhidRoot: root, state: state)

        let uri = try XCTUnwrap(state.myContactInviteUri)
        XCTAssertTrue(uri.hasPrefix("nighthawk://card?"))
        XCTAssertTrue(uri.contains(identity.nhid))
        let parsed = try XCTUnwrap(NewDmConversation.State(initialPeerPublicKey: uri).theirPqPublicB64)
        XCTAssertEqual(try NighthawkIdentityBridge.pqKeyBytes(parsed)?.count, 1184)
        XCTAssertFalse(uri.contains("drk1secretwalletaddress"))
        XCTAssertFalse(uri.contains("drk:"))

        // Without the root there is nothing to sign: the bare DM key, still without the address.
        state.myContactCard = ChatSettings.signedContactCard(nhidRoot: nil, state: state)
        let bare = try XCTUnwrap(state.myContactInviteUri)
        XCTAssertEqual(bare, identity.dmPublicKeyB58)
        XCTAssertFalse(bare.contains("nighthawk://contact"))
        XCTAssertFalse(bare.contains("drk1secretwalletaddress"))
    }

    func testDamagedStoredPqKeyIsRefusedNotDowngradedToSaltbox() throws {
        func b64url(_ count: Int) -> String {
            Data(repeating: 7, count: count).base64EncodedString()
                .replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: "=", with: "")
        }
        // No key at all is a stock contact.
        XCTAssertNil(try NighthawkIdentityBridge.pqKeyBytes(nil))
        XCTAssertEqual(try NighthawkIdentityBridge.pqKeyBytes(b64url(1184))?.count, 1184)
        // A key that is present but damaged must not register as nil.
        XCTAssertThrowsError(try NighthawkIdentityBridge.pqKeyBytes("not base64url!"))
        XCTAssertThrowsError(try NighthawkIdentityBridge.pqKeyBytes(""))
        XCTAssertThrowsError(try NighthawkIdentityBridge.pqKeyBytes(b64url(1183)))
        XCTAssertThrowsError(try NighthawkIdentityBridge.pqKeyBytes(b64url(1185)))
    }

    func testEarlyCallCandidateBufferHoldsUntilOfferAndExpires() {
        var buf = EarlyCallCandidateBuffer()
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        buf.hold(peer: "alice", callId: "aaaaaaaaaaaaaaaa", wire: "NHCALL2:C|1", now: t0)
        buf.hold(peer: "alice", callId: "aaaaaaaaaaaaaaaa", wire: "NHCALL2:C|1", now: t0)
        buf.hold(peer: "bob", callId: "aaaaaaaaaaaaaaaa", wire: "NHCALL2:C|2", now: t0)
        buf.hold(peer: "alice", callId: "bbbbbbbbbbbbbbbb", wire: "NHCALL2:C|3", now: t0)
        XCTAssertEqual(buf.take(peer: "Alice", callId: "aaaaaaaaaaaaaaaa", now: t0), ["NHCALL2:C|1"])
        XCTAssertEqual(buf.take(peer: "alice", callId: "aaaaaaaaaaaaaaaa", now: t0), [])
        XCTAssertEqual(buf.take(peer: "alice", callId: "bbbbbbbbbbbbbbbb", now: t0.addingTimeInterval(120)), [])
    }

    func testNhCallIceConfigDoesNotCountTlsOrTcpOnlyTurnAsRelay() {
        var cfg = NhCallIceConfig(iceServers: [
            "turns:turn.nighthawkapps.com:443?transport=tcp",
            "turn:turn.nighthawkapps.com:3478?transport=tcp"
        ])
        XCTAssertFalse(cfg.hasTurnServer)
        XCTAssertEqual(cfg.policySummary(), NhCallIceConfig.relayMissingSummary)
        cfg.iceServers.append("turn:turn.nighthawkapps.com:3478")
        XCTAssertTrue(cfg.hasTurnServer)
        XCTAssertEqual(cfg.policySummary(), NhCallIceConfig.relayedSummary)
    }

    func testCallRelayFieldAcceptsTurnAndStunUrisWithCredentialsAndPorts() {
        for uri in [
            "turns:nighthawk:pa:ss/+w=@turn.nighthawkapps.com:443?transport=tcp",
            "turn:nighthawk:secret@turn.nighthawkapps.com:3478",
            "TURN:turn.nighthawkapps.com",
            "turn:[2001:db8::1]:3478",
            "stun:stun.example.org:3478",
            "stuns:stun.example.org",
            "turn:turn.nighthawkapps.com:3478?transport=udp"
        ] {
            XCTAssertTrue(NhCallIceConfig.isSupportedServerUri(uri), uri)
        }
    }

    func testCallRelayFieldRejectsOtherSchemesMissingHostsBadPortsSpacesAndGoogle() {
        for uri in [
            "",
            "https://turn.nighthawkapps.com",
            "turn.nighthawkapps.com:443",
            "turns:",
            "turns:user:pass@",
            "turn:turn.nighthawkapps.com:99999",
            "turn:turn.nighthawkapps.com:port",
            "turn:turn.night hawkapps.com",
            "stun:stun.l.google.com:19302",
            "turn:user:pass@google.com",
            "turn:turn.nighthawkapps.com:3478?transport=tcp"
        ] {
            XCTAssertFalse(NhCallIceConfig.isSupportedServerUri(uri), uri)
        }
    }

    func testCallRelayFieldSplitsLinesAndCommasLikeTheStoredValue() {
        XCTAssertEqual(
            NhCallIceConfig.parseServerList("  turns:a@h:443?transport=tcp \n\nturn:a@h:3478, stun:s\n"),
            ["turns:a@h:443?transport=tcp", "turn:a@h:3478", "stun:s"]
        )
    }

    func testCallRelayCoverageFollowsWhichRelayFormsTheEngineDials() {
        let tls = "turns:u:p@turn.nighthawkapps.com:443?transport=tcp"
        let tcp = "turn:u:p@turn.nighthawkapps.com:3478?transport=tcp"
        let udp = "turn:u:p@turn.nighthawkapps.com:3478"
        XCTAssertEqual(NhCallIceConfig.relayCoverage([]), .noServer)
        XCTAssertEqual(NhCallIceConfig.relayCoverage(["stun:stun.example.org"]), .stunOnly)
        XCTAssertEqual(NhCallIceConfig.relayCoverage([udp]), .directOnly)
        XCTAssertEqual(NhCallIceConfig.relayCoverage([tls]), .privacyNetworkOnly)
        // Cleartext TURN over TCP: the engine dials it neither way.
        XCTAssertEqual(NhCallIceConfig.relayCoverage([tcp]), .noServer)
        XCTAssertEqual(NhCallIceConfig.relayCoverage([tls, udp]), .both)
        XCTAssertEqual(NhCallIceConfig.relayCoverage(["turn:u:p@google.com"]), .noServer)
    }

    func testNhCallIceConfigPrefersTurnAndHonorsDisableDirect() {
        let mixed = NhCallIceConfig(
            icePolicy: .allowDirectWithWarning,
            iceServers: [
                "stun:stun.l.google.com:19302",
                "stun:stun.nighthawkapps.com:3478",
                "turn:turn.nighthawkapps.com:3478?transport=udp",
                "turns:turn.nighthawkapps.com:443?transport=tcp"
            ],
            disableDirectConnection: false
        )
        XCTAssertEqual(
            mixed.preferredIceServers(),
            [
                "turns:turn.nighthawkapps.com:443?transport=tcp",
                "turn:turn.nighthawkapps.com:3478?transport=udp",
                "stun:stun.nighthawkapps.com:3478"
            ]
        )

        var strict = mixed
        strict.disableDirectConnection = true
        XCTAssertTrue(strict.requiresTurnRelay)
        XCTAssertEqual(
            strict.preferredIceServers(),
            [
                "turns:turn.nighthawkapps.com:443?transport=tcp",
                "turn:turn.nighthawkapps.com:3478?transport=udp"
            ]
        )
    }

    func testSceneResumeOnPeerStallNudgesAndReconnectsPreservingCall() async {
        let nudged = LockIsolated(0)
        var initialState = Chat.State()
        initialState.connectionState = .waitingForDagSync
        initialState.callPhase = .active
        initialState.callPeer = "alice"
        initialState.callId = "0011223344556677"
        initialState.callVideo = true
        initialState.callVideoEnabled = true
        initialState.channelMessages["#nighthawk"] = [
            Chat.State.Message(id: "seed-1", sender: "bob", content: "hi", channel: "#nighthawk")
        ]

        let store = TestStore(initialState: initialState, reducer: Chat.init) {
            $0.userStoredPreferences.runEmbeddedDarkirc = { true }
            $0.userStoredPreferences.walletPrivacyNetwork = { .direct }
            $0.userStoredPreferences.torSocksPort = { nil }
            $0.userStoredPreferences.useEmbeddedTor = { false }
            $0.userStoredPreferences.darkircDagsCount = { 1 }
            $0.userStoredPreferences.darkircFastMode = { true }
            $0.userStoredPreferences.disableDirectConnection = { false }
            $0.continuousClock = TestClock()
            $0.darkircRuntime = DarkircRuntimeClient(
                status: { "running" },
                connectionPhase: { "waiting_for_peers" },
                nudgePeers: { nudged.withValue { $0 += 1 } }
            )
        }
        store.exhaustivity = .off

        await store.send(.scenePhaseChanged(.active)) {
            $0.connectionState = .disconnected
        }
        XCTAssertEqual(nudged.value, 1)
        XCTAssertEqual(store.state.callPhase, .active)
        XCTAssertEqual(store.state.callId, "0011223344556677")
        XCTAssertEqual(store.state.callPeer, "alice")
        XCTAssertTrue(store.state.callVideo)
        await store.receive(.connectTapped)
        await store.send(.disconnectTapped)
    }

    /// The switch in the chat settings must keep the node off, also when the app comes back.
    func testNodeSwitchedOffStaysOffUntilSwitchedOnAgain() async {
        var initialState = Chat.State()
        initialState.connectionState = .waitingForDagSync
        initialState.privacyNetwork = .nym
        let isOn = LockIsolated(false)
        let store = TestStore(initialState: initialState, reducer: Chat.init) {
            $0.userStoredPreferences.runEmbeddedDarkirc = { isOn.value }
            $0.userStoredPreferences.walletPrivacyNetwork = { .direct }
            $0.userStoredPreferences.torSocksPort = { nil }
            $0.userStoredPreferences.useEmbeddedTor = { false }
            $0.userStoredPreferences.darkircDagsCount = { 1 }
            $0.userStoredPreferences.darkircFastMode = { true }
            $0.userStoredPreferences.disableDirectConnection = { false }
            $0.continuousClock = TestClock()
            $0.darkircRuntime = DarkircRuntimeClient(
                status: { "not_running" },
                connectionPhase: { "stopped" },
                nudgePeers: {}
            )
        }
        store.exhaustivity = .off

        await store.send(.restartRequested)
        XCTAssertEqual(store.state.connectionState, .disconnected)
        XCTAssertTrue(store.state.isNodeOff)
        await store.send(.scenePhaseChanged(.active))
        XCTAssertEqual(store.state.connectionState, .disconnected)

        isOn.setValue(true)
        await store.send(.restartRequested)
        XCTAssertFalse(store.state.isNodeOff)
        XCTAssertEqual(store.state.connectionState, .startingDaemon)
        XCTAssertEqual(store.state.privacyNetwork, .direct)
        await store.send(.disconnectTapped)
    }

    // MARK: - First sync

    /// Stands in for the daemon: the only one that keeps the relay once chat is connected.
    private final class FakeDaemon {
        var relay: Chat.ChatEventRelay?

        func pass(_ id: String) {
            relay?.onMessage(eventId: id, channel: "#dev", nick: "alice", message: id, timestamp: 1_000, isOutgoing: false)
        }
    }

    private func recorder(
        into sent: LockIsolated<[Chat.Action]>,
        expecting expected: [(XCTestExpectation, (Chat.Action) -> Bool)] = []
    ) -> Send<Chat.Action> {
        Send { action in
            sent.withValue { $0.append(action) }
            for (expectation, matches) in expected where matches(action) { expectation.fulfill() }
        }
    }

    private func isMessage(_ id: String) -> (Chat.Action) -> Bool {
        { action in
            guard case let .messageReceived(message) = action else { return false }
            return message.id == id
        }
    }

    /// The first sync over Nym takes minutes. Each hour of history must show once it is there.
    func testMessagesShowWhileTheSyncStillRunsAndUntilTheDaemonEnds() async {
        let daemon = FakeDaemon()
        let sent = LockIsolated<[Chat.Action]>([])
        let duringSync = expectation(description: "shown during the sync")
        let connected = expectation(description: "connected")
        let live = expectation(description: "shown after the sync")
        let ended = expectation(description: "followed the daemon to its end")
        let send = recorder(into: sent, expecting: [
            (duringSync, isMessage("first-hour")),
            (connected, { $0 == .connectionStateChanged(.connectedViaNym) }),
            (live, isMessage("live"))
        ])
        let session = Task {
            await Chat().followDaemon(send: send, nickname: "me", network: .nym) { relay in
                daemon.relay = relay
                daemon.pass("first-hour")
                await self.fulfillment(of: [duringSync], timeout: 5)
                return true
            }
            ended.fulfill()
        }
        await fulfillment(of: [connected], timeout: 10)
        XCTAssertFalse(sent.value.contains(.connectionStateChanged(.disconnected)))
        daemon.pass("live")
        await fulfillment(of: [live], timeout: 5)

        daemon.relay = nil
        await fulfillment(of: [ended], timeout: 5)
        XCTAssertTrue(sent.value.contains(.connectionStateChanged(.disconnected)))
        session.cancel()
    }

    func testASyncThatFailsStillShowsWhatArrived() async {
        let daemon = FakeDaemon()
        let sent = LockIsolated<[Chat.Action]>([])
        await Chat().followDaemon(send: recorder(into: sent), nickname: "me", network: .nym) { relay in
            daemon.relay = relay
            daemon.pass("first-hour")
            return false
        }
        XCTAssertEqual(sent.value.filter(isMessage("first-hour")).count, 1)
        XCTAssertFalse(sent.value.contains(.connectionStateChanged(.connectedViaNym)))
    }

    /// `ImmediateClock` yields so much at every sleep that a thousand polls take minutes.
    private struct NoWaitClock: Clock {
        var now: ContinuousClock.Instant { .now }
        var minimumResolution: Duration { .zero }

        func sleep(until deadline: ContinuousClock.Instant, tolerance: Duration?) async throws {
            try Task.checkCancellation()
        }
    }

    private struct SyncResult {
        let connected: Bool
        let stops: Int
        let polls: Int
        let sent: [Chat.Action]
    }

    /// Runs the real polling loop against a scripted daemon. Both closures get the number of the poll.
    private func awaitSync(
        status: @escaping @Sendable (Int) -> String = { _ in "running" },
        phase: @escaping @Sendable (Int) -> String
    ) async -> SyncResult {
        let sent = LockIsolated<[Chat.Action]>([])
        let polls = LockIsolated(0)
        let stops = LockIsolated(0)
        let chat = withDependencies {
            $0.continuousClock = NoWaitClock()
            $0.darkircRuntime = DarkircRuntimeClient(
                status: { status(polls.withValue { $0 += 1; return $0 }) },
                connectionPhase: { phase(polls.value) },
                nudgePeers: {},
                stop: { stops.withValue { $0 += 1 } }
            )
        } operation: {
            Chat()
        }
        let relay = Chat.ChatEventRelay(continuation: AsyncStream<Chat.RelayEvent>.makeStream().continuation)
        let connected = await chat.awaitDagConnected(send: recorder(into: sent), relay: relay, peerWaitSeconds: 90)
        return SyncResult(connected: connected, stops: stops.value, polls: polls.value, sent: sent.value)
    }

    func testASlowSyncIsNotCutOff() async {
        let result = await awaitSync { poll in
            if poll <= 80 { return "waiting_for_peers" }
            return poll <= 1_000 ? "syncing_dag" : "connected"
        }
        XCTAssertTrue(result.connected)
        XCTAssertEqual(result.polls, 1_001)
        XCTAssertFalse(result.sent.contains(.connectionStateChanged(.error)))
        XCTAssertEqual(result.stops, 0)
    }

    /// A daemon that chat has given up must not go on in the background, where nobody sees its messages.
    func testAFailedPhaseEndsTheWaitAndStopsTheDaemon() async {
        let result = await awaitSync { poll in
            if poll <= 5 { return "syncing_dag" }
            return poll <= 1_000 ? "failed" : "connected"
        }
        XCTAssertFalse(result.connected)
        XCTAssertEqual([result.polls, result.stops], [6, 1])
    }

    /// Only a sync that runs has no time limit.
    func testAPhaseThatIsNoSyncIsNotWaitedForForever() async {
        for phase in ["starting", "stopped", "something_new"] {
            let result = await awaitSync { $0 <= 1_000 ? phase : "connected" }
            XCTAssertFalse(result.connected, phase)
            XCTAssertEqual(result.polls, 180, phase)
        }
    }

    /// The scripted daemons below connect after 1,000 polls, so that a missing limit fails and does not hang.
    func testADaemonThatStopsDuringTheSyncIsAFailure() async {
        for ending in ["stopping", "not_running"] {
            let result = await awaitSync(
                status: { (11...1_000).contains($0) ? ending : "running" },
                phase: { $0 <= 1_000 ? "syncing_dag" : "connected" }
            )
            XCTAssertFalse(result.connected, ending)
            XCTAssertEqual(result.polls, 11, ending)
            XCTAssertTrue(result.sent.contains(.connectionStateChanged(.error)), ending)
        }
    }

    func testADaemonThatNeverStartsFailsAfterThreeMinutes() async {
        let result = await awaitSync(
            status: { $0 <= 1_000 ? "starting" : "running" },
            phase: { $0 <= 1_000 ? "starting" : "connected" }
        )
        XCTAssertFalse(result.connected)
        XCTAssertEqual(result.polls, 180)
    }

    /// The daemon goes back to waiting for five seconds when a sync failed. It may do that forever.
    private func syncFailing(after syncSeconds: Int, times: Int) -> @Sendable (Int) -> String {
        { poll in
            let round = syncSeconds + 5
            if poll > 1_000 { return "connected" }
            if poll > round * times { return "syncing_dag" }
            return (poll - 1) % round < syncSeconds ? "syncing_dag" : "waiting_for_peers"
        }
    }

    func testASyncThatKeepsFailingGivesUp() async {
        let quick = await awaitSync(phase: syncFailing(after: 1, times: 1_000))
        XCTAssertFalse(quick.connected)
        XCTAssertEqual(quick.polls, 180)

        let slow = await awaitSync(phase: syncFailing(after: 95, times: 1_000))
        XCTAssertFalse(slow.connected)
        XCTAssertEqual(slow.polls, 496, "the fifth failure")
    }

    func testASyncMayFailAFewTimes() async {
        let result = await awaitSync(phase: syncFailing(after: 95, times: 4))
        XCTAssertTrue(result.connected)
        XCTAssertEqual(result.polls, 1_001)

        // Quick failures at the start do not end the sync that then runs.
        let late = await awaitSync(phase: syncFailing(after: 1, times: 10))
        XCTAssertTrue(late.connected)
        XCTAssertEqual(late.polls, 1_001)
    }

    func testNoPeersStillFailsAfterNinetySeconds() async {
        let result = await awaitSync { $0 <= 1_000 ? "waiting_for_peers" : "connected" }
        XCTAssertFalse(result.connected)
        XCTAssertEqual(result.polls, 90)
    }

    /// Replayed history can hold a call, and a call from an unknown contact is dropped.
    func testContactsAreLoadedBeforeChatConnects() async {
        let store = TestStore(initialState: Chat.State(), reducer: Chat.init) {
            $0.userStoredPreferences.runEmbeddedDarkirc = { false }
            $0.userStoredPreferences.walletPrivacyNetwork = { .direct }
        }
        store.exhaustivity = .off
        await store.send(.onAppear)
        await store.receive(\.dmContactsLoaded)
        await store.receive(\.connectTapped)
    }

    func testSceneResumeSkipsReconnectDuringBenignSyncPhase() async {
        for phase in ["starting", "static_sync", "syncing_dag", "loading_history"] {
            var initialState = Chat.State()
            initialState.connectionState = .waitingForDagSync
            initialState.callPhase = .active
            initialState.callPeer = "alice"
            initialState.callId = "0011223344556677"
            initialState.callMediaLinked = true

            let store = TestStore(initialState: initialState, reducer: Chat.init) {
                $0.darkircRuntime = DarkircRuntimeClient(
                    status: { "running" },
                    connectionPhase: { phase },
                    nudgePeers: { XCTFail("must not nudge during benign phase \(phase)") }
                )
            }
            await store.send(.scenePhaseChanged(.active))
            XCTAssertEqual(store.state.connectionState, .waitingForDagSync)
            XCTAssertEqual(store.state.callPhase, .active)
        }
    }

    func testSceneResumeWhenHealthyConnectedIsNoOp() async {
        var initialState = Chat.State()
        initialState.connectionState = .connectedDirect

        let store = TestStore(initialState: initialState, reducer: Chat.init) {
            $0.darkircRuntime = DarkircRuntimeClient(
                status: { "running" },
                connectionPhase: { "connected" },
                nudgePeers: { XCTFail("must not nudge healthy connection") }
            )
        }
        await store.send(.scenePhaseChanged(.active))
    }

    func testSceneResumeWhenDaemonDeadReconnects() async {
        var initialState = Chat.State()
        initialState.connectionState = .connectedDirect
        initialState.channelMessages["#nighthawk"] = [
            Chat.State.Message(id: "seed-1", sender: "bob", content: "hi", channel: "#nighthawk")
        ]

        let store = TestStore(initialState: initialState, reducer: Chat.init) {
            $0.userStoredPreferences.runEmbeddedDarkirc = { true }
            $0.userStoredPreferences.walletPrivacyNetwork = { .direct }
            $0.userStoredPreferences.torSocksPort = { nil }
            $0.userStoredPreferences.useEmbeddedTor = { false }
            $0.userStoredPreferences.darkircDagsCount = { 1 }
            $0.userStoredPreferences.darkircFastMode = { true }
            $0.userStoredPreferences.disableDirectConnection = { false }
            $0.continuousClock = TestClock()
            $0.darkircRuntime = DarkircRuntimeClient(
                status: { "not_running" },
                connectionPhase: { "stopped" },
                nudgePeers: {}
            )
        }
        store.exhaustivity = .off

        await store.send(.scenePhaseChanged(.active)) {
            $0.connectionState = .disconnected
        }
        await store.receive(.connectTapped)
        await store.send(.disconnectTapped)
    }

    func testCallSignalsQueueDuringBriefDisconnectAndFlushOnReconnect() async {
        let candWire = CallFrames.candidate(id: "0011223344556677")

        var initialState = Chat.State()
        initialState.connectionState = .waitingForDagSync
        initialState.callPhase = .active
        initialState.callPeer = "alice"
        initialState.callId = "0011223344556677"

        let store = TestStore(initialState: initialState, reducer: Chat.init)
        store.exhaustivity = .off

        await store.send(.sendCallSignalWires(peer: "alice", wires: [candWire])) {
            $0.pendingCallSignals = [
                Chat.State.PendingCallSignal(
                    peer: "alice",
                    wire: candWire,
                    callId: "0011223344556677",
                    isTerminal: false
                )
            ]
            $0.diagnosticDetail = "Reconnecting… the call continues when chat is back."
        }
        XCTAssertEqual(store.state.callPhase, .active)

        await store.send(.connectionStateChanged(.connectedDirect)) {
            $0.connectionState = .connectedDirect
            $0.diagnosticDetail = nil
            $0.pendingCallSignals = []
        }
    }
}

/// The "New messages" line and the read mark of each thread behind it.
@MainActor
final class ChatReadMarkTests: XCTestCase {
    private typealias Message = Chat.State.Message
    private typealias ReadMark = Chat.State.ReadMark

    private let opened = Date(timeIntervalSince1970: 1_000)

    private func message(_ id: String, at time: TimeInterval, own: Bool = false) -> Message {
        Message(id: id, sender: own ? "me" : "alice", content: id, channel: "#dev",
                timestamp: Date(timeIntervalSince1970: time), isOutgoing: own)
    }

    private func mark(_ id: String, at time: TimeInterval) -> ReadMark {
        ReadMark(id: id, timestamp: Date(timeIntervalSince1970: time))
    }

    private func line(_ messages: [Message], _ mark: ReadMark?) -> String? {
        ChatReadRule.firstNewMessageId(in: IdentifiedArray(uniqueElements: messages), mark: mark, openedAt: opened)
    }

    override func setUp() async throws {
        ChatHistoryStore.clearAll()
    }

    override func tearDown() async throws {
        ChatHistoryStore.clearAll()
    }

    func testLineGoesBeforeTheFirstIncomingMessageAfterTheMark() {
        // "late" was sent before the marked message and came after it.
        let list = [message("a", at: 10), message("b", at: 20), message("late", at: 15), message("c", at: 30)]
        XCTAssertEqual(line(list, mark("b", at: 20)), "late")
        XCTAssertNil(line(list, mark("c", at: 30)))
        XCTAssertNil(line(list, nil))
        XCTAssertNil(line([], mark("a", at: 10)))
    }

    func testLineUsesTheTimeWhenTheMarkedMessageIsGone() {
        let list = [message("a", at: 10), message("b", at: 20), message("c", at: 30)]
        XCTAssertEqual(line(list, mark("gone", at: 10)), "b")
        XCTAssertNil(line(list, mark("gone", at: 30)))
    }

    func testLineSkipsOwnAndLiveMessages() {
        let read = message("a", at: 10)
        XCTAssertEqual(line([read, message("mine", at: 20, own: true), message("b", at: 30)], mark("a", at: 10)), "b")
        XCTAssertNil(line([read, message("mine", at: 20, own: true)], mark("a", at: 10)))
        XCTAssertNil(line([read, message("live", at: 1_000), message("later", at: 1_001)], mark("a", at: 10)))
    }

    func testMarkOnlyMovesForwardAndIsNeverLaterThanNow() throws {
        let list = IdentifiedArray(uniqueElements: [message("a", at: 10), message("b", at: 20), message("fast", at: 5_000)])
        func advanced(_ mark: ReadMark?, to id: String) -> ReadMark? {
            ChatReadRule.advanced(mark, to: id, in: list, now: opened)
        }
        XCTAssertEqual(advanced(nil, to: "a"), mark("a", at: 10))
        XCTAssertEqual(advanced(mark("a", at: 10), to: "b"), mark("b", at: 20))
        XCTAssertNil(advanced(mark("b", at: 20), to: "a"))
        XCTAssertNil(advanced(mark("b", at: 20), to: "b"))
        XCTAssertNil(advanced(mark("b", at: 20), to: "unknown"))
        XCTAssertNil(advanced(mark("gone", at: 20), to: "b"))
        XCTAssertEqual(advanced(mark("gone", at: 15), to: "b"), mark("b", at: 20))
        XCTAssertEqual(advanced(mark("b", at: 20), to: "fast"), mark("fast", at: 1_000))
    }

    func testScrollFollowsLiveMessagesOnlyNearTheBottom() {
        func scroll(
            _ added: Message, line: Bool = true, held: Bool = true, near: Bool = false, isReturn: Bool = false
        ) -> ChatReadRule.Scroll {
            let visit = Chat.State.Visit(thread: "ch:#dev", mark: nil, openedAt: opened, isReturn: isReturn)
            return ChatReadRule.scroll(for: [added], visit: visit, hasLine: line, isHeld: held, isNearBottom: near)
        }
        let old = message("old", at: 20)
        let live = message("live", at: 1_000)
        XCTAssertEqual(scroll(old, near: true), .openingPosition)
        XCTAssertEqual(scroll(old, line: false), .openingPosition)
        XCTAssertEqual(scroll(old, line: false, isReturn: true), .stay)
        XCTAssertEqual(scroll(old, held: false), .stay)
        XCTAssertEqual(scroll(live), .stay)
        XCTAssertEqual(scroll(live, near: true), .bottom)
        XCTAssertEqual(scroll(message("local-1", at: 1_000, own: true), held: false), .bottom)
        // The echo of an own message, or one from another device, is not a send.
        XCTAssertEqual(scroll(message("nhmsg:1", at: 1_000, own: true), held: false), .stay)
    }

    private func devStore(readMarks: [String: ReadMark] = [:], now: LockIsolated<Date>) -> TestStoreOf<Chat> {
        var state = Chat.State()
        let dev = Chat.State.Channel(name: "#dev")
        state.channels = [dev, Chat.State.Channel(name: "#other")]
        state.selectedChannel = dev
        state.channelMessages = ["#dev": [message("a", at: 10), message("b", at: 20)]]
        state.messages = IdentifiedArray(uniqueElements: state.channelMessages["#dev"] ?? [])
        state.readMarks = readMarks
        let store = TestStore(initialState: state, reducer: Chat.init) {
            $0.date = DateGenerator { now.value }
            $0.continuousClock = ImmediateClock()
        }
        store.exhaustivity = .off
        return store
    }

    func testCatchUpAfterOpeningGetsTheLineAndItStaysForTheVisit() async {
        let now = LockIsolated(opened)
        let store = devStore(readMarks: ["ch:#dev": mark("b", at: 20)], now: now)
        await store.send(.threadShown(true))
        XCTAssertNil(store.state.firstNewMessageId)

        await store.send(.messageReceived(message("c", at: 30)))
        XCTAssertEqual(store.state.firstNewMessageId, "c")
        await store.send(.messageReceived(message("live", at: 1_001)))
        await store.send(.messageSeen("live"))
        XCTAssertEqual(store.state.readMarks["ch:#dev"]?.id, "live")
        XCTAssertEqual(store.state.firstNewMessageId, "c")

        // Back from the background: a new visit that starts from what was read.
        await store.send(.threadShown(false))
        now.setValue(Date(timeIntervalSince1970: 2_000))
        await store.send(.threadShown(true))
        XCTAssertEqual(store.state.visit?.isReturn, true)
        XCTAssertNil(store.state.firstNewMessageId)
    }

    /// DarkIRC replays its history at every start, also what the thread no longer keeps.
    func testAReplayedMessageOlderThanAFullThreadIsNotNew() async {
        let kept = (0..<ChatHistoryStore.maxPerThread).map { message("kept-\($0)", at: 100 + Double($0)) }
        var state = Chat.State()
        let dev = Chat.State.Channel(name: "#dev")
        state.channels = [dev]
        state.selectedChannel = dev
        state.channelMessages = ["#dev": kept]
        state.messages = IdentifiedArray(uniqueElements: kept)
        state.readMarks = ["ch:#dev": mark("kept-199", at: 299)]
        let now = opened
        let store = TestStore(initialState: state, reducer: Chat.init) {
            $0.date = .constant(now)
            $0.continuousClock = ImmediateClock()
        }
        store.exhaustivity = .off
        await store.send(.threadShown(true))
        await store.send(.messageReceived(message("trimmed", at: 50)))
        XCTAssertEqual(store.state.messages.last?.id, "kept-199")
        XCTAssertNil(store.state.firstNewMessageId)
        await store.send(.messageReceived(message("missed", at: 400)))
        XCTAssertEqual(store.state.firstNewMessageId, "missed")
    }

    func testNothingIsReadWhileTheThreadIsNotShown() async {
        let store = devStore(now: LockIsolated(opened))
        await store.send(.messageSeen("b"))
        await store.send(.threadShown(true))
        await store.send(.threadShown(false))
        await store.send(.messageSeen("b"))
        XCTAssertTrue(store.state.readMarks.isEmpty)

        await store.send(.threadShown(true))
        await store.send(.channelSelected(Chat.State.Channel(name: "#other")))
        await store.send(.messageSeen("b"))
        XCTAssertTrue(store.state.readMarks.isEmpty)
        XCTAssertEqual(store.state.visit?.thread, "ch:#other")
        XCTAssertEqual(store.state.visit?.isReturn, false)
    }

    func testTheOtherTabDoesNotShowOrReadTheChannel() async {
        let bob = DmContact(id: "bob-id", contactLabel: "bob", theirPublicB58: "peer", mySecretB58: "secret", myPublicB58: "mine")
        let store = devStore(now: LockIsolated(opened))
        await store.send(.threadShown(true))
        await store.send(.tabSelected(.direct))
        await store.send(.dmContactSelected(bob))
        await store.send(.messageReceived(message("c", at: 30)))
        XCTAssertTrue(store.state.messages.isEmpty)
        XCTAssertEqual(store.state.visit?.thread, "dm:bob-id")

        await store.send(.tabSelected(.channels))
        XCTAssertEqual(store.state.messages.map(\.id), ["a", "b", "c"])
        XCTAssertEqual(store.state.channels[id: "#dev"]?.unreadCount, 0)
    }

    func testMarksAreSavedOnLeavingAndKeptByALaterHistorySave() async {
        let store = devStore(now: LockIsolated(opened))
        await store.send(.threadShown(true))
        await store.send(.messageSeen("b"))
        await store.send(.threadShown(false))
        ChatEncryptedFileStore.diskQueue.sync {}
        XCTAssertEqual(ChatHistoryStore.load().readMarks, ["ch:#dev": mark("b", at: 20)])

        await store.send(.messageReceived(message("c", at: 30)))
        ChatEncryptedFileStore.diskQueue.sync {}
        let loaded = ChatHistoryStore.load()
        XCTAssertEqual(loaded.channels["#dev"]?.count, 3)
        XCTAssertEqual(loaded.readMarks, ["ch:#dev": mark("b", at: 20)])

        var restored = Chat.State()
        restoreChatHistoryIfEmpty(&restored)
        XCTAssertEqual(restored.readMarks, loaded.readMarks)

        ChatHistoryStore.clearAll()
        XCTAssertTrue(ChatHistoryStore.load().readMarks.isEmpty)
    }

    /// `/clear` in a direct chat used to clear only the screen: the messages came back at the next start.
    func testClearInADirectChatAlsoClearsTheSavedMessages() async {
        ChatHistoryStore.clearAll()
        defer { ChatHistoryStore.clearAll() }
        let alice = DmContact(id: "alice-id", contactLabel: "Alice", theirPublicB58: "peer", mySecretB58: "secret", myPublicB58: "mine")
        var state = Chat.State()
        state.selectedTab = .direct
        state.dmContacts = [alice]
        state.selectedDmContact = alice
        state.dmMessages = ["alice-id": [message("a", at: 10)]]
        ChatHistoryStore.save(channels: [:], dms: state.dmMessages, readMarks: [:])
        ChatEncryptedFileStore.diskQueue.sync {}
        XCTAssertEqual(ChatHistoryStore.load().dms["alice-id"]?.count, 1)

        let store = TestStore(initialState: state, reducer: Chat.init)
        store.exhaustivity = .off
        await store.send(.binding(.set(\.composedMessage, "/clear")))
        await store.send(.sendMessage)
        ChatEncryptedFileStore.diskQueue.sync {}
        XCTAssertEqual(ChatHistoryStore.load().dms["alice-id"]?.count ?? 0, 0)
    }

    func testLeavingAChannelDropsItsMark() async {
        let store = devStore(
            readMarks: ["ch:#dev": mark("b", at: 20), "ch:#other": mark("x", at: 5)],
            now: LockIsolated(opened)
        )
        await store.send(.threadShown(true))
        await store.send(.binding(.set(\.composedMessage, "/part")))
        await store.send(.sendMessage)
        ChatEncryptedFileStore.diskQueue.sync {}
        XCTAssertEqual(Array(ChatHistoryStore.load().readMarks.keys), ["ch:#other"])
    }

    func testAHistoryFileFromBeforeTheMarksStillLoads() throws {
        let json = """
        {"channels":{"#dev":[{"id":"a","sender":"alice","content":"hi","channel":"#dev",\
        "timestamp":10,"isOutgoing":false,"failedToDecrypt":false}]},"dms":{}}
        """
        let base = try XCTUnwrap(FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first)
        ChatEncryptedFileStore.saveAsync(
            Data(json.utf8),
            encryptedURL: base.appendingPathComponent("nighthawk-chat/chat_history_v1.enc")
        )
        let loaded = ChatHistoryStore.load()
        XCTAssertEqual(loaded.channels["#dev"]?.map(\.id), ["a"])
        XCTAssertTrue(loaded.readMarks.isEmpty)
    }

    func testChatHistoryFileIsExcludedFromBackupWithoutRewritingTheFlag() throws {
        ChatHistoryStore.save(
            channels: ["#dev": [message("a", at: 10)]],
            dms: [:],
            readMarks: [:]
        )
        ChatEncryptedFileStore.diskQueue.sync {}

        let file = try historyFileURL()
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        XCTAssertEqual(try isExcludedFromBackup(file), true)

        ChatHistoryStore.save(
            channels: ["#dev": [message("a", at: 10), message("b", at: 20)]],
            dms: [:],
            readMarks: [:]
        )
        ChatEncryptedFileStore.diskQueue.sync {}
        XCTAssertEqual(try isExcludedFromBackup(file), true)

        var cleared = file
        var values = URLResourceValues()
        values.isExcludedFromBackup = false
        try cleared.setResourceValues(values)
        XCTAssertEqual(try isExcludedFromBackup(file), false)

        ChatEncryptedFileStore.excludeFromBackupIfNeeded(file)
        XCTAssertEqual(try isExcludedFromBackup(file), true)
        ChatEncryptedFileStore.excludeFromBackupIfNeeded(file)
        XCTAssertEqual(try isExcludedFromBackup(file), true)
    }

    func testBackupExclusionSkipsTheWriteWhenTheFlagIsAlreadySet() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("BackupExclusion-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let file = directory.appendingPathComponent("chat_history_v1.enc")
        try Data("probe".utf8).write(to: file)
        XCTAssertEqual(try isExcludedFromBackup(file), false)

        ChatEncryptedFileStore.excludeFromBackupIfNeeded(file)
        XCTAssertEqual(try isExcludedFromBackup(file), true)
        ChatEncryptedFileStore.excludeFromBackupIfNeeded(file)
        XCTAssertEqual(try isExcludedFromBackup(file), true)

        var writes = 0
        func readExcluded(_ url: URL) -> Bool {
            (try? isExcludedFromBackup(url)) ?? false
        }
        func countAndApplyExclusion(_ url: URL) {
            writes += 1
            var mutable = url
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? mutable.setResourceValues(values)
        }

        ChatEncryptedFileStore.excludeFromBackupIfNeeded(
            file,
            isAlreadyExcluded: readExcluded,
            applyExclusion: countAndApplyExclusion
        )
        XCTAssertEqual(writes, 0)
        XCTAssertEqual(try isExcludedFromBackup(file), true)

        var cleared = file
        var values = URLResourceValues()
        values.isExcludedFromBackup = false
        try cleared.setResourceValues(values)
        XCTAssertEqual(try isExcludedFromBackup(file), false)

        ChatEncryptedFileStore.excludeFromBackupIfNeeded(
            file,
            isAlreadyExcluded: readExcluded,
            applyExclusion: countAndApplyExclusion
        )
        XCTAssertEqual(writes, 1)
        XCTAssertEqual(try isExcludedFromBackup(file), true)
    }

    private func historyFileURL() throws -> URL {
        let base = try XCTUnwrap(
            FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        )
        return base.appendingPathComponent("nighthawk-chat/chat_history_v1.enc")
    }

    private func isExcludedFromBackup(_ url: URL) throws -> Bool {
        var fresh = url
        fresh.removeAllCachedResourceValues()
        return try fresh.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup ?? false
    }

    // MARK: - UnifOMR v4 Chat Wallet Frames

    func testDmContactSupportsWalletFramesGate() {
        let verifiedOmr4 = DmContact(
            id: "1",
            contactLabel: "alice",
            theirPublicB58: "peer",
            mySecretB58: "sec",
            myPublicB58: "pub",
            pqPublicB64: "pq",
            nhId: "nhid1alice",
            dmEpoch: 1,
            capabilities: ["dm", "dr", "pq", "omr4"],
            signatureVerified: true
        )
        XCTAssertTrue(verifiedOmr4.supportsWalletFrames)

        let unverified = DmContact(
            id: "2",
            contactLabel: "bob",
            theirPublicB58: "peer",
            mySecretB58: "sec",
            myPublicB58: "pub",
            pqPublicB64: "pq",
            nhId: "nhid1bob",
            dmEpoch: 1,
            capabilities: ["dm", "dr", "pq", "omr4"],
            signatureVerified: false
        )
        XCTAssertFalse(unverified.supportsWalletFrames)

        let noPq = DmContact(
            id: "3",
            contactLabel: "carol",
            theirPublicB58: "peer",
            mySecretB58: "sec",
            myPublicB58: "pub",
            pqPublicB64: nil,
            nhId: "nhid1carol",
            dmEpoch: 1,
            capabilities: ["dm", "dr", "omr4"],
            signatureVerified: true
        )
        XCTAssertFalse(noPq.supportsWalletFrames)

        let noOmr4 = DmContact(
            id: "4",
            contactLabel: "dave",
            theirPublicB58: "peer",
            mySecretB58: "sec",
            myPublicB58: "pub",
            pqPublicB64: "pq",
            nhId: "nhid1dave",
            dmEpoch: 1,
            capabilities: ["dm", "dr", "pq"],
            signatureVerified: true
        )
        XCTAssertFalse(noOmr4.supportsWalletFrames)
    }

    func testReservedWalletFramesAreRejectedOnManualSendAndFilteredOnReceive() async {
        var state = Chat.State()
        let channel = state.channels[0]
        let bob = DmContact(
            id: "bob-id",
            contactLabel: "bob",
            theirPublicB58: "peer",
            mySecretB58: "sec",
            myPublicB58: "pub",
            pqPublicB64: "pq",
            nhId: "nhid1bob",
            dmEpoch: 1,
            capabilities: ["dm", "dr", "pq", "omr4"],
            signatureVerified: true
        )
        state.selectedChannel = channel
        state.dmContacts = [bob]
        state.connectionState = .connectedDirect
        let store = TestStore(initialState: state, reducer: Chat.init)
        store.exhaustivity = .off

        await store.send(.binding(.set(\.composedMessage, "  NHCLUE1:spoof")))
        await store.send(.sendMessage)
        await store.receive(.ircBridgeError(L10n.Nighthawk.Chat.Errors.messageNotSent))
        XCTAssertTrue(store.state.channelMessages[channel.name] == nil)

        await store.send(.binding(.set(\.composedMessage, "/msg bob NHPAY1:spoof")))
        await store.send(.sendMessage)
        await store.receive(.ircBridgeError(L10n.Nighthawk.Chat.Errors.messageNotSent))
        XCTAssertTrue(store.state.dmMessages[bob.id] == nil)

        await store.send(.messageReceived(Chat.State.Message(
            id: "nhmsg:0000000000000001",
            sender: "bob",
            content: "NHCLUE1:dropme",
            channel: "bob"
        )))
        await store.send(.messageReceived(Chat.State.Message(
            id: "nhmsg:0000000000000002",
            sender: "bob",
            content: "NHPAY1:publicdrop",
            channel: channel.name
        )))
        XCTAssertTrue(store.state.channelMessages[channel.name] == nil)
        XCTAssertFalse(store.state.seenEventIds.contains("nhmsg:0000000000000001"))

        await store.send(.messageReceived(Chat.State.Message(
            id: "NHMSG:ABCDEF0123456789",
            sender: "alice",
            content: "hi",
            channel: channel.name
        )))
        await store.send(.messageReceived(Chat.State.Message(
            id: "nhmsg:abcdef0123456789",
            sender: "alice",
            content: "hi",
            channel: channel.name
        )))
        XCTAssertEqual(store.state.channelMessages[channel.name]?.count, 1)
    }

    func testShareClueKeyAndPaymentNoticeActions() async {
        let bob = DmContact(
            id: "bob-id",
            contactLabel: "bob",
            theirPublicB58: "peer",
            mySecretB58: "sec",
            myPublicB58: "pub",
            pqPublicB64: "pq",
            nhId: "nhid1bob",
            dmEpoch: 1,
            capabilities: ["dm", "dr", "pq", "omr4"],
            signatureVerified: true
        )
        let pendingNotice = DarkfiPaymentNotice(
            isOutgoing: false,
            valueAtomic: 100_000_000,
            tokenId: "241vANigf1Cy3ytjM1KHXiVECxgxdK4yApddL8KcLssb",
            tokenLabel: nil,
            recipientAddress: "drk1self",
            claimedTxHash: "claimed",
            status: .pending
        )
        let queued = LockIsolated(true)
        var state = Chat.State()
        state.receiveAddress = "drk1self"
        state.dmContacts = [bob]
        state.dmMessages[bob.id] = [
            Chat.State.Message(
                id: "nhmsg:1111111111111111",
                sender: "bob",
                content: "NHPAY1:sampleframe",
                channel: "bob"
            )
        ]
        let store = TestStore(initialState: state, reducer: Chat.init) {
            $0.sdkSynchronizer.shareClueKey = { _, _ in queued.value }
            $0.sdkSynchronizer.paymentNotice = { _ in pendingNotice }
        }
        store.exhaustivity = .off

        await store.send(.shareClueKeyConfirmed(bob))
        await store.receive(.shareClueKeyFinished(L10n.Nighthawk.Chat.shareClueKeyQueued))
        XCTAssertEqual(store.state.walletFrameFeedback, L10n.Nighthawk.Chat.shareClueKeyQueued)

        queued.setValue(false)
        await store.send(.shareClueKeyConfirmed(bob))
        await store.receive(.shareClueKeyFinished(L10n.Nighthawk.Chat.shareClueKeyAlreadyShared))
        XCTAssertEqual(store.state.walletFrameFeedback, L10n.Nighthawk.Chat.shareClueKeyAlreadyShared)

        await store.send(.refreshPaymentNotices(includeTerminal: false))
        await store.receive(.paymentNoticeResolved(messageId: "nhmsg:1111111111111111", .loaded(pendingNotice)))
        XCTAssertEqual(store.state.paymentNotices["nhmsg:1111111111111111"], .loaded(pendingNotice))

        await store.send(.rescanForMissedNoticeTapped)
        await store.receive(.delegate(.rescanForMissedNotice))
    }
}

// MARK: - Restart requested before an explicit stop

private final class HeldChatRestartScheduler: Scheduler {
    typealias SchedulerTimeType = DispatchQueue.SchedulerTimeType

    private let lock = NSLock()
    private var pending: [() -> Void] = []

    var now: SchedulerTimeType { DispatchQueue.main.now }
    var minimumTolerance: SchedulerTimeType.Stride { DispatchQueue.main.minimumTolerance }

    var pendingCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return pending.count
    }

    func schedule(options: Void?, _ action: @escaping () -> Void) {
        lock.lock()
        pending.append(action)
        lock.unlock()
    }

    func schedule(
        after date: SchedulerTimeType,
        tolerance: SchedulerTimeType.Stride,
        options: Void?,
        _ action: @escaping () -> Void
    ) {
        schedule(options: options, action)
    }

    func schedule(
        after date: SchedulerTimeType,
        interval: SchedulerTimeType.Stride,
        tolerance: SchedulerTimeType.Stride,
        options: Void?,
        _ action: @escaping () -> Void
    ) -> Cancellable {
        schedule(options: options, action)
        return AnyCancellable {}
    }

    func deliverAll() {
        lock.lock()
        let actions = pending
        pending.removeAll()
        lock.unlock()
        for action in actions {
            action()
        }
    }
}

extension ChatTests {
    @MainActor
    private func makeRestartStore(
        network: LockIsolated<NighthawkSetting.PrivacyNetwork> = LockIsolated(.direct)
    ) -> TestStoreOf<Chat> {
        var initialState = Chat.State()
        initialState.connectionState = .waitingForDagSync
        let store = TestStore(initialState: initialState, reducer: Chat.init) {
            $0.userStoredPreferences.runEmbeddedDarkirc = { true }
            $0.userStoredPreferences.walletPrivacyNetwork = { network.value }
            $0.userStoredPreferences.torSocksPort = { nil }
            $0.userStoredPreferences.useEmbeddedTor = { false }
            $0.userStoredPreferences.darkircDagsCount = { 1 }
            $0.userStoredPreferences.darkircFastMode = { true }
            $0.userStoredPreferences.disableDirectConnection = { false }
            $0.continuousClock = TestClock()
            $0.darkircRuntime = DarkircRuntimeClient(
                status: { "not_running" },
                connectionPhase: { "stopped" },
                nudgePeers: {}
            )
        }
        store.exhaustivity = .off
        return store
    }

    func testRestartDeliveredAfterDisconnectLeavesChatStopped() async {
        let store = makeRestartStore()
        let scheduler = HeldChatRestartScheduler()
        var delivered: [Chat.Action] = []
        let subscription = Chat.restartNotifications(on: scheduler).sink { delivered.append($0) }
        defer { subscription.cancel() }

        DarkircDaemonManager.shared.requestRestart()
        XCTAssertEqual(scheduler.pendingCount, 1)
        XCTAssertTrue(delivered.isEmpty)

        await store.send(.disconnectTapped)
        XCTAssertEqual(store.state.connectionState, .disconnected)

        scheduler.deliverAll()
        XCTAssertEqual(delivered.count, 1)
        for action in delivered {
            await store.send(action)
        }
        XCTAssertEqual(store.state.connectionState, .disconnected)

        // A later explicit connect still works.
        await store.send(.connectTapped)
        XCTAssertEqual(store.state.connectionState, .startingDaemon)
        await store.send(.disconnectTapped)
    }

    func testRestartDeliveredAfterReconnectDoesNotRestartTheNewerConnection() async {
        let network = LockIsolated<NighthawkSetting.PrivacyNetwork>(.direct)
        let store = makeRestartStore(network: network)
        let scheduler = HeldChatRestartScheduler()
        var delivered: [Chat.Action] = []
        let subscription = Chat.restartNotifications(on: scheduler).sink { delivered.append($0) }
        defer { subscription.cancel() }

        DarkircDaemonManager.shared.requestRestart()
        XCTAssertEqual(scheduler.pendingCount, 1)

        await store.send(.disconnectTapped)
        await store.send(.connectTapped)
        XCTAssertEqual(store.state.connectionState, .startingDaemon)
        XCTAssertEqual(store.state.privacyNetwork, .direct)

        // Mark the newer connection. A stale restart would replace it with a new start
        // and read the changed preference.
        await store.send(.connectionStateChanged(.waitingForDagSync))
        network.setValue(.nym)

        scheduler.deliverAll()
        XCTAssertEqual(delivered.count, 1)
        for action in delivered {
            await store.send(action)
        }
        XCTAssertEqual(store.state.connectionState, .waitingForDagSync)
        XCTAssertEqual(store.state.privacyNetwork, .direct)

        await store.send(.disconnectTapped)
    }

    func testRestartWithoutAnInterveningStopStillStartsChat() async {
        let store = makeRestartStore()
        let scheduler = HeldChatRestartScheduler()
        var delivered: [Chat.Action] = []
        let subscription = Chat.restartNotifications(on: scheduler).sink { delivered.append($0) }
        defer { subscription.cancel() }

        await store.send(.disconnectTapped)
        DarkircDaemonManager.shared.requestRestart()
        scheduler.deliverAll()
        XCTAssertEqual(delivered.count, 1)
        for action in delivered {
            await store.send(action)
        }
        XCTAssertEqual(store.state.connectionState, .startingDaemon)
        await store.send(.disconnectTapped)
    }
}
