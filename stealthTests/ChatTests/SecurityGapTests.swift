//
//  SecurityGapTests.swift
//  stealthTests
//
//  The nine call, identity, and session gaps from the iOS security pass.
//

import ComposableArchitecture
import DarkfiCore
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

    func testChannelUnregisteredAndCrossPeerCallFramesDoNotRing() async {
        let alice = contact(id: "alice-id", label: "alice")
        let bob = contact(id: "bob-id", label: "bob")
        var initial = Chat.State()
        initial.selectedTab = .direct
        initial.dmContacts = [alice, bob]
        initial.selectedDmContact = alice
        let store = TestStore(initialState: initial, reducer: Chat.init) {
            $0.userStoredPreferences.disableDirectConnection = { false }
            $0.userStoredPreferences.torSocksPort = { nil }
            $0.continuousClock = TestClock()
        }
        store.exhaustivity = .off

        let nowS = UInt64(Date().timeIntervalSince1970)
        let callId = "1122334455667788"
        let offer = callWire(kind: .offer, callId: callId, nowS: nowS)
        await store.send(.messageReceived(message(id: "chan", content: offer, channel: "#nighthawk")))
        XCTAssertNil(store.state.callPhase)

        await store.send(.messageReceived(message(id: "ghost", content: offer, channel: "nobody")))
        XCTAssertNil(store.state.callPhase)

        await store.send(.dmMessageReceived(alice.id, message(id: "offer", content: offer, channel: "alice")))
        XCTAssertEqual(store.state.callPhase, .incoming)
        XCTAssertEqual(store.state.callPeer, "alice")

        let candidate = NhCallSignal.encodeCandidate(
            NhCallIceCandidate(
                callId: callId,
                unixS: nowS,
                candidateType: .relay,
                transport: .udp,
                address: "203.0.113.8",
                port: 3478
            )
        )
        XCTAssertNotNil(candidate)
        await store.send(.dmMessageReceived(
            bob.id,
            message(id: "cand", content: candidate ?? "", channel: "bob")
        ))
        XCTAssertTrue(store.state.callRemoteCandidates.isEmpty)
        XCTAssertEqual(store.state.callPeer, "alice")

        for (index, kind) in [NhCallKind.ringing, .answer, .hangup, .reject].enumerated() {
            await store.send(.dmMessageReceived(
                bob.id,
                message(id: "x-\(index)", content: callWire(kind: kind, callId: callId, nowS: nowS), channel: "bob")
            ))
            XCTAssertEqual(store.state.callPhase, .incoming)
            XCTAssertEqual(store.state.callPeer, "alice")
            XCTAssertFalse(store.state.callPeerRinging)
        }
    }

    func testCallSetupRejectsZeroFingerprint() async {
        let zeros = String(repeating: "0", count: 64)
        let usable = String(repeating: "ab", count: 32)
        XCTAssertFalse(NhCallSignal.hasUsableDtlsHex(zeros))
        XCTAssertTrue(NhCallSignal.hasUsableDtlsHex(usable))
        XCTAssertFalse(NhCallSignal.hasUsableDtlsHex("zz"))
        XCTAssertNil(NhCallSignal.deriveSas(callId: "0011223344556677", fpA: zeros, fpB: usable))
        XCTAssertNotNil(NhCallSignal.deriveSas(callId: "0011223344556677", fpA: usable, fpB: String(repeating: "cd", count: 32)))

        var initial = Chat.State()
        initial.connectionState = .connectedDirect
        initial.selectedDmContact = contact(id: "alice-id", label: "alice")
        initial.dmContacts = [initial.selectedDmContact].compactMap { $0 }
        let store = TestStore(initialState: initial, reducer: Chat.init) {
            $0.userStoredPreferences.disableDirectConnection = { false }
            $0.userStoredPreferences.torSocksPort = { nil }
        }
        store.exhaustivity = .off
        await store.send(.audioCallTapped)
        if store.state.callPhase == .outgoing {
            XCTAssertTrue(NhCallSignal.hasUsableDtlsHex(store.state.callLocalDtlsFpHex))
            XCTAssertFalse(store.state.callLocalDtlsFpHex.allSatisfy { $0 == "0" })
        } else {
            XCTAssertNil(store.state.callPhase)
            XCTAssertEqual(store.state.callLocalDtlsFpHex, "")
            XCTAssertEqual(store.state.diagnosticDetail, L10n.Nighthawk.Calls.secureSetupFailed)
        }
        NhRtcMediaController.shared.stop()
    }

    func testIceRelayParsingAndKeychainStorage() {
        XCTAssertTrue(NhCallIceConfig.isPlainUdpTurn("turn:relay.example:3478"))
        XCTAssertTrue(NhCallIceConfig.isPlainUdpTurn("turn:relay.example:3478?transport=udp#transport=tls"))
        XCTAssertFalse(NhCallIceConfig.isPlainUdpTurn("turn:relay.example:3478?transport=tcp"))
        XCTAssertFalse(NhCallIceConfig.isPlainUdpTurn("turn:relay.example:3478?transport=tls"))
        XCTAssertFalse(NhCallIceConfig.isPlainUdpTurn("turn:relay.example:3478?transport=tls#frag"))
        XCTAssertFalse(NhCallIceConfig.isPlainUdpTurn("turns:relay.example:443"))
        XCTAssertEqual(
            NhCallIceConfig.extractHost("turn:turn.example.org:3478?x=@evil.example"),
            "turn.example.org"
        )
        XCTAssertEqual(
            NhCallIceConfig.extractHost("turns:user:pa/ss+w=@turn.example.org:443?transport=tcp"),
            "turn.example.org"
        )
        XCTAssertTrue(NhCallIceConfig.isProhibitedUri("stun:stun.l.google.com:19302?x=@safe.example"))
        XCTAssertTrue(NhCallIceConfig.isProhibitedUri("stun:stun.l.google.com/@safe.example"))
        XCTAssertFalse(NhCallIceConfig.isProhibitedUri("stun:stun.example.org:19302"))

        let defaults = UserDefaults.standard
        let relayKey = NhCallIceConfig.relayOverNetworkDefaultsKey
        let iceKey = "nighthawk.rtc.iceServers"
        let previousRelay = defaults.object(forKey: relayKey)
        let previousPlain = defaults.object(forKey: iceKey)
        let previousIce = ChatSecureStorage().rtcIceServers
        defer {
            restore(relayKey, previousRelay)
            restore(iceKey, previousPlain)
            ChatSecureStorage().setRtcIceServers(previousIce)
        }

        defaults.set(false, forKey: relayKey)
        XCTAssertNil(NhCallIceConfig.relaySocksPort(network: .nym, torPort: 9050))
        defaults.set(true, forKey: relayKey)
        XCTAssertEqual(
            NhCallIceConfig.relaySocksPort(network: .nym, torPort: 9050),
            NighthawkSetting.PrivacyNetwork.nymSocksPort
        )
        XCTAssertNil(NhCallIceConfig.relaySocksPort(network: .direct, torPort: 9050))
        XCTAssertEqual(NhCallIceConfig.relaySocksPort(network: .tor, torPort: 9150), 9150)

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
        let saved = LockIsolated(false)
        let store = TestStore(initialState: initial, reducer: ChatSettings.init) {
            $0.userStoredPreferences.setEncryptedContactsJSON = { _ in saved.setValue(true) }
        }
        await store.send(.addContactDialog(.presented(.addTapped))) {
            $0.addContactDialog?.isSaving = true
        }
        await store.receive(.contactSaveFailed) {
            $0.addContactDialog?.isSaving = false
            $0.addContactDialog?.errorMessage = L10n.Nighthawk.Chat.NewDm.errorSaveKeychain
        }
        XCTAssertTrue(store.state.encryptedContacts.isEmpty)
        XCTAssertFalse(saved.value)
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
        let store = TestStore(initialState: initial, reducer: ChatSettings.init) {
            $0.userStoredPreferences.setEncryptedContactsJSON = { _ in XCTFail("a busy dialog must not save") }
        }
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

    private func callWire(kind: NhCallKind, callId: String, nowS: UInt64) -> String {
        NhCallSignal.encode(
            NhCallFrame(kind: kind, callId: callId, unixS: nowS, video: false, iceUfrag: "Peer1234", dtlsFpHex: String(repeating: "ab", count: 32))
        ) ?? ""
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
        XCTAssertFalse(NhCallIceConfig.relayUsesInProcessAuth(network: .tor, useEmbeddedTor: false))
        XCTAssertTrue(NhCallIceConfig.relayUsesInProcessAuth(network: .tor, useEmbeddedTor: true))
        XCTAssertTrue(NhCallIceConfig.relayUsesInProcessAuth(network: .nym, useEmbeddedTor: false))

        let cfg = NhCallIceConfig(
            relaySocksPort: 9150,
            relaySocksUseInProcessAuth: NhCallIceConfig.relayUsesInProcessAuth(
                network: .tor,
                useEmbeddedTor: false
            )
        )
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
