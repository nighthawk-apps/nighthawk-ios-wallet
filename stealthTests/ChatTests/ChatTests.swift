//
//  ChatTests.swift
//  stealthTests
//
//  Tests for Chat reducer — connection states, message sending, channel selection.
//

import XCTest
import ComposableArchitecture
import DarkfiCore
import Models
import Security
import WalletStorage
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
        XCTAssertEqual(Chat.State.ConnectionState.degraded.label, "Connection unstable")
        XCTAssertEqual(Chat.State.ConnectionState.error.label, "Not connected · tap Retry")
    }
    
    func testEmbeddedNodeStatus_Labels() {
        XCTAssertEqual(Chat.State.EmbeddedNodeStatus.notUsed.label, "Not used")
        XCTAssertEqual(Chat.State.EmbeddedNodeStatus.starting.label, "Starting…")
        XCTAssertEqual(Chat.State.EmbeddedNodeStatus.running.label, "Running")
        XCTAssertEqual(Chat.State.EmbeddedNodeStatus.waitingForPeers.label, "Finding peers…")
        XCTAssertEqual(Chat.State.EmbeddedNodeStatus.syncingDag.label, "Syncing messages…")
        XCTAssertEqual(Chat.State.EmbeddedNodeStatus.ready.label, "Ready")
        XCTAssertEqual(Chat.State.EmbeddedNodeStatus.missingBinary.label, "Chat component missing")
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
        
        await store.send(.embeddedNodeStatusChanged(.running)) { state in
            state.embeddedNodeStatus = .running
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
        _ = try await store.addContact(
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

        let other = generateDmKeypair()
        let rekeyed = try await store.addContact(
            contactLabel: "bob",
            theirPublicB58: other.publicB58,
            mySecretB58: mine.secretB58,
            myPublicB58: mine.publicB58
        )
        XCTAssertNil(rekeyed.pqPublicB64)
        XCTAssertNil(rekeyed.nhId)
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

    func testWalletSendStagesReceiptWithoutPostingBeforeBroadcast() async throws {
        ChatReceiptBook.clearAll()
        var initialState = Chat.State()
        initialState.connectionState = .connectedDirect
        let channel = initialState.channels[0]
        initialState.selectedChannel = channel

        let store = TestStore(
            initialState: initialState,
            reducer: Chat.init
        )

        await store.send(.walletSend(address: "drk1dest", amount: "2.5", memo: "coffee", tip: false))
        await store.receive(.delegate(.payInvoice(address: "drk1dest", amount: "2.5", memo: "coffee")))

        // No pending receipt should be posted to chat before broadcast!
        XCTAssertTrue(store.state.messages.isEmpty)
        XCTAssertTrue((store.state.channelMessages[channel.name] ?? []).isEmpty)

        // Simulate SendFlow broadcast marking receipt ready & Home forwarding it
        let marked = ChatReceiptBook.markBroadcasted(txId: "txid_999")
        XCTAssertEqual(marked?.receipt.phase, .broadcasted)
        XCTAssertEqual(marked?.receipt.txId, "txid_999")
        XCTAssertEqual(marked?.targetChannel, channel.name)

        let ready = try XCTUnwrap(ChatReceiptBook.consumeReadyToPost())
        let store2 = TestStore(initialState: store.state, reducer: Chat.init)
        store2.exhaustivity = .off
        await store2.send(.postBroadcastedReceipt(ready.receipt, channel: ready.targetChannel))
        let posted = try XCTUnwrap(store2.state.channelMessages[channel.name]?.last)
        let parsed = ChatReceiptCodec.parse(posted.content)
        XCTAssertEqual(parsed?.phase, .broadcasted)
        XCTAssertEqual(parsed?.txId, "txid_999")
        ChatReceiptBook.clearAll()
        ChatHistoryStore.clearAll()
        await ChatOutboxStore.shared.clearAll()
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

    func testNhCallSignalGoldenOfferMatchesRust() {
        let frame = NhCallFrame(
            kind: .offer,
            callId: "aabbccddeeff0011",
            unixS: 1_700_000_000,
            video: true,
            iceUfrag: "Ab12cd34",
            dtlsFpHex: String(repeating: "ab", count: 32)
        )
        let wire = NhCallSignal.encode(frame)
        XCTAssertEqual(
            wire,
            "NHCALL1:O|aabbccddeeff0011|1700000000|1|Ab12cd34|abababababababababababababababababababababababababababababababab"
        )
        XCTAssertEqual(NhCallSignal.decode(wire ?? "", nowUnixS: 1_700_000_010), frame)
        XCTAssertNil(NhCallSignal.decode(wire ?? "", nowUnixS: 1_700_000_100))
    }

    func testEarlyCallCandidateBufferHoldsUntilOfferAndExpires() {
        var buf = EarlyCallCandidateBuffer()
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        buf.hold(peer: "alice", callId: "aaaaaaaaaaaaaaaa", wire: "NHCALL1:C|1", now: t0)
        buf.hold(peer: "alice", callId: "aaaaaaaaaaaaaaaa", wire: "NHCALL1:C|1", now: t0)
        buf.hold(peer: "bob", callId: "aaaaaaaaaaaaaaaa", wire: "NHCALL1:C|2", now: t0)
        buf.hold(peer: "alice", callId: "bbbbbbbbbbbbbbbb", wire: "NHCALL1:C|3", now: t0)
        XCTAssertEqual(buf.take(peer: "Alice", callId: "aaaaaaaaaaaaaaaa", now: t0), ["NHCALL1:C|1"])
        XCTAssertEqual(buf.take(peer: "alice", callId: "aaaaaaaaaaaaaaaa", now: t0), [])
        XCTAssertEqual(buf.take(peer: "alice", callId: "bbbbbbbbbbbbbbbb", now: t0.addingTimeInterval(120)), [])
    }

    func testNhCallSignalGoldenIceCandidateClockSkewAndSas() {
        let cand = NhCallIceCandidate(
            callId: "aabbccddeeff0011",
            unixS: 1_700_000_000,
            candidateType: .relay,
            transport: .udp,
            address: "203.0.113.10",
            port: 3478,
            iceUfrag: "Ab12cd34",
            icePwd: "PwdToken1234567890abcd"
        )
        let wire = NhCallSignal.encodeCandidate(cand)
        XCTAssertEqual(
            wire,
            "NHCALL1:C|aabbccddeeff0011|1700000000|r|u|203.0.113.10|3478|Ab12cd34|PwdToken1234567890abcd"
        )
        XCTAssertTrue((wire?.utf8.count ?? 999) < 512)
        XCTAssertEqual(NhCallSignal.decodeCandidate(wire ?? "", nowUnixS: 1_700_000_010), cand)
        // Positive clock skew within +10s is accepted; beyond +10s is rejected.
        XCTAssertEqual(NhCallSignal.decodeCandidate(wire ?? "", nowUnixS: 1_699_999_995), cand)
        XCTAssertNil(NhCallSignal.decodeCandidate(wire ?? "", nowUnixS: 1_699_999_980))
        XCTAssertNil(NhCallSignal.decodeCandidate(wire ?? "", nowUnixS: 1_700_000_200))

        let fpA = String(repeating: "ab", count: 32)
        let fpB = String(repeating: "cd", count: 32)
        let ab = NhCallSignal.deriveSas(callId: "aabbccddeeff0011", fpA: fpA, fpB: fpB)
        let ba = NhCallSignal.deriveSas(callId: "aabbccddeeff0011", fpA: fpB, fpB: fpA)
        XCTAssertNotNil(ab)
        XCTAssertEqual(ab, ba)
        XCTAssertNil(NhCallSignal.deriveSas(callId: "aabbccddeeff0011", fpA: String(repeating: "00", count: 32), fpB: fpB))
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
            "stuns:stun.example.org"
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
            "turn:user:pass@google.com"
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
        XCTAssertEqual(NhCallIceConfig.relayCoverage([tcp]), .privacyNetworkOnly)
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
        XCTAssertTrue(mixed.prefersTurnRelay)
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
        XCTAssertFalse(strict.allowsCandidate(.host))
        XCTAssertTrue(strict.allowsCandidate(.relay))
        XCTAssertEqual(
            strict.preferredIceServers(),
            [
                "turns:turn.nighthawkapps.com:443?transport=tcp",
                "turn:turn.nighthawkapps.com:3478?transport=udp"
            ]
        )
    }

    func testExpiredCallFrameNeverRendersAsChatBubble() async {
        var initialState = Chat.State()
        let contact = DmContact(
            id: "c1",
            contactLabel: "alice",
            theirPublicB58: "4wBqpZM9xaSheZzJSMawUKKwhdpChKbZ5eu5ky4Vigw",
            mySecretB58: "4wBqpZM9xaSheZzJSMawUKKwhdpChKbZ5eu5ky4Vigw",
            myPublicB58: "4wBqpZM9xaSheZzJSMawUKKwhdpChKbZ5eu5ky4Vigw"
        )
        initialState.selectedTab = .direct
        initialState.dmContacts = [contact]
        initialState.selectedDmContact = contact

        let store = TestStore(initialState: initialState, reducer: Chat.init) {
            $0.userStoredPreferences.disableDirectConnection = { false }
        }
        let expiredOffer = Chat.State.Message(
            id: "ev-expired-1",
            sender: "alice",
            content: "NHCALL1:O|aabbccddeeff0011|1700000000|1|Ab12cd34|\(String(repeating: "ab", count: 32))",
            channel: "alice",
            isOutgoing: false
        )
        await store.send(.dmMessageReceived(contact.id, expiredOffer))
        XCTAssertTrue(store.state.messages.isEmpty)
        XCTAssertTrue((store.state.dmMessages[contact.id] ?? []).isEmpty)
        XCTAssertNil(store.state.callPhase)
    }

    func testIncomingCallOfferDeclineAndReplayGuard() async {
        var initialState = Chat.State()
        let contact = DmContact(
            id: "c1",
            contactLabel: "alice",
            theirPublicB58: "4wBqpZM9xaSheZzJSMawUKKwhdpChKbZ5eu5ky4Vigw",
            mySecretB58: "4wBqpZM9xaSheZzJSMawUKKwhdpChKbZ5eu5ky4Vigw",
            myPublicB58: "4wBqpZM9xaSheZzJSMawUKKwhdpChKbZ5eu5ky4Vigw"
        )
        initialState.selectedTab = .direct
        initialState.dmContacts = [contact]
        initialState.selectedDmContact = contact

        let store = TestStore(initialState: initialState, reducer: Chat.init) {
            $0.userStoredPreferences.disableDirectConnection = { false }
            // The offer starts a ring timeout; a test clock keeps it pending.
            $0.continuousClock = TestClock()
        }
        store.exhaustivity = .off

        let nowS = UInt64(Date().timeIntervalSince1970)
        let wire = NhCallSignal.encode(
            NhCallFrame(
                kind: .offer,
                callId: "1122334455667788",
                unixS: nowS,
                video: true,
                iceUfrag: "Peer1234",
                dtlsFpHex: String(repeating: "ab", count: 32)
            )
        )!
        let offerMsg = Chat.State.Message(
            id: "ev-offer-1",
            sender: "alice",
            content: wire,
            channel: "alice",
            isOutgoing: false
        )
        await store.send(.dmMessageReceived(contact.id, offerMsg))
        XCTAssertEqual(store.state.callPhase, .incoming)
        XCTAssertEqual(store.state.callPeer, "alice")
        XCTAssertEqual(store.state.callId, "1122334455667788")
        XCTAssertTrue(store.state.callVideo)

        // Decline call -> phase becomes ended and callId is recorded in terminatedCallIds.
        await store.send(.declineCallTapped)
        XCTAssertEqual(store.state.callPhase, .ended)
        XCTAssertTrue(store.state.terminatedCallIds.contains("1122334455667788"))

        // EventGraph replay of the same Offer MUST NOT re-ring!
        let replayOffer = Chat.State.Message(
            id: "ev-offer-2",
            sender: "alice",
            content: wire,
            channel: "alice",
            isOutgoing: false
        )
        await store.send(.dmMessageReceived(contact.id, replayOffer))
        XCTAssertEqual(store.state.callPhase, .ended)
    }

    func testCallMediaStateUpdatedMarksMediaLinkedAndDerivesSas() async {
        var initialState = Chat.State()
        initialState.callPhase = .active
        initialState.callPeer = "alice"
        initialState.callId = "0011223344556677"
        initialState.callVideo = true
        initialState.callVideoEnabled = true
        initialState.callIcePolicySummary = NhCallIceConfig.directSummary

        let store = TestStore(initialState: initialState, reducer: Chat.init)
        await store.send(.callMediaStateUpdated(callId: "0011223344556677", mediaLinked: true, sasCode: "482 193")) {
            $0.callMediaLinked = true
            $0.callSasCode = "482 193"
        }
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
            $0.userStoredPreferences.walletPrivacyNetwork = { .direct }
            $0.userStoredPreferences.torSocksPort = { nil }
            $0.userStoredPreferences.useEmbeddedTor = { false }
            $0.userStoredPreferences.darkircDagsCount = { 1 }
            $0.userStoredPreferences.darkircFastMode = { true }
            $0.userStoredPreferences.disableDirectConnection = { false }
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
            $0.userStoredPreferences.walletPrivacyNetwork = { .direct }
            $0.userStoredPreferences.torSocksPort = { nil }
            $0.userStoredPreferences.useEmbeddedTor = { false }
            $0.userStoredPreferences.darkircDagsCount = { 1 }
            $0.userStoredPreferences.darkircFastMode = { true }
            $0.userStoredPreferences.disableDirectConnection = { false }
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
        let nowS = UInt64(Date().timeIntervalSince1970)
        let candWire = NhCallSignal.encodeCandidate(
            NhCallIceCandidate(
                callId: "0011223344556677",
                unixS: nowS,
                candidateType: .relay,
                transport: .udp,
                address: "203.0.113.10",
                port: 3478,
                iceUfrag: "Ab12cd34",
                icePwd: "PwdToken1234567890abcd"
            )
        )!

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
