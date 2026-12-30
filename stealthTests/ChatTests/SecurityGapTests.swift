//
//  SecurityGapTests.swift
//  stealthTests
//
//  The nine call, identity, and session gaps from the iOS security pass.
//

import ComposableArchitecture
import DarkfiCore
import ExportSeed
import Generated
import Models
import Splash
import SwiftUI
import UserNotifications
import WalletStorage
import XCTest
@testable import App
@testable import Home

@MainActor
final class SecurityGapTests: XCTestCase {
    private let sampleKey = "4wBqpZM9xaSheZzJSMawUKKwhdpChKbZ5eu5ky4Vigw"

    override func tearDown() {
        NhRtcMediaController.shared.stop()
        super.tearDown()
    }

    /// Anyone can sign a card that says "Bob". It must not take the place of the Bob we know, and
    /// an old card of Bob must not bring back a key he has replaced.
    func testASignedCardDoesNotTakeOverAnotherContact() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("CardTakeover-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = DarkircCryptoStore(
            storageDirectory: dir,
            keychainService: "com.nighthawkapps.darkfi.test.\(UUID().uuidString)",
            keychainAccount: "test_contacts"
        )
        let mine = generateDmKeypair()
        func save(_ label: String, root: UInt8, epoch: UInt64, key: String? = nil) async throws -> DmContact {
            let identity = try XCTUnwrap(
                NighthawkIdentityBridge.deriveNhIdentity(nhidRoot: Data(repeating: root, count: 32), dmEpoch: epoch)
            )
            return try await store.addContact(
                contactLabel: label,
                theirPublicB58: key ?? identity.dmPublicKeyB58,
                mySecretB58: mine.secretB58,
                myPublicB58: mine.publicB58,
                nhId: identity.nhid,
                dmEpoch: epoch,
                signatureVerified: true
            )
        }
        func assertRefused(_ label: String, root: UInt8, epoch: UInt64, key: String? = nil, _ why: String) async {
            do {
                _ = try await save(label, root: root, epoch: epoch, key: key)
                XCTFail(why)
            } catch {
                XCTAssertEqual(error as? KeychainWriteError, .status(errSecDuplicateItem), why)
            }
        }

        let bob = try await save("Bob", root: 7, epoch: 3)
        await assertRefused("bob", root: 8, epoch: 9, "another Nighthawk ID took over the name")
        await assertRefused("Bob", root: 7, epoch: 2, "an older card brought back an old key")
        await assertRefused("Robert", root: 7, epoch: 2, "an older card was saved under another name")
        await assertRefused("Eve", root: 8, epoch: 0, key: bob.theirPublicB58, "another Nighthawk ID claimed the key")
        let contacts = await store.allContacts()
        XCTAssertEqual(contacts.map(\.theirPublicB58), [bob.theirPublicB58])

        let newer = try await save("Bob", root: 7, epoch: 4)
        XCTAssertEqual(newer.id, bob.id)
        XCTAssertNotEqual(newer.theirPublicB58, bob.theirPublicB58)
        await store.clearAll()
    }

    /// An unverified contact has only its key. Another key under the same name, signed or not, is
    /// somebody else, who must not get the contact and its messages.
    func testAnotherKeyDoesNotTakeOverAnUnverifiedContact() async throws {
        try await assertCarolIsNotReplaced(signed: true, "a signed card took over the name")
        try await assertCarolIsNotReplaced(signed: false, "an unsigned key took over the name")
    }

    private func assertCarolIsNotReplaced(signed: Bool, _ why: String) async throws {
        let service = "com.nighthawkapps.darkfi.test.\(UUID().uuidString)"
        let (store, dir) = makeContactStore(service: service)
        defer { try? FileManager.default.removeItem(at: dir) }
        let mine = generateDmKeypair()
        let carol = try await store.addContact(
            contactLabel: "Carol",
            theirPublicB58: generateDmKeypair().publicB58,
            mySecretB58: mine.secretB58,
            myPublicB58: mine.publicB58
        )
        await store.updateConversation(contactId: carol.id, lastMessage: "hello")
        NighthawkContactStore.upsert(
            NighthawkContact(id: "carol", nickname: "Carol", dmPublicKey: carol.theirPublicB58, walletAddress: "carols-address"),
            syncAddressBook: false
        )
        let queued = await ChatOutboxStore.shared.enqueue(channel: "Carol", text: "for carol")
        let contacts = await store.allContacts()
        let conversations = await store.allConversations()
        let linked = NighthawkContactStore.findByNick("Carol")

        let mallory = try signedCard(root: 8, epoch: 1)
        do {
            _ = try await store.addContact(
                contactLabel: "carol",
                theirPublicB58: mallory.key,
                mySecretB58: mine.secretB58,
                myPublicB58: mine.publicB58,
                nhId: signed ? mallory.nhid : nil,
                dmEpoch: signed ? 1 : nil,
                signatureVerified: signed
            )
            XCTFail(why)
        } catch {
            XCTAssertEqual(error as? KeychainWriteError, .status(errSecDuplicateItem), why)
        }
        let message = await startDmError(store: store, label: "carol", peer: signed ? mallory.uri : mallory.key)
        XCTAssertEqual(message, L10n.Nighthawk.Chat.NewDm.errorNameTaken, why)

        let contactsAfter = await store.allContacts()
        let conversationsAfter = await store.allConversations()
        let outbox = await ChatOutboxStore.shared.loadAll()
        XCTAssertEqual(contactsAfter, contacts, why)
        XCTAssertEqual(conversationsAfter, conversations, why)
        XCTAssertEqual(NighthawkContactStore.findByNick("Carol"), linked, why)
        XCTAssertTrue(outbox.contains { $0.id == queued }, why)
        let reloaded = DarkircCryptoStore(storageDirectory: dir, keychainService: service, keychainAccount: "test_contacts")
        let stored = await reloaded.allContacts()
        XCTAssertEqual(stored.map(\.id), [carol.id], why)
        XCTAssertEqual(stored.map(\.theirPublicB58), [carol.theirPublicB58], why)
        await ChatOutboxStore.shared.remove(id: queued)
        NighthawkContactStore.remove(nick: "Carol")
        await store.clearAll()
    }

    /// The name is not the problem when the key is the one we have: another verified contact is.
    func testAnOldCardUnderAnUnverifiedNameTellsAboutTheVerifiedContact() async throws {
        let (store, dir) = makeContactStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        let mine = generateDmKeypair()
        let old = try signedCard(root: 7, epoch: 1)
        let current = try signedCard(root: 7, epoch: 2)
        _ = try await store.addContact(
            contactLabel: "Carol",
            theirPublicB58: old.key,
            mySecretB58: mine.secretB58,
            myPublicB58: mine.publicB58
        )
        _ = try await store.addContact(
            contactLabel: "Bob",
            theirPublicB58: current.key,
            mySecretB58: mine.secretB58,
            myPublicB58: mine.publicB58,
            nhId: current.nhid,
            dmEpoch: 2,
            signatureVerified: true
        )
        for label in ["Carol", "Bob"] {
            let message = await startDmError(store: store, label: label, peer: old.uri)
            XCTAssertEqual(message, L10n.Nighthawk.Chat.NewDm.errorVerifiedConflict, label)
        }
        NighthawkContactStore.remove(nick: "Carol")
        NighthawkContactStore.remove(nick: "Bob")
        await store.clearAll()
    }

    /// The card shows who owns the key we already have, so it is the same person and the same thread.
    func testACardWithTheSameKeyVerifiesTheContactAndKeepsTheThread() async throws {
        let (store, dir) = makeContactStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        let mine = generateDmKeypair()
        let identity = try XCTUnwrap(
            NighthawkIdentityBridge.deriveNhIdentity(nhidRoot: Data(repeating: 9, count: 32), dmEpoch: 1)
        )
        let carol = try await store.addContact(
            contactLabel: "Carol",
            theirPublicB58: identity.dmPublicKeyB58,
            mySecretB58: mine.secretB58,
            myPublicB58: mine.publicB58
        )
        await store.updateConversation(contactId: carol.id, lastMessage: "hello")
        let verified = try await store.addContact(
            contactLabel: "carol",
            theirPublicB58: identity.dmPublicKeyB58,
            mySecretB58: mine.secretB58,
            myPublicB58: mine.publicB58,
            nhId: identity.nhid,
            dmEpoch: 1,
            signatureVerified: true
        )
        XCTAssertEqual(verified.id, carol.id)
        XCTAssertEqual(verified.verifiedNhId, identity.nhid)
        let conversations = await store.allConversations()
        XCTAssertEqual(conversations.map(\.lastMessageText), ["hello"])
        NighthawkContactStore.remove(nick: "carol")
        await store.clearAll()
    }

    /// Removing the contact first is how a user replaces it on purpose. The new one starts empty.
    func testAContactAddedAfterRemovalStartsANewThread() async throws {
        let (store, dir) = makeContactStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        let mine = generateDmKeypair()
        func addCarol() async throws -> DmContact {
            try await store.addContact(
                contactLabel: "Carol",
                theirPublicB58: generateDmKeypair().publicB58,
                mySecretB58: mine.secretB58,
                myPublicB58: mine.publicB58
            )
        }
        let old = try await addCarol()
        await store.updateConversation(contactId: old.id, lastMessage: "hello")
        await store.removeContact(id: old.id)
        let new = try await addCarol()
        XCTAssertNotEqual(new.id, old.id)
        let conversations = await store.allConversations()
        XCTAssertEqual(conversations.map(\.id), [new.id])
        XCTAssertNil(conversations.first?.lastMessageText)
        NighthawkContactStore.remove(nick: "Carol")
        await store.clearAll()
    }

    private func makeContactStore(
        service: String = "com.nighthawkapps.darkfi.test.\(UUID().uuidString)"
    ) -> (store: DarkircCryptoStore, dir: URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Contacts-\(UUID().uuidString)", isDirectory: true)
        return (DarkircCryptoStore(storageDirectory: dir, keychainService: service, keychainAccount: "test_contacts"), dir)
    }

    private struct SignedCard {
        let uri: String
        let key: String
        let nhid: String
    }

    private func signedCard(root: UInt8, epoch: UInt64) throws -> SignedCard {
        let nhidRoot = Data(repeating: root, count: 32)
        let identity = try XCTUnwrap(NighthawkIdentityBridge.deriveNhIdentity(nhidRoot: nhidRoot, dmEpoch: epoch))
        let uri = NighthawkIdentityBridge.formatContactCard(
            nhidRoot: nhidRoot,
            nhid: identity.nhid,
            dmPublicKeyB58: identity.dmPublicKeyB58,
            dmEpoch: epoch
        )
        XCTAssertEqual(NighthawkIdentityBridge.parseContactCard(uri)?.signatureVerified, true)
        return SignedCard(uri: uri, key: identity.dmPublicKeyB58, nhid: identity.nhid)
    }

    /// Taps "Start DM" for `peer` and returns the error on the sheet.
    private func startDmError(store: DarkircCryptoStore, label: String, peer: String) async -> String? {
        let mine = generateDmKeypair()
        var state = NewDmConversation.State(initialPeerPublicKey: peer)
        state.contactLabel = label
        state.mySecretKey = mine.secretB58
        state.myPublicKey = mine.publicB58
        let sheet = TestStore(initialState: state) { NewDmConversation(cryptoStore: store) }
        sheet.exhaustivity = .off(showSkippedAssertions: false)
        await sheet.send(.startDmTapped)
        await sheet.finish()
        await sheet.skipReceivedActions(strict: false)
        return sheet.state.errorMessage
    }

    func testLockAfterCallWhenAwayThresholdElapsed() {
        WalletSessionAuth.setAuthenticated(true)
        var state = AppReducer.State()
        state.splash.phase = .active
        state.splash.lastInactiveTime = Date().addingTimeInterval(-(11 * 60))
        state.path.append(AppReducer.Path.State.home(HomeTestSupport.makeState()))

        let locked = AppReducer.lockIfCallEndedPastThreshold(
            state: &state,
            wasLive: true,
            live: false,
            authLockEnabled: true,
            now: Date()
        )
        XCTAssertTrue(locked)
        XCTAssertTrue(state.path.isEmpty)
        XCTAssertFalse(WalletSessionAuth.isAuthenticated)

        WalletSessionAuth.setAuthenticated(true)
        var recent = AppReducer.State()
        recent.splash.phase = .active
        recent.splash.lastInactiveTime = Date().addingTimeInterval(-(9 * 60))
        recent.path.append(AppReducer.Path.State.home(HomeTestSupport.makeState()))
        let stayedOpen = AppReducer.lockIfCallEndedPastThreshold(
            state: &recent,
            wasLive: true,
            live: false,
            authLockEnabled: true,
            now: Date()
        )
        XCTAssertFalse(stayedOpen)
        XCTAssertEqual(recent.path.count, 1)
        XCTAssertTrue(WalletSessionAuth.isAuthenticated)

        var stillLive = recent
        let ignored = AppReducer.lockIfCallEndedPastThreshold(
            state: &stillLive,
            wasLive: true,
            live: true,
            authLockEnabled: true,
            now: Date()
        )
        XCTAssertFalse(ignored)
        XCTAssertEqual(stillLive.path.count, 1)
    }

    /// A call that rings held the lock off, and the wallet was open for whoever had the phone.
    func testARingingCallDoesNotHoldTheLockOff() async {
        for (phase, staysOpen) in [(Chat.State.CallPhase.incoming, false), (.active, true)] {
            var home = HomeTestSupport.makeState()
            home.chat.callPhase = phase
            var state = AppReducer.State()
            state.splash.phase = .background
            state.splash.lastInactiveTime = Date().addingTimeInterval(-(11 * 60))
            state.path.append(AppReducer.Path.State.home(home))
            let store = TestStore(initialState: state, reducer: AppReducer.init) {
                $0.date = .constant(Date())
                $0.userStoredPreferences.areBiometricsEnabled = { true }
            }
            store.exhaustivity = .off(showSkippedAssertions: false)
            await store.send(.scenePhaseChanged(.active))
            XCTAssertEqual(!store.state.path.isEmpty, staysOpen, "\(phase)")
        }
    }

    /// The history file was cut to its limit, the thread on the screen was not.
    func testAThreadKeepsOnlyItsNewestMessages() {
        let messages = (0..<ChatHistoryStore.maxPerThread + 3).map { index in
            Chat.State.Message(id: "\(index)", sender: "alice", content: "\(index)", channel: "alice", timestamp: Date(), isOutgoing: false)
        }
        let kept = ChatHistoryStore.capped(messages)
        XCTAssertEqual(kept.count, ChatHistoryStore.maxPerThread)
        XCTAssertEqual(kept.first?.id, "3")
        XCTAssertEqual(kept.last?.id, messages.last?.id)
    }

    func testAnExportLeftBehindIsDeletedAtLaunch() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Export-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        for name in ["encrypted_seed_1.pdf", "photo.jpg"] {
            try Data("x".utf8).write(to: dir.appendingPathComponent(name))
        }
        ExportSeedFile.deleteLeftovers(in: dir)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), ["photo.jpg"])
    }

    func testUnsignedContactUriDropsIdentityClaims() {
        let spoof = "nighthawk://contact?nick=Ada&id=nhid1spoof&k=\(sampleKey)&cap=pq&epoch=4"
        let card = NighthawkIdentityBridge.parseContactCard(spoof)
        XCTAssertEqual(card?.dmPublicKeyB58, sampleKey)
        XCTAssertNil(card?.nhid)
        XCTAssertNil(card?.nickname)
        XCTAssertNil(card?.dmEpoch)
        XCTAssertNil(card?.pqPublicB64)
        XCTAssertEqual(card?.capabilities, ["dm"])
        XCTAssertEqual(card?.signatureVerified, false)
        let bare = NighthawkIdentityBridge.formatContactCard(
            nhid: "nhid1spoof",
            dmPublicKeyB58: sampleKey,
            nickname: "Ada"
        )
        XCTAssertEqual(bare, sampleKey)
        XCTAssertFalse(bare.contains("nighthawk://contact"))
    }

    func testIceRelayParsingAndKeychainStorage() {
        XCTAssertTrue(NhCallIceConfig.isPlainUdpTurn("turn:relay.example:3478"))
        XCTAssertTrue(NhCallIceConfig.isPlainUdpTurn("turn:relay.example:3478?transport=udp#transport=tls"))
        XCTAssertFalse(NhCallIceConfig.isPlainUdpTurn("turn:relay.example:3478?transport=tcp"))
        XCTAssertFalse(NhCallIceConfig.isPlainUdpTurn("turn:relay.example:3478?transport=tls"))
        XCTAssertFalse(NhCallIceConfig.isPlainUdpTurn("turn:relay.example:3478?transport=tls#frag"))
        XCTAssertFalse(NhCallIceConfig.isPlainUdpTurn("turns:relay.example:443"))
        // The call engine splits at the last "@" and dials this host, so the check must see it.
        XCTAssertEqual(
            NhCallIceConfig.extractHost("turn:turn.example.org:3478?x=@evil.example"),
            "evil.example"
        )
        XCTAssertEqual(
            NhCallIceConfig.extractHost("turns:user:pa/ss+w=@turn.example.org:443?transport=tcp"),
            "turn.example.org"
        )
        XCTAssertTrue(NhCallIceConfig.isProhibitedUri("stun:stun.l.google.com:19302?x=@safe.example"))
        XCTAssertTrue(NhCallIceConfig.isProhibitedUri("stun:stun.l.google.com/@safe.example"))
        XCTAssertFalse(NhCallIceConfig.isProhibitedUri("stun:stun.example.org:19302"))

        let defaults = UserDefaults.standard
        let iceKey = "nighthawk.rtc.iceServers"
        let previousPlain = defaults.object(forKey: iceKey)
        let previousIce = ChatSecureStorage().rtcIceServers
        defer {
            restore(iceKey, previousPlain)
            ChatSecureStorage().setRtcIceServers(previousIce)
        }

        NhCallIceConfig.setStoredServers(["turn:relay.example:3478"])
        XCTAssertNil(defaults.string(forKey: iceKey))
        XCTAssertEqual(NhCallIceConfig.storedServers(), ["turn:relay.example:3478"])

        ChatSecureStorage().setRtcIceServers(nil)
        defaults.set("turn:legacy.example:3478", forKey: iceKey)
        XCTAssertEqual(NhCallIceConfig.storedServers(), ["turn:legacy.example:3478"])
        XCTAssertNil(defaults.string(forKey: iceKey))
    }

    func testEditingContactKeyClearsVerifiedCard() async {
        var initial = ChatSettings.AddContactDialog.State()
        initial.theirPublicKey = "oldkey"
        initial.theirNhId = "nhid1stale"
        initial.theirPqPublicB64 = "cGtx"
        initial.theirDmEpoch = 7
        initial.theirCapabilities = ["dm", "pq", "rtc-audio"]
        initial.theirSignatureVerified = true
        let store = TestStore(initialState: initial, reducer: ChatSettings.AddContactDialog.init)
        await store.send(.binding(.set(\.theirPublicKey, sampleKey))) {
            $0.theirPublicKey = self.sampleKey
            $0.theirNhId = nil
            $0.theirPqPublicB64 = nil
            $0.theirDmEpoch = nil
            $0.theirCapabilities = []
            $0.theirSignatureVerified = false
        }
    }

    private let firstAddress = "fRGoBKrJuxKutPqQVGu6Mpp94uEREg6yDG9MZponXoJ1KzMGEeSAtjxm"
    private let secondAddress = "fWnYMrPf2ACXemapSZtZUxsAwPXReYu9U5b2Nic2rEU4VS17EogCweNY"

    private func makeContactDialog() -> TestStoreOf<ChatSettings.AddContactDialog> {
        let store = TestStore(initialState: .init(), reducer: ChatSettings.AddContactDialog.init)
        store.exhaustivity = .off
        return store
    }

    private func scan(_ card: String, into store: TestStoreOf<ChatSettings.AddContactDialog>) async {
        await store.send(.binding(.set(\.inviteUriInput, card)))
        await store.send(.parseInviteUriTapped)
    }

    /// A signed card names a key and never an address. A `drk:` code gives the address.
    private func signedCard(root: UInt8) throws -> (uri: String, key: String) {
        let nhidRoot = Data(repeating: root, count: 32)
        let key = try XCTUnwrap(NighthawkIdentityBridge.deriveNhIdentity(nhidRoot: nhidRoot)).dmPublicKeyB58
        let uri = NighthawkIdentityBridge.formatContactCard(nhidRoot: nhidRoot, dmPublicKeyB58: key)
        XCTAssertTrue(uri.hasPrefix("nighthawk://card?"))
        return (uri, key)
    }

    /// The address of one person must not stay with the key of another: payments would go wrong.
    func testEditingContactKeyClearsTheScannedAddress() async throws {
        let store = makeContactDialog()
        await scan(try signedCard(root: 7).uri, into: store)
        await scan("drk:\(firstAddress)?amount=1.5", into: store)
        XCTAssertEqual(store.state.walletAddress, firstAddress)
        // The text field writes the same value back when it gets the focus.
        await store.send(.binding(.set(\.walletAddress, firstAddress)))
        await store.send(.binding(.set(\.theirPublicKey, sampleKey)))
        XCTAssertEqual(store.state.walletAddress, "", "the scanned address stayed with another key")
    }

    func testScanningACardWithoutAddressClearsTheScannedAddress() async throws {
        let bob = try signedCard(root: 8)
        for (card, key) in [(bob.uri, bob.key), ("nighthawk://contact?k=\(sampleKey)", sampleKey)] {
            let store = makeContactDialog()
            await scan(try signedCard(root: 7).uri, into: store)
            await scan("drk:\(firstAddress)", into: store)
            XCTAssertEqual(store.state.walletAddress, firstAddress)
            await scan(card, into: store)
            XCTAssertEqual(store.state.theirPublicKey, key)
            XCTAssertEqual(store.state.walletAddress, "", "the scanned address stayed with another card")
        }
    }

    func testASecondScannedAddressReplacesTheFirst() async {
        let store = makeContactDialog()
        await scan("drk:\(firstAddress)", into: store)
        await scan("darkfi:\(secondAddress)", into: store)
        XCTAssertEqual(store.state.walletAddress, secondAddress)
    }

    func testATypedAddressStaysWithTheContact() async throws {
        for scannedFirst in [false, true] {
            let store = makeContactDialog()
            if scannedFirst { await scan("drk:\(firstAddress)", into: store) }
            await store.send(.binding(.set(\.walletAddress, secondAddress)))
            await store.send(.binding(.set(\.theirPublicKey, sampleKey)))
            XCTAssertEqual(store.state.walletAddress, secondAddress)
            await scan(try signedCard(root: 7).uri, into: store)
            XCTAssertEqual(store.state.walletAddress, secondAddress)
        }
    }

    func testAnInvalidInviteKeepsTheScannedAddress() async {
        let store = makeContactDialog()
        await scan("drk:\(firstAddress)", into: store)
        await scan("nighthawk://card?id=nhid1broken", into: store)
        XCTAssertEqual(store.state.errorMessage, L10n.Nighthawk.SettingsTab.ChatSettings.errorInvalidInvite)
        XCTAssertEqual(store.state.walletAddress, firstAddress)
    }

    /// A blank field after a failed Add would save the contact without its address on the next try.
    func testAFailedAddKeepsTheScannedAddress() async {
        var initial = ChatSettings.State()
        initial.addContactDialog = .init()
        let store = TestStore(initialState: initial, reducer: ChatSettings.init)
        store.exhaustivity = .off
        for card in ["nighthawk://contact?k=\(sampleKey)", "drk:\(firstAddress)"] {
            await store.send(.addContactDialog(.presented(.binding(.set(\.inviteUriInput, card)))))
            await store.send(.addContactDialog(.presented(.parseInviteUriTapped)))
        }
        await store.send(.addContactDialog(.presented(.addTapped)))
        XCTAssertEqual(
            store.state.addContactDialog?.errorMessage,
            L10n.Nighthawk.SettingsTab.ChatSettings.errorInvalidNick
        )
        XCTAssertEqual(store.state.addContactDialog?.walletAddress, firstAddress)
    }

    func testOutboxCapsAwaitingAckAndKeepsFailedIdDistinct() async {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("outbox-\(UUID().uuidString).enc")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = ChatOutboxStore(fileURL: url)
        let optimistic = "local-abc"
        XCTAssertEqual(ChatDeliveryLabel.failedOutboxId(optimistic), "failed-local-abc")
        XCTAssertEqual(ChatDeliveryLabel.failedOutboxId("failed-local-abc"), "failed-local-abc")

        let queued = await store.enqueue(id: optimistic, channel: "alice", text: "offline")
        XCTAssertEqual(queued, optimistic)
        let failedId = await store.enqueue(
            id: ChatDeliveryLabel.failedOutboxId(optimistic),
            channel: "alice",
            text: "online-failed"
        )
        XCTAssertEqual(failedId, "failed-local-abc")
        await store.remove(id: failedId)
        await store.remove(id: optimistic)
        let afterRetry = await store.loadAll()
        XCTAssertTrue(afterRetry.isEmpty)

        for index in 0..<201 {
            await store.trackAwaitingAck(
                id: "ack-\(index)",
                channel: "alice",
                text: "m",
                deliveryId: "d-\(index)",
                nextAttemptAt: Date()
            )
        }
        let kept = await store.loadAll()
        XCTAssertEqual(kept.count, 200)
        XCTAssertFalse(kept.contains { $0.id == "ack-0" })
        XCTAssertTrue(kept.contains { $0.id == "ack-200" })

        // It was sent, so it must not turn into a failed message that invites a second send.
        let sent = await store.loadEvicted()
        XCTAssertTrue(sent.isEmpty)

        // A message already shown as failed makes room before one still in flight.
        await store.updateDelivery(id: "ack-50", delivery: "failed")
        await store.enqueue(id: "local-new", channel: "alice", text: "m")
        let pending = await store.loadAll()
        XCTAssertFalse(pending.contains { $0.id == "ack-50" })
        XCTAssertTrue(pending.contains { $0.id == "ack-1" })
        let quiet = await store.loadEvicted()
        XCTAssertTrue(quiet.isEmpty)
    }

    /// A message typed offline and dropped over the cap was never sent. It is reported
    /// once, also when the app restarts before that.
    func testDroppedUnsentMessageIsReportedAfterRestart() async throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("outbox-\(UUID().uuidString).enc")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = ChatOutboxStore(fileURL: url)
        for index in 0...ChatOutboxStore.maxRecords {
            await store.enqueue(id: "queued-\(index)", channel: "alice", text: "m")
        }
        ChatEncryptedFileStore.diskQueue.sync {}

        let restarted = ChatOutboxStore(fileURL: url)
        let kept = await restarted.loadAll()
        XCTAssertEqual(kept.count, ChatOutboxStore.maxRecords)
        let failed = LockIsolated<[String]>([])
        let send = Send<Chat.Action> { action in
            if case let .markOutgoingFailed(id, _) = action { failed.withValue { $0.append(id) } }
        }
        for record in kept { await restarted.remove(id: record.id) }
        await Chat.flushOutbox(nick: "me", send: send, outbox: restarted)
        await Chat.flushOutbox(nick: "me", send: send, outbox: restarted)
        XCTAssertEqual(failed.value, ["queued-0"])
    }

    /// With no chat open to report them, dropped-message stubs stay bounded too.
    func testEvictedStubsAreCapped() async {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("outbox-\(UUID().uuidString).enc")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = ChatOutboxStore(fileURL: url)
        for index in 0..<(3 * ChatOutboxStore.maxRecords) {
            await store.enqueue(id: "queued-\(index)", channel: "alice", text: "m")
        }
        let evicted = await store.loadEvicted()
        XCTAssertEqual(evicted.count, ChatOutboxStore.maxRecords)
        XCTAssertEqual(evicted.last?.id, "queued-\(2 * ChatOutboxStore.maxRecords - 1)")
        XCTAssertTrue(evicted.allSatisfy { $0.text.isEmpty })
    }

    /// One DM that cannot be resent must not hold back the others.
    func testOneFailedResendDoesNotStopTheOutbox() async {
        struct Refused: Error {}
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("outbox-\(UUID().uuidString).enc")
        defer { try? FileManager.default.removeItem(at: url) }
        let outbox = ChatOutboxStore(fileURL: url)
        for index in 1...4 {
            await outbox.trackAwaitingAck(
                id: "id-\(index)",
                channel: "alice",
                text: "m",
                deliveryId: "d-\(index)",
                nextAttemptAt: index <= 3 ? .distantPast : .distantFuture
            )
        }

        let resent = LockIsolated<[String]>([])
        await Chat.flushOutbox(nick: "me", send: Send<Chat.Action> { _ in }, outbox: outbox) { _, _, _, deliveryId in
            if deliveryId == "d-1" { throw Refused() }
            resent.withValue { $0.append(deliveryId) }
        }
        XCTAssertEqual(resent.value, ["d-2", "d-3"])
    }

    /// A contact that could not be stored must not be listed, and the dialog says why.
    func testContactThatCannotBeSavedIsNotListed() async {
        var dialog = ChatSettings.AddContactDialog.State()
        dialog.contactNick = "Mallory"
        dialog.mySecretKey = sampleKey
        dialog.theirPublicKey = sampleKey
        dialog.theirPqPublicB64 = "not-a-key"
        dialog.theirSignatureVerified = true
        var initial = ChatSettings.State()
        initial.addContactDialog = dialog
        let store = TestStore(initialState: initial, reducer: ChatSettings.init)
        await store.send(.addContactDialog(.presented(.addTapped))) {
            $0.addContactDialog?.isSaving = true
        }
        await store.receive(.contactSaveFailed(L10n.Nighthawk.Chat.NewDm.errorSaveKeychain)) {
            $0.addContactDialog?.isSaving = false
            $0.addContactDialog?.errorMessage = L10n.Nighthawk.Chat.NewDm.errorSaveKeychain
        }
        XCTAssertTrue(store.state.encryptedContacts.isEmpty)
    }

    /// The wait after wrong PINs is shown in the phone's language and never rounded down.
    func testPinLockoutCountdownFollowsTheLanguage() {
        let german = Locale(identifier: "de_DE")
        let english = Locale(identifier: "en_US")
        XCTAssertEqual(SecurityPinStore.lockoutCountdown(seconds: 1, locale: english), "1 second")
        XCTAssertEqual(SecurityPinStore.lockoutCountdown(seconds: 61, locale: english), "2 minutes")
        XCTAssertEqual(SecurityPinStore.lockoutCountdown(seconds: 45, locale: german), "45 Sekunden")
        XCTAssertEqual(SecurityPinStore.lockoutCountdown(seconds: 3600, locale: german), "60 Minuten")
    }

    /// The chat's store holds the contacts. A contact deleted in the chat leaves the settings too.
    func testSettingsListTheContactsTheChatHas() async {
        let kept = DmContact(
            id: "alice-id",
            contactLabel: "Alice",
            theirPublicB58: sampleKey,
            mySecretB58: sampleKey,
            myPublicB58: sampleKey
        )
        let deleted = DmContact(
            id: "bob-id",
            contactLabel: "Bob",
            theirPublicB58: sampleKey,
            mySecretB58: sampleKey,
            myPublicB58: sampleKey
        )
        var initial = ChatSettings.State()
        initial.encryptedContacts = [.init(deleted)]
        let oldCopyDeleted = LockIsolated(false)
        let store = TestStore(initialState: initial, reducer: ChatSettings.init) {
            $0.userStoredPreferences.deleteOldContactsCopy = { oldCopyDeleted.setValue(true) }
        }
        await store.send(.syncDmContacts([kept])) {
            $0.encryptedContacts = [.init(kept)]
        }
        XCTAssertTrue(oldCopyDeleted.value)
    }

    /// A second Add tap while the first save runs starts no second save.
    func testAddContactTapWhileSavingStartsNothing() async {
        var dialog = ChatSettings.AddContactDialog.State()
        dialog.contactNick = "Alice"
        dialog.mySecretKey = sampleKey
        dialog.theirPublicKey = sampleKey
        dialog.isSaving = true
        var initial = ChatSettings.State()
        initial.addContactDialog = dialog
        let store = TestStore(initialState: initial, reducer: ChatSettings.init)
        // No state change and no effect: TestStore fails on either.
        await store.send(.addContactDialog(.presented(.addTapped)))
    }

    func testCallAnswerRequiresAuthenticationAndGenericLockscreen() {
        let previousLock = ChatNotificationPolicy.isAppLocked
        let previousAuth = WalletSessionAuth.isAuthenticated
        defer {
            ChatNotificationPolicy.isAppLocked = previousLock
            WalletSessionAuth.setAuthenticated(previousAuth)
        }

        XCTAssertEqual(ChatNotificationPolicy.lockscreenText, L10n.Nighthawk.Notifications.newPrivateMessage)
        let options = ChatNotificationRouter.callAnswerOptions()
        XCTAssertTrue(options.contains(.authenticationRequired))
        XCTAssertTrue(options.contains(.foreground))

        ChatNotificationPolicy.isAppLocked = { true }
        XCTAssertEqual(ChatNotificationRouter.resolvedPendingCallAction(.answer), .open)
        ChatNotificationPolicy.isAppLocked = { false }
        XCTAssertEqual(ChatNotificationRouter.resolvedPendingCallAction(.answer), .answer)
        XCTAssertEqual(ChatNotificationRouter.resolvedPendingCallAction(.decline), .decline)
        ChatNotificationPolicy.isAppLocked = { throw NSError(domain: "security-gap", code: 1) }
        XCTAssertTrue(ChatNotificationPolicy.appLocked())

        var biometrics = false
        ChatNotificationPolicy.installSessionLock(biometricsEnabled: { biometrics })
        let pinSet = SecurityPinStore.isPinSet()
        WalletSessionAuth.setAuthenticated(false)
        XCTAssertEqual(ChatNotificationPolicy.appLocked(), pinSet)
        // Face ID with no PIN is still a lock: Answer must not join before the unlock.
        biometrics = true
        XCTAssertTrue(ChatNotificationPolicy.appLocked())
        XCTAssertEqual(ChatNotificationRouter.resolvedPendingCallAction(.answer), .open)
        WalletSessionAuth.setAuthenticated(true)
        XCTAssertFalse(ChatNotificationPolicy.appLocked())
        XCTAssertEqual(ChatNotificationRouter.resolvedPendingCallAction(.answer), .answer)
    }

    func testAnswerAfterLongBackgroundIsBlockedBeforeTheSceneTurnsActive() {
        let previousLock = ChatNotificationPolicy.isAppLocked
        let previousAuth = WalletSessionAuth.isAuthenticated
        defer {
            WalletSessionAuth.markForegrounded(now: .distantPast)
            ChatNotificationPolicy.isAppLocked = previousLock
            WalletSessionAuth.setAuthenticated(previousAuth)
        }
        ChatNotificationPolicy.installSessionLock(biometricsEnabled: { true })
        let now = Date()

        // Unlocked, then away for 11 minutes. The notification delegate runs before the
        // reducer sees `.active`, so the session flag alone must already read as locked.
        WalletSessionAuth.markForegrounded(now: now)
        WalletSessionAuth.setAuthenticated(true)
        WalletSessionAuth.markBackgrounded(at: now.addingTimeInterval(-(11 * 60)))
        XCTAssertFalse(WalletSessionAuth.isAuthenticated(now: now))
        XCTAssertEqual(ChatNotificationRouter.resolvedPendingCallAction(.answer), .open)

        // A later background stamp (a call answered while away) does not restart the timer.
        WalletSessionAuth.markBackgrounded(at: now)
        XCTAssertFalse(WalletSessionAuth.isAuthenticated(now: now))

        // Coming back clears the away time but keeps the session dropped until unlock.
        WalletSessionAuth.markForegrounded(now: now)
        XCTAssertFalse(WalletSessionAuth.isAuthenticated(now: now))

        // A short trip away keeps the session.
        WalletSessionAuth.setAuthenticated(true)
        WalletSessionAuth.markBackgrounded(at: now.addingTimeInterval(-(9 * 60)))
        XCTAssertTrue(WalletSessionAuth.isAuthenticated(now: now))
        XCTAssertEqual(ChatNotificationRouter.resolvedPendingCallAction(.answer), .answer)
        WalletSessionAuth.markForegrounded(now: now)
        XCTAssertTrue(WalletSessionAuth.isAuthenticated(now: now))
    }

    func testBiometricsOnlyWalletCountsAsLocked() {
        XCTAssertTrue(ChatNotificationPolicy.sessionLocked(pinSet: false, biometricsEnabled: true, authenticated: false))
        XCTAssertTrue(ChatNotificationPolicy.sessionLocked(pinSet: true, biometricsEnabled: false, authenticated: false))
        XCTAssertFalse(ChatNotificationPolicy.sessionLocked(pinSet: false, biometricsEnabled: false, authenticated: false))
        XCTAssertFalse(ChatNotificationPolicy.sessionLocked(pinSet: true, biometricsEnabled: true, authenticated: true))
    }

    func testWalletWipeClearsCallAndChatSecrets() {
        let defaults = UserDefaults.standard
        let iceKey = "nighthawk.rtc.iceServers"
        let allowKey = "nighthawk.rtc.allowDirectP2p"
        let relayKey = NhCallIceConfig.relayOverNetworkDefaultsKey
        let threadKey = "nighthawk.pendingChatThread"
        let callKey = "nighthawk.pendingCallAction"
        let peerKey = "nighthawk.pendingCallPeer"
        let cardKey = "nighthawk.pendingContactCard"
        let deliveredKey = "nighthawk.chat.deliveredIds"
        let previousIce = ChatSecureStorage().rtcIceServers
        let previousAllow = defaults.object(forKey: allowKey)
        let previousRelay = defaults.object(forKey: relayKey)
        let previousPlain = defaults.object(forKey: iceKey)
        let previousThread = defaults.object(forKey: threadKey)
        let previousCall = defaults.object(forKey: callKey)
        let previousPeer = defaults.object(forKey: peerKey)
        let previousCard = defaults.object(forKey: cardKey)
        let previousDelivered = defaults.object(forKey: deliveredKey)
        let previousAuth = WalletSessionAuth.isAuthenticated
        defer {
            ChatSecureStorage().setRtcIceServers(previousIce)
            restore(allowKey, previousAllow)
            restore(relayKey, previousRelay)
            restore(iceKey, previousPlain)
            restore(threadKey, previousThread)
            restore(callKey, previousCall)
            restore(peerKey, previousPeer)
            restore(cardKey, previousCard)
            restore(deliveredKey, previousDelivered)
            WalletSessionAuth.setAuthenticated(previousAuth)
        }

        NhCallIceConfig.setStoredServers(["turn:wipe.example:3478"])
        defaults.set("turn:plain.example:3478", forKey: iceKey)
        defaults.set(true, forKey: allowKey)
        defaults.set(true, forKey: relayKey)
        defaults.set("alice", forKey: threadKey)
        defaults.set("answer", forKey: callKey)
        defaults.set("alice", forKey: peerKey)
        ContactCardHandoff.offer(sampleKey)
        ChatDeliveryStore.markDelivered("delivery-wipe")
        WalletSessionAuth.setAuthenticated(true)

        ChatSessionWipe.eraseCallAndChatSecrets()

        XCTAssertNil(ChatSecureStorage().rtcIceServers)
        XCTAssertNil(defaults.string(forKey: iceKey))
        XCTAssertFalse(defaults.bool(forKey: allowKey))
        XCTAssertFalse(defaults.bool(forKey: relayKey))
        XCTAssertNil(defaults.string(forKey: threadKey))
        XCTAssertNil(defaults.string(forKey: callKey))
        XCTAssertNil(defaults.string(forKey: peerKey))
        XCTAssertNil(ContactCardHandoff.take())
        XCTAssertTrue(ChatDeliveryStore.load().isEmpty)
        XCTAssertFalse(WalletSessionAuth.isAuthenticated)
        XCTAssertFalse(NhRtcMediaController.shared.hasActiveCall)
    }

    private func restore(_ key: String, _ previous: Any?) {
        if let previous {
            UserDefaults.standard.set(previous, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}

/// Relayed calls must hand the in-process proxy's RFC 1929 credentials to the RTC engine.
final class RelayProxyAuthTests: XCTestCase {
    private let json = #"{"username":"u-123","password":"p-456"}"#

    func testRelayedCallCarriesTheProxyCredentials() {
        let auth = NhRtcProxyAuth.forRelay(port: 9050, readJson: { self.json })
        XCTAssertEqual(auth, NhRtcProxyAuth(username: "u-123", password: "p-456"))
    }

    func testPlainUdpCallNeverReadsTheCredentials() {
        var read = false
        let auth = NhRtcProxyAuth.forRelay(port: nil, readJson: {
            read = true
            return self.json
        })
        XCTAssertNil(auth)
        XCTAssertFalse(read)
    }

    /// External Tor (Orbot, `useEmbeddedTor` off) must not receive blackhawk's credentials:
    /// a no-auth proxy would refuse them, and the static username defeats call isolation.
    func testExternalTorNeverReceivesTheInProcessCredentials() {
        let cfg = NhCallIceConfig(relaySocksPort: 9150, relaySocksUseInProcessAuth: false)
        var read = false
        let auth = NhRtcProxyAuth.forRelay(
            port: cfg.relaySocksPort,
            inProcessProxy: cfg.relaySocksUseInProcessAuth,
            readJson: {
                read = true
                return self.json
            }
        )
        XCTAssertNil(auth)
        XCTAssertFalse(read)
        XCTAssertTrue(cfg.requiresTurnRelay)
    }

    func testMissingOrBlankCredentialsStayMissing() {
        XCTAssertNil(NhRtcProxyAuth.parse(""))
        XCTAssertNil(NhRtcProxyAuth.parse(#"{"username":"","password":"p"}"#))
        XCTAssertNil(NhRtcProxyAuth.parse(#"{"username":"u"}"#))
    }

    func testDescriptionNeverShowsTheSecret() {
        let auth = NhRtcProxyAuth(username: "u-123", password: "p-456")
        for text in [String(describing: auth), String(reflecting: auth), "\(auth)"] {
            XCTAssertFalse(text.contains("p-456"), text)
            XCTAssertFalse(text.contains("u-123"), text)
        }
    }
}

/// Regression tests for the December 2026 iOS audit findings (IOS-01 through IOS-09).
@MainActor
final class AuditRegressionTests: XCTestCase {
    private let sampleKey = "4wBqpZM9xaSheZzJSMawUKKwhdpChKbZ5eu5ky4Vigw"

    override func tearDown() {
        NhRtcMediaController.shared.stop()
        super.tearDown()
    }

    // MARK: - IOS-01: Fast-ACK race must not requeue or resend delivered DMs

    func testFastAckRaceDoesNotRequeueOrResendDeliveredDm() async throws {
        let previousDelivered = UserDefaults.standard.object(forKey: "nighthawk.chat.deliveredIds")
        defer {
            if let previousDelivered {
                UserDefaults.standard.set(previousDelivered, forKey: "nighthawk.chat.deliveredIds")
            } else {
                UserDefaults.standard.removeObject(forKey: "nighthawk.chat.deliveredIds")
            }
        }
        ChatDeliveryStore.clearAll()

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("outbox-fast-ack-\(UUID().uuidString).enc")
        defer { try? FileManager.default.removeItem(at: url) }
        let outbox = ChatOutboxStore(fileURL: url)

        // 1. Offline queued DM sent and ACKed via ChatDeliveryStore before trackAwaitingAck runs.
        _ = await outbox.enqueue(id: "queued-fast-1", channel: "alice", text: "fast ack")
        ChatDeliveryStore.markDelivered("deliv-fast-1")
        await Chat.trackAwaitingAck(
            id: "queued-fast-1",
            channel: "alice",
            text: "fast ack",
            deliveryId: "deliv-fast-1",
            outbox: outbox
        )
        let afterStoreAck = await outbox.loadAll()
        XCTAssertTrue(afterStoreAck.isEmpty, "Fast-ACKed DM must not stay queued or awaiting_ack")

        // 2. removeByDeliveryId arrived in the actor before trackAwaitingAck ran (even before UserDefaults).
        await outbox.removeByDeliveryId("deliv-fast-2")
        await outbox.trackAwaitingAck(
            id: "local-fast-2",
            channel: "alice",
            text: "actor race",
            deliveryId: "deliv-fast-2",
            nextAttemptAt: .distantPast
        )
        let afterActorAck = await outbox.loadAll()
        XCTAssertTrue(afterActorAck.isEmpty, "In-actor acknowledged deliveryId must not be re-inserted")

        // 3. flushOutbox must skip and purge a due record whose deliveryId was already acknowledged.
        await outbox.trackAwaitingAck(
            id: "local-due-3",
            channel: "alice",
            text: "already delivered",
            deliveryId: "deliv-due-3",
            nextAttemptAt: .distantPast
        )
        ChatDeliveryStore.markDelivered("deliv-due-3")
        let resent = LockIsolated<[String]>([])
        await Chat.flushOutbox(nick: "me", send: Send<Chat.Action> { _ in }, outbox: outbox) { _, _, _, deliveryId in
            resent.withValue { $0.append(deliveryId) }
        }
        XCTAssertTrue(resent.value.isEmpty, "Delivered DM must never be resent")
        let afterFlush = await outbox.loadAll()
        XCTAssertTrue(afterFlush.isEmpty, "Delivered DM must be removed from outbox during flush")
    }

    // MARK: - IOS-03: Locked app blocks pending notification call Answer at all 3 gates

    func testLockedAppBlocksPendingNotificationCallAnswerAtAllThreeGates() async throws {
        let defaults = UserDefaults.standard
        let callKey = "nighthawk.pendingCallAction"
        let peerKey = "nighthawk.pendingCallPeer"
        let previousLock = ChatNotificationPolicy.isAppLocked
        let previousCall = defaults.object(forKey: callKey)
        let previousPeer = defaults.object(forKey: peerKey)
        defer {
            ChatNotificationPolicy.isAppLocked = previousLock
            restore(callKey, previousCall)
            restore(peerKey, previousPeer)
        }

        let alice = contact(id: "alice-id", label: "alice")
        ChatNotificationPolicy.isAppLocked = { true }

        // Gate 1: HomeView.handlePendingCallAction downgrades `.answer` to `.open` when locked.
        defaults.set(ChatNotificationRouter.PendingCallAction.answer.rawValue, forKey: callKey)
        defaults.set("alice", forKey: peerKey)
        var homeState = HomeTestSupport.makeState()
        homeState.selectedTab = .wallet
        homeState.chat.dmContacts = [alice]
        let homeStore = Store(initialState: homeState) {
            Home()
        } withDependencies: {
            HomeTestSupport.configureDependencies(&$0)
        }
        let homeView = HomeView(store: homeStore)
        homeView.handlePendingCallAction()
        XCTAssertEqual(homeStore.selectedTab, .chat)
        XCTAssertNil(homeStore.chat.pendingNotificationAnswer, "Locked HomeView must not queue call Answer")
        XCTAssertNil(homeStore.chat.callPhase)

        // Gate 2: Chat+DirectReducer.routeNotification blocks `.answerCallFromNotification` while locked.
        var reducerState = Chat.State()
        reducerState.dmContacts = [alice]
        let store1 = TestStore(initialState: reducerState, reducer: Chat.init) {
            $0.continuousClock = TestClock()
        }
        await store1.send(.answerCallFromNotification(peer: "alice"))
        XCTAssertNil(store1.state.pendingNotificationAnswer)

        var incomingState = Chat.State()
        incomingState.dmContacts = [alice]
        incomingState.callPhase = .incoming
        incomingState.callPeer = "alice"
        incomingState.callId = "1122334455667788"
        let store2 = TestStore(initialState: incomingState, reducer: Chat.init) {
            $0.continuousClock = TestClock()
        }
        await store2.send(.answerCallFromNotification(peer: "alice"))
        XCTAssertEqual(store2.state.callPhase, .incoming)
        XCTAssertNil(store2.state.pendingNotificationAnswer)

        // Gate 3: Chat+CallFrames.mergePendingNotificationAnswer drops pending answer if app locked.
        var queuedState = Chat.State()
        queuedState.selectedTab = .direct
        queuedState.dmContacts = [alice]
        queuedState.selectedDmContact = alice
        queuedState.pendingNotificationAnswer = .init(peer: "alice", since: Date())
        let store3 = TestStore(initialState: queuedState, reducer: Chat.init) {
            $0.userStoredPreferences.disableDirectConnection = { false }
            $0.userStoredPreferences.torSocksPort = { nil }
            $0.userStoredPreferences.torSocksHost = { nil }
            $0.userStoredPreferences.useEmbeddedTor = { true }
            $0.continuousClock = TestClock()
            $0.callMedia = FakeCallMedia().client
        }
        store3.exhaustivity = .off

        await store3.send(.dmMessageReceived(
            alice.id,
            message(id: "offer-locked", content: CallFrames.offer(), channel: "alice")
        ))
        await store3.receive(\.callEvent)
        XCTAssertNil(store3.state.pendingNotificationAnswer, "Locked offer merge must drop pendingNotificationAnswer")
        XCTAssertEqual(store3.state.callPhase, .incoming, "Locked offer must remain incoming, not auto-answer")
    }

    /// Answer was tapped for Alice, and Mallory calls first. Mallory's call must only ring.
    func testANotificationAnswerIsOnlyForTheCallerItNamed() async throws {
        let previousLock = ChatNotificationPolicy.isAppLocked
        defer { ChatNotificationPolicy.isAppLocked = previousLock }
        ChatNotificationPolicy.isAppLocked = { false }
        let alice = contact(id: "alice-id", label: "alice")
        let mallory = contact(id: "mallory-id", label: "mallory")

        for (caller, answered) in [(mallory, false), (alice, true)] {
            var state = Chat.State()
            state.selectedTab = .direct
            state.dmContacts = [alice, mallory]
            let store = TestStore(initialState: state, reducer: Chat.init) {
                $0.userStoredPreferences.disableDirectConnection = { false }
                $0.userStoredPreferences.torSocksPort = { nil }
                $0.userStoredPreferences.torSocksHost = { nil }
                $0.userStoredPreferences.useEmbeddedTor = { true }
                $0.continuousClock = TestClock()
                $0.callMedia = FakeCallMedia().client
            }
            store.exhaustivity = .off
            await store.send(.answerCallFromNotification(peer: "Alice"))
            await store.send(.dmMessageReceived(
                caller.id,
                message(id: "offer-\(caller.id)", content: CallFrames.offer(), channel: caller.contactLabel)
            ))
            await store.receive(\.callEvent)
            XCTAssertEqual(store.state.callPeer, caller.contactLabel)
            XCTAssertEqual(store.state.callPhase != .incoming, answered, caller.contactLabel)
            XCTAssertEqual(store.state.pendingNotificationAnswer == nil, answered, caller.contactLabel)

            // Tapped again while it rings: still not Mallory's call.
            await store.send(.answerCallFromNotification(peer: "alice"))
            XCTAssertEqual(store.state.callPhase != .incoming, answered, caller.contactLabel)
        }
    }

    /// The phone was locked at the start: the history file is there, but cannot be read yet.
    func testAChatFileThatCannotBeReadIsNotReplaced() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let file = dir.appendingPathComponent("history.enc")
        XCTAssertEqual(ChatEncryptedFileStore.loadOrSetAside(encryptedURL: file) { _ in true }, .readable(nil))

        ChatEncryptedFileStore.saveAsync(Data("new format".utf8), encryptedURL: file)
        XCTAssertEqual(
            ChatEncryptedFileStore.loadOrSetAside(encryptedURL: file) { _ in true },
            .readable(Data("new format".utf8))
        )
        // The store does not understand it: it starts empty, and the old file stays as a copy.
        XCTAssertEqual(ChatEncryptedFileStore.loadOrSetAside(encryptedURL: file) { _ in false }, .readable(nil))
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path).count, 1)
    }

    // MARK: - IOS-04 / M3 / L5: Unavailable outbox preserved, late load persists, corrupt quarantined

    func testUnreadableOutboxFileIsNeverOverwritten() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("outbox-unreadable-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let url = dir.appendingPathComponent("chat_outbox_v1.enc")
        let sentinel = Data("locked-keychain-outbox-bytes".utf8)
        try sentinel.write(to: url)

        // 1. OS file-protection / permission failure reports .unavailable (not .corrupt).
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path) }
        XCTAssertEqual(ChatEncryptedFileStore.loadOutcome(encryptedURL: url), .unavailable)

        let unreadableOutbox = ChatOutboxStore(fileURL: url)
        let initial = await unreadableOutbox.loadAll()
        XCTAssertTrue(initial.isEmpty)
        _ = await unreadableOutbox.enqueue(id: "queued-1", channel: "alice", text: "new message")
        await unreadableOutbox.updateDelivery(id: "queued-1", delivery: "failed")
        await unreadableOutbox.trackAwaitingAck(
            id: "local-2",
            channel: "alice",
            text: "second",
            deliveryId: "d-2",
            nextAttemptAt: Date()
        )
        await unreadableOutbox.remove(id: "queued-1")
        ChatEncryptedFileStore.diskQueue.sync {}

        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        let diskAfter = try Data(contentsOf: url)
        XCTAssertEqual(diskAfter, sentinel, "Mutations while outbox is unavailable must not overwrite existing file")
        let quarantineFiles = try FileManager.default.contentsOfDirectory(atPath: dir.path)
            .filter { $0.contains(".quarantine-") }
        XCTAssertTrue(quarantineFiles.isEmpty, "Transient unavailability must not quarantine the outbox file")
    }

    func testLateOutboxLoadMergesInMemoryMutationsAndPersistsImmediately() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("outbox-late-load-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("chat_outbox_v1.enc")

        // Seed an encrypted outbox on disk first.
        let seeded = ChatOutboxStore(fileURL: url)
        _ = await seeded.enqueue(id: "disk-1", channel: "alice", text: "from disk")
        ChatEncryptedFileStore.diskQueue.sync {}

        // Simulate Keychain initially locked (.unavailable), then unlocking on a subsequent read-only loadAll().
        let unlocked = LockIsolated(false)
        let outbox = ChatOutboxStore(fileURL: url) { target in
            if unlocked.value {
                return ChatEncryptedFileStore.loadOutcome(encryptedURL: target)
            }
            return .unavailable
        }
        _ = await outbox.enqueue(id: "mem-1", channel: "bob", text: "queued while locked")
        ChatEncryptedFileStore.diskQueue.sync {}

        unlocked.setValue(true)
        let merged = await outbox.loadAll()
        XCTAssertEqual(Set(merged.map(\.id)), ["disk-1", "mem-1"])
        ChatEncryptedFileStore.diskQueue.sync {}

        // Fresh store must see both records without any further mutation after loadAll().
        let reopened = ChatOutboxStore(fileURL: url)
        let persisted = await reopened.loadAll()
        XCTAssertEqual(Set(persisted.map(\.id)), ["disk-1", "mem-1"])
    }

    func testCorruptOutboxCiphertextAndJsonAreQuarantinedAndRecover() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("outbox-corrupt-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        // 1. Corrupt ciphertext when Keychain key is available.
        let cipherURL = dir.appendingPathComponent("chat_outbox_cipher.enc")
        let garbage = Data("not-valid-aes-gcm-ciphertext".utf8)
        try garbage.write(to: cipherURL)
        XCTAssertEqual(ChatEncryptedFileStore.loadOutcome(encryptedURL: cipherURL), .corrupt)

        let cipherStore = ChatOutboxStore(fileURL: cipherURL)
        let loadedAfterCorrupt = await cipherStore.loadAll()
        XCTAssertTrue(loadedAfterCorrupt.isEmpty)
        let cipherQuarantines = try FileManager.default.contentsOfDirectory(atPath: dir.path)
            .filter { $0.hasPrefix("chat_outbox_cipher.enc.quarantine-") }
        XCTAssertEqual(cipherQuarantines.count, 1)
        let quarantinedBytes = try Data(contentsOf: dir.appendingPathComponent(try XCTUnwrap(cipherQuarantines.first)))
        XCTAssertEqual(quarantinedBytes, garbage)

        _ = await cipherStore.enqueue(id: "recovered-1", channel: "alice", text: "fresh start")
        ChatEncryptedFileStore.diskQueue.sync {}
        let reopenedCipher = ChatOutboxStore(fileURL: cipherURL)
        let recoveredRecords = await reopenedCipher.loadAll()
        XCTAssertEqual(recoveredRecords.map(\.id), ["recovered-1"])

        // 2. Valid AES-GCM ciphertext wrapping corrupt JSON.
        let jsonURL = dir.appendingPathComponent("chat_outbox_json.enc")
        ChatEncryptedFileStore.saveAsync(Data("{bad-json".utf8), encryptedURL: jsonURL)
        ChatEncryptedFileStore.diskQueue.sync {}

        let jsonStore = ChatOutboxStore(fileURL: jsonURL)
        _ = await jsonStore.enqueue(id: "recovered-json", channel: "bob", text: "after bad json")
        ChatEncryptedFileStore.diskQueue.sync {}
        let jsonQuarantines = try FileManager.default.contentsOfDirectory(atPath: dir.path)
            .filter { $0.hasPrefix("chat_outbox_json.enc.quarantine-") }
        XCTAssertEqual(jsonQuarantines.count, 1)
        let reopenedJson = ChatOutboxStore(fileURL: jsonURL)
        let recoveredJson = await reopenedJson.loadAll()
        XCTAssertEqual(recoveredJson.map(\.id), ["recovered-json"])

        // 3. Wallet wipe clears both the active file and quarantined copies.
        await reopenedCipher.clearAll()
        await reopenedJson.clearAll()
        let remaining = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        XCTAssertTrue(remaining.isEmpty, "clearAll must scrub and remove active and quarantined outbox files")
    }

    // MARK: - IOS-05: handleRetryOutgoing sends directly to target channel without mutating composedMessage

    func testRetryOutgoingSendsDirectlyToChannelWithoutMutatingComposer() async throws {
        let alice = contact(id: "alice-id", label: "alice")
        var initial = Chat.State()
        initial.connectionState = .disconnected
        initial.selectedTab = .channels
        initial.selectedChannel = initial.channels.first
        initial.composedMessage = "draft in channel composer"
        initial.dmContacts = [alice]
        initial.dmMessages[alice.id] = [
            Chat.State.Message(
                id: "failed-local-dm-1",
                sender: initial.nickname,
                content: "private retry payload",
                channel: "alice",
                isOutgoing: true
            )
        ]

        let store = TestStore(initialState: initial, reducer: Chat.init)
        store.exhaustivity = .off

        // Retry a failed DM while viewing Channels tab: must route to DM and keep composer draft intact.
        await store.send(.retryOutgoing(channel: "alice", text: "private retry payload"))
        XCTAssertEqual(store.state.composedMessage, "draft in channel composer")
        XCTAssertTrue((store.state.channelMessages["#nighthawk"] ?? []).isEmpty, "DM retry must never leak to public channel")
        let dmBucket = store.state.dmMessages[alice.id] ?? []
        XCTAssertEqual(dmBucket.count, 1)
        XCTAssertEqual(dmBucket.first?.content, "private retry payload")
        XCTAssertTrue(dmBucket.first?.id.hasPrefix("queued-") == true)

        // Retry a failed public channel message while viewing Direct tab with a DM draft.
        var initial2 = Chat.State()
        initial2.connectionState = .disconnected
        initial2.selectedTab = .direct
        initial2.dmContacts = [alice]
        initial2.selectedDmContact = alice
        initial2.composedMessage = "draft in dm composer"
        initial2.channelMessages["#nighthawk"] = [
            Chat.State.Message(
                id: "failed-local-ch-1",
                sender: initial2.nickname,
                content: "public retry payload",
                channel: "#nighthawk",
                isOutgoing: true
            )
        ]

        let store2 = TestStore(initialState: initial2, reducer: Chat.init)
        store2.exhaustivity = .off

        await store2.send(.retryOutgoing(channel: "#nighthawk", text: "public retry payload"))
        XCTAssertEqual(store2.state.composedMessage, "draft in dm composer")
        XCTAssertTrue((store2.state.dmMessages[alice.id] ?? []).isEmpty, "Channel retry must never leak to DM")
        let chBucket = store2.state.channelMessages["#nighthawk"] ?? []
        XCTAssertEqual(chBucket.count, 1)
        XCTAssertEqual(chBucket.first?.content, "public retry payload")
        XCTAssertTrue(chBucket.first?.id.hasPrefix("queued-") == true)

        // Unknown DM contact fails closed: neither leaks to public channel nor mutates composer.
        await store2.send(.retryOutgoing(channel: "deleted-contact", text: "secret orphan"))
        XCTAssertEqual(store2.state.composedMessage, "draft in dm composer")
        XCTAssertEqual(store2.state.channelMessages["#nighthawk"]?.count, 1)

        ChatHistoryStore.clearAll()
        await ChatOutboxStore.shared.clearAll()
    }

    // MARK: - IOS-06: Overlapping outbox flushes skip "sending" and transmit once

    func testOverlappingOutboxFlushesSendAndResendOnlyOnce() async {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("outbox-overlap-\(UUID().uuidString).enc")
        defer { try? FileManager.default.removeItem(at: url) }
        let outbox = ChatOutboxStore(fileURL: url)

        _ = await outbox.enqueue(id: "queued-once", channel: "alice", text: "hello once")
        _ = await outbox.enqueue(id: "already-sending", channel: "bob", text: "in flight")
        await outbox.updateDelivery(id: "already-sending", delivery: "sending")
        await outbox.trackAwaitingAck(
            id: "ack-once",
            channel: "alice",
            text: "resend once",
            deliveryId: "d-once",
            nextAttemptAt: .distantPast
        )

        let sentIds = LockIsolated<[String]>([])
        let resentIds = LockIsolated<[String]>([])
        let sendAction = Send<Chat.Action> { _ in }

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<2 {
                group.addTask {
                    await Chat.flushOutbox(
                        nick: "me",
                        send: sendAction,
                        outbox: outbox,
                        sendMessage: { channel, _, text in
                            Thread.sleep(forTimeInterval: 0.05)
                            sentIds.withValue { $0.append("\(channel):\(text)") }
                            return ""
                        },
                        resend: { _, _, _, deliveryId in
                            Thread.sleep(forTimeInterval: 0.05)
                            resentIds.withValue { $0.append(deliveryId) }
                        }
                    )
                }
            }
        }

        XCTAssertEqual(sentIds.value, ["alice:hello once"], "Overlapping flushes must send queued record once and skip 'sending'")
        XCTAssertEqual(resentIds.value, ["d-once"], "Overlapping flushes must resend awaiting_ack record once")
    }

    // MARK: - IOS-07: Non-loopback external SOCKS host (call setup itself: CallFlowTests)

    func testRemoteExternalSocksIsNeverMistakenForALocalProxy() {
        for host in ["10.0.0.5", "::1", "[::1]"] {
            XCTAssertEqual(relayRoute(torHost: host), .unsupportedRemoteHost(host))
        }
        XCTAssertEqual(relayRoute(torHost: "127.0.0.1"), .loopback(port: 9150, inProcessAuth: false))
        XCTAssertEqual(relayRoute(embedded: true), .loopback(port: 9150, inProcessAuth: true))
    }

    func testTheRelayIsReachedDirectlyOnlyWhenDirectConnectionsAreAllowed() {
        let nym = NhCallIceConfig.RelaySocksResolution.loopback(
            port: 51_234,
            inProcessAuth: true
        )
        XCTAssertEqual(relayRoute(relayOverNetwork: false), .direct)
        XCTAssertEqual(relayRoute(network: .direct), .direct)
        XCTAssertEqual(relayRoute(network: .nym), nym)

        XCTAssertEqual(relayRoute(network: .nym, relayOverNetwork: false, directDisabled: true), nym)
        XCTAssertEqual(relayRoute(network: .direct, directDisabled: true), nym)
        XCTAssertEqual(
            relayRoute(torHost: "10.0.0.5", relayOverNetwork: false, directDisabled: true),
            .unsupportedRemoteHost("10.0.0.5")
        )
    }

    private func relayRoute(
        network: NighthawkSetting.PrivacyNetwork = .tor,
        torHost: String = "10.0.0.5",
        embedded: Bool = false,
        relayOverNetwork: Bool = true,
        directDisabled: Bool = false
    ) -> NhCallIceConfig.RelaySocksResolution {
        NhCallIceConfig.resolveRelaySocks(
            network: network,
            torPort: 9150,
            torHost: torHost,
            useEmbeddedTor: embedded,
            disableDirectConnection: directDisabled,
            nymPort: 51_234,
            relayOverNetwork: relayOverNetwork
        )
    }

    // MARK: - IOS-09: Targeted hardening regressions

    func testSeenEventIdsAndTerminatedCallIdsEvictOldestFifo() {
        var seen = FifoIdSet()
        for index in 0..<10_005 {
            seen.insert("ev-\(index)", maxCount: Chat.State.maxSeenEventIds)
        }
        XCTAssertEqual(seen.count, Chat.State.maxSeenEventIds)
        XCTAssertFalse(seen.contains("ev-0"))
        XCTAssertFalse(seen.contains("ev-4"))
        XCTAssertTrue(seen.contains("ev-5"))
        XCTAssertTrue(seen.contains("ev-10004"))

        var terminated = FifoIdSet()
        for index in 0..<257 {
            terminated.insert("call-\(index)", maxCount: Chat.State.maxTerminatedCallIds)
        }
        XCTAssertEqual(terminated.count, 256)
        XCTAssertFalse(terminated.contains("call-0"))
        XCTAssertTrue(terminated.contains("call-1"))
        XCTAssertTrue(terminated.contains("call-256"))
        // Re-inserting an existing id must not evict call-1.
        terminated.insert("call-100", maxCount: Chat.State.maxTerminatedCallIds)
        XCTAssertTrue(terminated.contains("call-1"))
    }

    func testIncomingEchoRemovesOnlyOneMatchingOptimisticBubble() async {
        let alice = contact(id: "alice-id", label: "alice")
        var initial = Chat.State()
        initial.nickname = "me"
        initial.selectedTab = .channels
        let chan = initial.channels[0]
        initial.selectedChannel = chan
        let opt1 = Chat.State.Message(id: "local-1", sender: "me", content: "ok", channel: chan.name, isOutgoing: true)
        let opt2 = Chat.State.Message(id: "local-2", sender: "me", content: "ok", channel: chan.name, isOutgoing: true)
        initial.channelMessages[chan.name] = [opt1, opt2]
        initial.messages = [opt1, opt2]
        initial.seenEventIds.insert(opt1.id)
        initial.seenEventIds.insert(opt2.id)

        let store = TestStore(initialState: initial, reducer: Chat.init)
        store.exhaustivity = .off

        let echo = Chat.State.Message(id: "ev-echo-1", sender: "me", content: "ok", channel: chan.name, isOutgoing: true)
        await store.send(.messageReceived(echo))
        let chIds = (store.state.channelMessages[chan.name] ?? []).map(\.id)
        XCTAssertEqual(chIds, ["local-2", "ev-echo-1"])
        XCTAssertEqual(store.state.messages.map(\.id), ["local-2", "ev-echo-1"])

        // Same invariant for DMs.
        var dmState = Chat.State()
        dmState.nickname = "me"
        dmState.selectedTab = .direct
        dmState.dmContacts = [alice]
        dmState.selectedDmContact = alice
        let dmOpt1 = Chat.State.Message(id: "local-dm-1", sender: "me", content: "ok", channel: "alice", isOutgoing: true)
        let dmOpt2 = Chat.State.Message(id: "local-dm-2", sender: "me", content: "ok", channel: "alice", isOutgoing: true)
        dmState.dmMessages[alice.id] = [dmOpt1, dmOpt2]
        dmState.messages = [dmOpt1, dmOpt2]

        let dmStore = TestStore(initialState: dmState, reducer: Chat.init)
        dmStore.exhaustivity = .off

        let dmEcho = Chat.State.Message(id: "nhmsg:echo-1", sender: "me", content: "ok", channel: "alice", isOutgoing: true)
        await dmStore.send(.dmMessageReceived(alice.id, dmEcho))
        let dmIds = (dmStore.state.dmMessages[alice.id] ?? []).map(\.id)
        XCTAssertEqual(dmIds, ["local-dm-2", "nhmsg:echo-1"])
        XCTAssertEqual(dmStore.state.messages.map(\.id), ["local-dm-2", "nhmsg:echo-1"])
        ChatHistoryStore.clearAll()
    }

    func testIsPlainUdpTurnStripsUserinfoBeforeQuerySplit() {
        XCTAssertFalse(NhCallIceConfig.isPlainUdpTurn("turn:user:p?ass@relay.example:3478?transport=tcp"))
        // A `#` in the password: the engine reads the credentials first, up to the last `@`.
        XCTAssertFalse(NhCallIceConfig.isPlainUdpTurn("turn:user:p#ss@relay.example:3478?transport=tcp"))
        XCTAssertTrue(NhCallIceConfig.isPlainUdpTurn("turn:user:p#ss@relay.example:3478"))
        XCTAssertTrue(NhCallIceConfig.isSupportedServerUri("turn:user:p#s?s@relay.example:3478"))
        XCTAssertFalse(NhCallIceConfig.isPlainUdpTurn("turn:user:p@ss?w@relay.example:3478?transport=tls"))
        XCTAssertTrue(NhCallIceConfig.isPlainUdpTurn("turn:user:p?transport=tcp@relay.example:3478"))
        // The Tor exit would see the login of a relay without TLS, so the engine refuses it.
        XCTAssertFalse(NhCallIceConfig.isStreamTurn("turn:user:p?ass@relay.example:3478?transport=tcp"))
        XCTAssertTrue(NhCallIceConfig.isStreamTurn("turns:user:p?ass@relay.example:443?transport=tcp"))
    }

    func testNewDmContactCardUriUsesCachedCard() throws {
        let root = Data(repeating: 5, count: 32)
        let identity = try XCTUnwrap(NighthawkIdentityBridge.deriveNhIdentity(nhidRoot: root, dmEpoch: 1))
        var state = NewDmConversation.State()
        state.myPublicKey = identity.dmPublicKeyB58
        state.myNhid = identity.nhid
        state.myDmEpoch = 1
        state.myNickname = "me"

        // Without cached myContactCard, falls back purely to DM key without hitting Keychain.
        XCTAssertEqual(state.myContactCardUri, DarkircDmPubkeyParser.formatForSharing(identity.dmPublicKeyB58))

        state.myContactCard = NewDmConversation.signedContactCard(nhidRoot: root, state: state)
        XCTAssertTrue(state.myContactCardUri.hasPrefix("nighthawk://card?"))
    }

    // MARK: - H1: Claimed "sending" records recover on restart and flush once

    func testPersistedSendingClaimsRecoverAcrossRestartAndFlushOnce() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("outbox-h1-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("chat_outbox_v1.enc")

        // Process 1: claim both a queued message and a due awaiting_ack DM, then "crash" mid-send.
        let beforeCrash = ChatOutboxStore(fileURL: url)
        _ = await beforeCrash.enqueue(id: "queued-crash", channel: "#nighthawk", text: "survives restart")
        await beforeCrash.trackAwaitingAck(
            id: "ack-crash",
            channel: "alice",
            text: "dm survives restart",
            deliveryId: "d-crash",
            nextAttemptAt: .distantPast
        )
        let claimedQueued = await beforeCrash.claimForSend(id: "queued-crash")
        XCTAssertTrue(claimedQueued)
        let claimedResend = await beforeCrash.claimForResend(id: "ack-crash", now: Date())
        XCTAssertNotNil(claimedResend)
        ChatEncryptedFileStore.diskQueue.sync {}

        // Process 2: reload from disk; stale "sending" claims must reset to "queued" / "awaiting_ack".
        let afterRestart = ChatOutboxStore(fileURL: url)
        let recovered = await afterRestart.loadAll()
        let queuedRecord = try XCTUnwrap(recovered.first { $0.id == "queued-crash" })
        let ackRecord = try XCTUnwrap(recovered.first { $0.id == "ack-crash" })
        XCTAssertEqual(queuedRecord.delivery, "queued")
        XCTAssertEqual(ackRecord.delivery, "awaiting_ack")

        // Flushing twice transmits each recovered record exactly once.
        let sent = LockIsolated<[String]>([])
        let resent = LockIsolated<[String]>([])
        let sendAction = Send<Chat.Action> { _ in }
        for _ in 0..<2 {
            await Chat.flushOutbox(
                nick: "me",
                send: sendAction,
                outbox: afterRestart,
                sendMessage: { channel, _, text in
                    sent.withValue { $0.append("\(channel):\(text)") }
                    return ""
                },
                resend: { _, _, _, deliveryId in
                    resent.withValue { $0.append(deliveryId) }
                }
            )
        }
        XCTAssertEqual(sent.value, ["#nighthawk:survives restart"])
        XCTAssertEqual(resent.value, ["d-crash"])
        let remaining = await afterRestart.loadAll()
        XCTAssertFalse(remaining.contains { $0.id == "queued-crash" })
        XCTAssertEqual(remaining.first { $0.id == "ack-crash" }?.delivery, "awaiting_ack")
    }

    // MARK: - M1: Disconnect / cancellation mid-flush stops cleanly and requeues

    func testCancelledOutboxFlushStopsCleanlyAndRequeuesInsteadOfFailing() async throws {
        struct DisconnectError: Error {}
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("outbox-m1-\(UUID().uuidString).enc")
        defer { try? FileManager.default.removeItem(at: url) }
        let outbox = ChatOutboxStore(fileURL: url)

        _ = await outbox.enqueue(id: "queued-1", channel: "#nighthawk", text: "first")
        _ = await outbox.enqueue(id: "queued-2", channel: "#nighthawk", text: "second")
        await outbox.trackAwaitingAck(
            id: "ack-1",
            channel: "alice",
            text: "third",
            deliveryId: "d-1",
            nextAttemptAt: .distantPast
        )

        let attempted = LockIsolated<[String]>([])
        let failedActions = LockIsolated<[String]>([])
        let sendAction = Send<Chat.Action> { action in
            if case let .markOutgoingFailed(id, _) = action {
                failedActions.withValue { $0.append(id) }
            }
        }

        let started = DispatchSemaphore(value: 0)
        let releaseThrow = DispatchSemaphore(value: 0)
        let flushTask = Task {
            await Chat.flushOutbox(
                nick: "me",
                send: sendAction,
                outbox: outbox,
                sendMessage: { _, _, text in
                    attempted.withValue { $0.append(text) }
                    started.signal()
                    releaseThrow.wait()
                    throw DisconnectError()
                },
                resend: { _, _, _, deliveryId in
                    attempted.withValue { $0.append("resend:\(deliveryId)") }
                }
            )
        }
        await Task.detached { started.wait() }.value
        flushTask.cancel()
        releaseThrow.signal()
        await flushTask.value

        XCTAssertEqual(attempted.value, ["first"], "Cancelled flush must stop before attempting remaining records")
        XCTAssertTrue(failedActions.value.isEmpty, "Disconnect cancellation must not mark messages failed")
        let afterCancel = await outbox.loadAll()
        XCTAssertEqual(afterCancel.first { $0.id == "queued-1" }?.delivery, "queued")
        XCTAssertEqual(afterCancel.first { $0.id == "queued-2" }?.delivery, "queued")
        XCTAssertEqual(afterCancel.first { $0.id == "ack-1" }?.delivery, "awaiting_ack")

        // Next flush after reconnect transmits every record.
        let sentOnReconnect = LockIsolated<[String]>([])
        let resentOnReconnect = LockIsolated<[String]>([])
        await Chat.flushOutbox(
            nick: "me",
            send: sendAction,
            outbox: outbox,
            sendMessage: { _, _, text in
                sentOnReconnect.withValue { $0.append(text) }
                return ""
            },
            resend: { _, _, _, deliveryId in
                resentOnReconnect.withValue { $0.append(deliveryId) }
            }
        )
        XCTAssertEqual(sentOnReconnect.value, ["first", "second"])
        XCTAssertEqual(resentOnReconnect.value, ["d-1"])

        // An uncancelled send failure still marks the record failed.
        _ = await outbox.enqueue(id: "queued-real-fail", channel: "#nighthawk", text: "boom")
        await Chat.flushOutbox(
            nick: "me",
            send: sendAction,
            outbox: outbox,
            sendMessage: { _, _, _ in throw DisconnectError() }
        )
        let afterRealFail = await outbox.loadAll()
        XCTAssertEqual(afterRealFail.first { $0.id == "queued-real-fail" }?.delivery, "failed")
        XCTAssertEqual(failedActions.value, ["queued-real-fail"])
    }

    private func contact(id: String, label: String) -> DmContact {
        DmContact(
            id: id,
            contactLabel: label,
            theirPublicB58: sampleKey,
            mySecretB58: sampleKey,
            myPublicB58: sampleKey
        )
    }

    private func message(id: String, content: String, channel: String) -> Chat.State.Message {
        Chat.State.Message(id: id, sender: channel, content: content, channel: channel, isOutgoing: false)
    }

    private func restore(_ key: String, _ previous: Any?) {
        if let previous {
            UserDefaults.standard.set(previous, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}
