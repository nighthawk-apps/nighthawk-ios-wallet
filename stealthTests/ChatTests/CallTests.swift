import AVFoundation
import BlackhawkRtc
import ComposableArchitecture
import CoreVideo
import Generated
import ImageIO
import Models
import XCTest
@testable import Home

private let callId = "aabbccddeeff0011"

/// Frames as the call engine writes them, with the golden values of `signaling.rs`.
enum CallFrames {
    static func offer(id: String = callId, at unixS: UInt64 = .now, video: Bool = true) -> String {
        "NHCALL2:O|\(id)|\(unixS)|\(video ? 1 : 0)|Ab12cd34|PwdToken1234567890abcd|\(hex("ab"))|\(hex("cd"))"
    }

    static func answer(id: String = callId, at unixS: UInt64 = .now, video: Bool = true) -> String {
        "NHCALL2:A|\(id)|\(unixS)|\(video ? 1 : 0)|Ab12cd34|PwdToken1234567890abcd|\(hex("ab"))|000102030405060708090a0b0c0d0e0f"
    }

    static func candidate(id: String = callId, at unixS: UInt64 = .now, port: Int = 3478) -> String {
        "NHCALL2:C|\(id)|\(unixS)|r|203.0.113.10|\(port)"
    }

    /// Ringing, hangup and reject have nothing but the header.
    static func plain(_ kind: NhCallKind, id: String = callId, at unixS: UInt64 = .now) -> String {
        "NHCALL2:\(kind.rawValue)|\(id)|\(unixS)"
    }

    static func offerOfOlderApp(id: String = callId, at unixS: UInt64 = .now) -> String {
        "NHCALL1:O|\(id)|\(unixS)|1|Ab12cd34|\(hex("ab"))"
    }

    private static func hex(_ byte: String) -> String { String(repeating: byte, count: 32) }
}

extension UInt64 {
    static var now: UInt64 { UInt64(Date().timeIntervalSince1970) }
}

/// Stands in for the call engine: writes down what it is told and reports what the test says.
final class FakeCallMedia: Sendable {
    struct Call: Sendable {
        let id: String
        let events: AsyncStream<NhCallEvent>.Continuation
    }

    let log = LockIsolated<[String]>([])
    let calls = LockIsolated<[Call]>([])
    /// False makes every call fail to start, as without a relay.
    let works: Bool

    init(works: Bool = true) {
        self.works = works
    }

    func report(_ event: NhCallEvent) {
        calls.value.last?.events.yield(event)
    }

    var client: NhCallMediaClient {
        NhCallMediaClient(
            startOutgoing: { id, video, _ in self.begin("start video=\(video)", id: id) },
            receiveOffer: { id, _, _ in self.begin("offer", id: id) },
            accept: { self.note("accept video=\($0)") },
            applyAnswer: { self.note("answer video=\($1)") },
            applySignal: { self.note("signal \($0)") },
            setMuted: { self.note("muted=\($0)") },
            setCameraOn: { self.note("camera=\($0)") },
            regatherIce: { self.note("regather") },
            stop: { sayGoodbye in
                self.note("stop goodbye=\(sayGoodbye)")
                self.calls.value.last?.events.finish()
            }
        )
    }

    private func note(_ line: String) {
        log.withValue { $0.append(line) }
    }

    private func begin(_ line: String, id: String) -> AsyncStream<NhCallEvent> {
        note(line)
        let (stream, events) = AsyncStream<NhCallEvent>.makeStream()
        calls.withValue { $0.append(Call(id: id, events: events)) }
        events.yield(works ? .ready : .failed)
        return stream
    }
}

final class CallFrameTests: XCTestCase {
    private let sent: UInt64 = 1_700_000_000

    func testReadsTheHeaderOfEveryKind() {
        let header = { NhCallFrame(kind: $0, callId: callId, unixS: self.sent, video: $1) }
        XCTAssertEqual(NhCallSignal.decode(CallFrames.offer(at: sent), nowUnixS: sent), header(.offer, true))
        XCTAssertEqual(NhCallSignal.decode(CallFrames.answer(at: sent, video: false), nowUnixS: sent), header(.answer, false))
        XCTAssertEqual(NhCallSignal.decode(CallFrames.candidate(at: sent), nowUnixS: sent), header(.candidate, false))
        for kind in [NhCallKind.ringing, .hangup, .reject] {
            XCTAssertEqual(NhCallSignal.decode(CallFrames.plain(kind, at: sent), nowUnixS: sent), header(kind, false))
        }
    }

    func testOldAndFutureFramesAreIgnored() {
        let ages: [(String, UInt64)] = [
            (CallFrames.offer(at: sent), 45),
            (CallFrames.answer(at: sent), 30),
            (CallFrames.candidate(at: sent), 120),
            (CallFrames.plain(.hangup, at: sent), 120)
        ]
        for (wire, timeToLive) in ages {
            XCTAssertNotNil(NhCallSignal.decode(wire, nowUnixS: sent + timeToLive), wire)
            XCTAssertNil(NhCallSignal.decode(wire, nowUnixS: sent + timeToLive + 1), wire)
            XCTAssertNotNil(NhCallSignal.decode(wire, nowUnixS: sent - 10), wire)
            XCTAssertNil(NhCallSignal.decode(wire, nowUnixS: sent - 11), wire)
        }
    }

    func testMalformedFramesAreHiddenButNotUsed() {
        let broken = [
            "NHCALL2:",
            "NHCALL2:O",
            "NHCALL2:Z|\(callId)|\(sent)",
            "NHCALL2:O|\(callId)|\(sent)",
            "NHCALL2:H|\(callId)|\(sent)|extra",
            "NHCALL2:H|AABBCCDDEEFF0011|\(sent)",
            "NHCALL2:H|aabbccdd|\(sent)",
            "NHCALL2:H|\(callId)|soon",
            "NHCALL2:H|\(callId)|-1",
            "NHCALL2:H|\(callId)|+\(sent)",
            CallFrames.offer(at: sent).replacingOccurrences(of: "|1|", with: "|yes|"),
            CallFrames.offerOfOlderApp(at: sent)
        ]
        for wire in broken {
            XCTAssertNil(NhCallSignal.decode(wire, nowUnixS: sent), wire)
            XCTAssertTrue(NhCallSignal.isCall(wire), "would show as chat: \(wire)")
        }
        for chat in ["", "hello", "NHCALL", "NHCALL: later?", "NHCALLx:O|1", "see NHCALL2:O"] {
            XCTAssertFalse(NhCallSignal.isCall(chat), chat)
        }
    }

    func testOnlyAFreshOfferOfAnotherVersionCounts() {
        XCTAssertEqual(NhCallSignal.callIdOfForeignOffer(CallFrames.offerOfOlderApp(at: sent), nowUnixS: sent), callId)
        XCTAssertNil(NhCallSignal.callIdOfForeignOffer(CallFrames.offerOfOlderApp(at: sent), nowUnixS: sent + 46))
        XCTAssertNil(NhCallSignal.callIdOfForeignOffer(CallFrames.offer(at: sent), nowUnixS: sent))
        XCTAssertNil(NhCallSignal.callIdOfForeignOffer("NHCALL1:H|\(callId)|\(sent)|0|-|-", nowUnixS: sent))
    }

    func testFramesLeaveInTheOrderTheyWereHandedOver() async {
        let line = CallSignalLine()
        let sent = LockIsolated<[Int]>([])
        var last: Task<CallSignalLine.Delivery, Never>?
        for index in 0..<20 {
            last = line.enqueue {
                // Earlier ones take longer.
                try? await Task.sleep(for: .milliseconds(20 - index))
                sent.withValue { $0.append(index) }
                return .sent
            }
        }
        _ = await last?.value
        XCTAssertEqual(sent.value, Array(0..<20))
    }
}

@MainActor
final class CallFlowTests: XCTestCase {
    private let media = FakeCallMedia()
    private let installedLock = ChatNotificationPolicy.isAppLocked

    override func setUp() {
        super.setUp()
        ChatNotificationPolicy.isAppLocked = { false }
    }

    override func tearDown() {
        ChatNotificationPolicy.isAppLocked = installedLock
        super.tearDown()
    }

    func testALockedWalletDoesNotAnswer() async {
        let store = store(media)
        await ringing(store)
        ChatNotificationPolicy.isAppLocked = { true }
        await store.send(.answerCallTapped)
        XCTAssertEqual(store.state.callPhase, .incoming)
        XCTAssertEqual(media.log.value, ["offer"])
    }

    func testAnOfferRingsAndAnsweringConnects() async {
        let store = store(media)
        await receive(CallFrames.offer(), in: store)
        XCTAssertNil(store.state.callPhase, "rings only once the engine took the offer")
        await store.receive(\.callEvent)
        XCTAssertEqual(store.state.callPhase, .incoming)
        XCTAssertEqual(store.state.callPeer, "alice")

        await store.send(.answerCallTapped)
        XCTAssertEqual(store.state.callPhase, .active)
        media.report(.media(NhCallMedia(linked: true, sasCode: "482 193", peerMuted: true, peerCameraOn: true)))
        await store.receive(\.callEvent)
        XCTAssertTrue(store.state.callMediaLinked)
        XCTAssertEqual(store.state.callSasCode, "482 193")
        XCTAssertTrue(store.state.callPeerMuted)
        XCTAssertTrue(store.state.callPeerCameraOn)
        XCTAssertEqual(media.log.value, ["offer", "accept video=true"])

        await store.send(.endCallTapped)
        XCTAssertEqual(store.state.callPhase, .ended)
        XCTAssertFalse(store.state.callMediaLinked)
        XCTAssertNil(store.state.callSasCode)
        XCTAssertEqual(media.log.value.last, "stop goodbye=true")
    }

    func testAnOfferTheEngineRefusesNeverRings() async {
        let broken = FakeCallMedia(works: false)
        let store = store(broken)
        await receive(CallFrames.offer(), in: store)
        await store.receive(\.callEvent)
        XCTAssertNil(store.state.callPhase)
        XCTAssertNil(store.state.incomingOffer)
        XCTAssertEqual(lines(store), [L10n.Nighthawk.Calls.missedReason(NhCallIceConfig.relayMissingSummary)])

        // DarkIRC may hand us the same offer again.
        await receive(CallFrames.offer(), in: store, eventId: "again")
        XCTAssertEqual(lines(store).count, 1)
        XCTAssertEqual(broken.log.value, ["offer"])
    }

    func testADeclinedCallDoesNotRingAgain() async {
        let store = store(media)
        await ringing(store)
        await store.send(.declineCallTapped)
        XCTAssertEqual(store.state.callPhase, .ended)
        XCTAssertEqual(media.log.value, ["offer", "stop goodbye=true"])
        await receive(CallFrames.offer(), in: store, eventId: "replay")
        XCTAssertNil(store.state.incomingOffer)
        XCTAssertEqual(media.log.value.count, 2)
    }

    func testACallThatCannotStartSaysWhy() async {
        let store = store(FakeCallMedia(works: false))
        await store.send(.audioCallTapped)
        XCTAssertEqual(store.state.callPhase, .outgoing)
        await store.receive(\.callEvent)
        XCTAssertEqual(store.state.callPhase, .ended)
        XCTAssertEqual(store.state.diagnosticDetail, NhCallIceConfig.relayMissingSummary)
        XCTAssertEqual(lines(store).last, NhCallIceConfig.relayMissingSummary)
    }

    func testFramesOfOthersAreIgnored() async {
        let store = store(media)
        await store.send(.messageReceived(message(CallFrames.offer(), eventId: "public", channel: "#nighthawk")))
        await store.send(.messageReceived(message(CallFrames.offer(), eventId: "stranger", channel: "nobody")))
        XCTAssertEqual(media.log.value, [])

        await ringing(store)
        for (index, kind) in [NhCallKind.ringing, .hangup, .reject].enumerated() {
            await receive(CallFrames.plain(kind), in: store, from: "bob", eventId: "bob-\(index)")
        }
        await receive(CallFrames.answer(), in: store, from: "bob", eventId: "bob-answer")
        await receive(CallFrames.candidate(), in: store, from: "bob", eventId: "bob-candidate")
        XCTAssertEqual(store.state.callPhase, .incoming)
        XCTAssertEqual(media.log.value, ["offer"])
    }

    func testCandidatesThatArriveBeforeTheirOfferAreKeptForIt() async {
        let store = store(media)
        let early = CallFrames.candidate(port: 1)
        let late = CallFrames.candidate(port: 2)
        await receive(early, in: store, eventId: "early")
        await receive(CallFrames.candidate(port: 3), in: store, from: "bob", eventId: "bob")
        await receive(CallFrames.offer(), in: store)
        await receive(late, in: store, eventId: "late")
        XCTAssertEqual(media.log.value, ["offer", "signal \(early)", "signal \(late)"])
    }

    func testACallerWhoHangsUpBeforeItRingsIsMissed() async {
        let slow = LockIsolated<AsyncStream<NhCallEvent>.Continuation?>(nil)
        var client = media.client
        client.receiveOffer = { _, _, _ in
            let (stream, events) = AsyncStream<NhCallEvent>.makeStream()
            slow.setValue(events)
            return stream
        }
        let store = store(client)
        await receive(CallFrames.offer(), in: store)
        await receive(CallFrames.plain(.hangup), in: store, eventId: "bye")
        slow.value?.yield(.ready)
        slow.value?.finish()
        await store.receive(\.callEvent)
        XCTAssertNil(store.state.callPhase, "the caller is gone already")
        XCTAssertEqual(lines(store), [L10n.Nighthawk.Calls.missed])
    }

    func testAnsweredWithoutVideoIsAnAudioCall() async {
        let store = store(media)
        await store.send(.videoCallTapped)
        await store.receive(\.callEvent)
        let id = store.state.callId
        await receive(CallFrames.plain(.ringing, id: id), in: store, eventId: "ringing")
        XCTAssertTrue(store.state.callPeerRinging)
        await receive(CallFrames.answer(id: id, video: false), in: store, eventId: "answer")
        XCTAssertEqual(store.state.callPhase, .active)
        XCTAssertFalse(store.state.callVideo)
        XCTAssertFalse(store.state.callVideoEnabled)
        XCTAssertEqual(media.log.value, ["start video=true", "answer video=false"])
    }

    func testACallTheEngineEndsIsOverOnce() async {
        let store = store(media)
        await ringing(store)
        await store.send(.answerCallTapped)
        media.report(.ended(.verificationFailed))
        await store.receive(\.callEvent)
        XCTAssertEqual(store.state.callPhase, .ended)
        await receive(CallFrames.plain(.hangup), in: store, eventId: "bye")
        XCTAssertEqual(lines(store).filter { $0 == L10n.Nighthawk.Calls.tampered }.count, 1)
        XCTAssertEqual(lines(store).last, L10n.Nighthawk.Calls.tampered)
        XCTAssertFalse(media.log.value.contains("stop goodbye=true"))

        await receive(CallFrames.offer(), in: store, eventId: "replay")
        XCTAssertNil(store.state.incomingOffer, "a replayed offer must not ring again")
    }

    func testReportsOfAnEarlierCallLeaveTheNextOneAlone() async {
        let store = store(media)
        await store.send(.audioCallTapped)
        let first = store.state.callId
        await store.send(.endCallTapped)
        await store.send(.audioCallTapped)
        XCTAssertNotEqual(store.state.callId, first)
        await store.send(.callEvent(callId: first, .ended(.hungUp)))
        await store.send(.callEvent(callId: first, .media(NhCallMedia(linked: true, sasCode: "000 000"))))
        XCTAssertEqual(store.state.callPhase, .outgoing)
        XCTAssertNil(store.state.callSasCode)
    }

    func testASecondCallDoesNotReplaceTheFirst() async {
        let store = store(media)
        await store.send(.audioCallTapped)
        let id = store.state.callId
        await store.send(.videoCallTapped)
        await receive(CallFrames.offer(), in: store, from: "bob")
        XCTAssertEqual(store.state.callId, id)
        XCTAssertNil(store.state.incomingOffer)
        XCTAssertEqual(media.log.value, ["start video=false"])
    }

    func testAContactWithAnotherVersionLeavesOneNote() async {
        let store = store(media)
        await receive(CallFrames.offerOfOlderApp(), in: store, eventId: "one")
        await receive(CallFrames.offerOfOlderApp(), in: store, eventId: "two")
        XCTAssertEqual(lines(store), [L10n.Nighthawk.Calls.missedUpdateNeeded])
        XCTAssertNil(store.state.callPhase)
    }

    func testARelayProxyOnAnotherHostEndsTheCallBeforeItStarts() async {
        let store = store(media, privacyNetwork: .tor) {
            $0.userStoredPreferences.torSocksHost = { "10.0.0.5" }
            $0.userStoredPreferences.torSocksPort = { "9150" }
        }
        let key = NhCallIceConfig.relayOverNetworkDefaultsKey
        let previous = UserDefaults.standard.object(forKey: key)
        defer { UserDefaults.standard.set(previous, forKey: key) }
        UserDefaults.standard.set(true, forKey: key)

        await store.send(.audioCallTapped)
        XCTAssertNil(store.state.callPhase)
        XCTAssertEqual(store.state.diagnosticDetail, NhCallIceConfig.unsupportedRemoteSocksError)
        await receive(CallFrames.offer(), in: store)
        XCTAssertNil(store.state.callPhase)
        XCTAssertEqual(lines(store), [L10n.Nighthawk.Calls.missedReason(NhCallIceConfig.unsupportedRemoteSocksError)])
        XCTAssertEqual(media.log.value, [])
    }

    // MARK: - Helpers

    private func ringing(_ store: TestStoreOf<Chat>) async {
        await receive(CallFrames.offer(), in: store)
        await store.receive(\.callEvent)
        XCTAssertEqual(store.state.callPhase, .incoming)
    }

    private func receive(_ wire: String, in store: TestStoreOf<Chat>, from peer: String = "alice", eventId: String = "offer") async {
        await store.send(.dmMessageReceived("\(peer)-id", message(wire, eventId: eventId, channel: peer)))
    }

    private func message(_ wire: String, eventId: String, channel: String) -> Chat.State.Message {
        Chat.State.Message(id: eventId, sender: channel, content: wire, channel: channel, isOutgoing: false)
    }

    /// What the chat with alice shows. Never a frame.
    private func lines(_ store: TestStoreOf<Chat>) -> [String] {
        let lines = (store.state.dmMessages["alice-id"] ?? []).map(\.content)
        XCTAssertFalse(lines.contains(where: NhCallSignal.isCall))
        return lines
    }

    private func store(_ media: FakeCallMedia) -> TestStoreOf<Chat> {
        store(media.client)
    }

    private func store(
        _ media: FakeCallMedia,
        privacyNetwork: NighthawkSetting.PrivacyNetwork,
        prepare: (inout DependencyValues) -> Void
    ) -> TestStoreOf<Chat> {
        store(media.client, privacyNetwork: privacyNetwork, prepare: prepare)
    }

    private func store(
        _ client: NhCallMediaClient,
        privacyNetwork: NighthawkSetting.PrivacyNetwork = .direct,
        prepare: (inout DependencyValues) -> Void = { _ in }
    ) -> TestStoreOf<Chat> {
        var state = Chat.State()
        state.connectionState = .connectedDirect
        state.privacyNetwork = privacyNetwork
        state.selectedTab = .direct
        state.dmContacts = ["alice", "bob"].map { name in
            let key = "4wBqpZM9xaSheZzJSMawUKKwhdpChKbZ5eu5ky4Vigw"
            return DmContact(id: "\(name)-id", contactLabel: name, theirPublicB58: key, mySecretB58: key, myPublicB58: key)
        }
        state.selectedDmContact = state.dmContacts[0]
        let store = TestStore(initialState: state, reducer: Chat.init) {
            $0.userStoredPreferences.disableDirectConnection = { false }
            $0.userStoredPreferences.useEmbeddedTor = { false }
            $0.userStoredPreferences.torSocksHost = { nil }
            $0.userStoredPreferences.torSocksPort = { nil }
            $0.continuousClock = TestClock()
            $0.callMedia = client
            prepare(&$0)
        }
        store.exhaustivity = .off
        return store
    }
}

/// Two real engines in one process, without microphones, speakers and cameras.
final class CallEngineTests: XCTestCase {
    private let direct = NhCallIceConfig(icePolicy: .allowDirectWithWarning)

    func testTwoAppsConnectAndSeeTheSameSafetyCode() async throws {
        try XCTSkipUnless(Self.canReachItself(), "this Mac's firewall drops packets to its own address")
        let caller = Side("caller")
        let callee = Side("callee")
        caller.watch(caller.controller.startOutgoing(callId: callId, video: true, iceConfig: direct))
        let offer = try await caller.next("the offer") { $0.signals.first { $0.hasPrefix("NHCALL2:O|") } }
        callee.watch(callee.controller.receiveOffer(callId: callId, offer: offer, iceConfig: direct))
        _ = try await callee.next("ready") { $0.isReady ? true : nil }
        callee.controller.accept(video: true)
        let answer = try await callee.next("the answer") { $0.signals.first { $0.hasPrefix("NHCALL2:A|") } }
        caller.controller.applyAnswer(answer, video: true)
        for (from, to) in [(caller, callee), (callee, caller)] {
            from.forwardCandidates(to: to)
        }

        let callerCode = try await caller.next("the caller's code") { $0.media.linked ? $0.media.sasCode : nil }
        let calleeCode = try await callee.next("the callee's code") { $0.media.linked ? $0.media.sasCode : nil }
        XCTAssertEqual(callerCode, calleeCode)

        callee.controller.setMuted(true)
        _ = try await caller.next("the mute") { $0.media.peerMuted ? true : nil }

        XCTAssertTrue(caller.controller.hasActiveCall)
        caller.controller.stop(sayGoodbye: true)
        XCTAssertFalse(caller.controller.hasActiveCall)
        _ = try await caller.next("the hangup frame") { $0.signals.first { $0.hasPrefix("NHCALL2:H|") } }
        let reason = try await callee.next("the end") { $0.end }
        XCTAssertEqual(reason, .hungUp)
        XCTAssertFalse(callee.controller.hasActiveCall)
    }

    func testARelayOnlyCallWithoutARelayFails() async throws {
        let caller = Side("caller")
        caller.watch(caller.controller.startOutgoing(callId: callId, video: false, iceConfig: NhCallIceConfig()))
        _ = try await caller.next("the failure") { $0.isFailed ? true : nil }
        XCTAssertFalse(caller.controller.hasActiveCall)
        XCTAssertTrue(caller.signals.isEmpty)
    }

    func testAProxyOnAnotherHostIsRefused() {
        for host in ["10.0.0.5", "::1"] {
            let config = NhCallIceConfig(
                iceServers: ["turns:turn.example.org:443"],
                relaySocksPort: 9150,
                relaySocksUseInProcessAuth: false,
                relaySocksHost: host
            )
            XCTAssertTrue(config.hasUnsupportedRemoteRelaySocks)
            XCTAssertThrowsError(try NhRtcMediaController.makeEngine(config))
        }
    }

    /// The engines offer the address of this Mac, never loopback. Its firewall can drop what they send there.
    private static func canReachItself() -> Bool {
        let any = "0.0.0.0"
        guard let finder = UdpSocket(on: any), let own = finder.sourceAddress(towards: "192.0.2.1"),
              let sender = UdpSocket(on: any), let receiver = UdpSocket(on: any)
        else { return false }
        return sender.send(to: own, port: receiver.port) && receiver.receives(withinSeconds: 1)
    }

    private final class UdpSocket {
        private let descriptor = socket(AF_INET, SOCK_DGRAM, 0)
        private static let size = socklen_t(MemoryLayout<sockaddr_in>.size)

        init?(on host: String) {
            guard Self.with(host, 0, { bind(descriptor, $0, Self.size) }) == 0 else { return nil }
        }

        deinit {
            close(descriptor)
        }

        var port: UInt16 { UInt16(bigEndian: name.sin_port) }

        func sourceAddress(towards host: String) -> String? {
            guard Self.with(host, 80, { connect(descriptor, $0, Self.size) }) == 0 else { return nil }
            return String(cString: inet_ntoa(name.sin_addr))
        }

        func send(to host: String, port: UInt16) -> Bool {
            Self.with(host, port) { sendto(descriptor, "?", 1, 0, $0, Self.size) } == 1
        }

        func receives(withinSeconds seconds: Int) -> Bool {
            var limit = timeval(tv_sec: seconds, tv_usec: 0)
            setsockopt(descriptor, SOL_SOCKET, SO_RCVTIMEO, &limit, socklen_t(MemoryLayout<timeval>.size))
            var byte: UInt8 = 0
            return recv(descriptor, &byte, 1, 0) == 1
        }

        private var name: sockaddr_in {
            var address = sockaddr_in()
            var size = Self.size
            _ = withUnsafeMutablePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(descriptor, $0, &size) }
            }
            return address
        }

        private static func with<Result>(_ host: String, _ port: UInt16, _ body: (UnsafePointer<sockaddr>) -> Result) -> Result {
            var address = sockaddr_in()
            address.sin_family = sa_family_t(AF_INET)
            address.sin_port = port.bigEndian
            address.sin_addr.s_addr = inet_addr(host)
            return withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1, body)
            }
        }
    }

    /// One app: its controller and everything it reported.
    private final class Side: @unchecked Sendable {
        let controller = NhRtcMediaController(usesDevices: false)
        private let name: String
        private let events = LockIsolated<[NhCallEvent]>([])
        private var tasks: [Task<Void, Never>] = []

        init(_ name: String) {
            self.name = name
        }

        deinit {
            tasks.forEach { $0.cancel() }
            controller.stop()
        }

        func watch(_ stream: AsyncStream<NhCallEvent>) {
            tasks.append(Task { [events] in
                for await event in stream {
                    events.withValue { $0.append(event) }
                }
            })
        }

        func forwardCandidates(to other: Side) {
            tasks.append(Task { [events, controller = other.controller] in
                var sent = 0
                while !Task.isCancelled {
                    let candidates = events.value.flatMap(\.wires).filter { $0.hasPrefix("NHCALL2:C|") }
                    candidates.dropFirst(sent).forEach(controller.applySignal)
                    sent = candidates.count
                    try? await Task.sleep(for: .milliseconds(50))
                }
            })
        }

        var signals: [String] { events.value.flatMap(\.wires) }
        var isReady: Bool { events.value.contains(.ready) }
        var isFailed: Bool { events.value.contains(.failed) }

        var media: NhCallMedia {
            events.value.reversed().lazy.compactMap { if case let .media(media) = $0 { media } else { nil } }.first ?? NhCallMedia()
        }

        var end: NhCallEndReason? {
            events.value.lazy.compactMap { if case let .ended(reason) = $0 { reason } else { nil } }.first
        }

        func next<Value>(_ what: String, _ find: (Side) -> Value?) async throws -> Value {
            for _ in 0..<400 {
                if let value = find(self) { return value }
                try await Task.sleep(for: .milliseconds(50))
            }
            return try XCTUnwrap(nil as Value?, "\(name) never got \(what)")
        }
    }
}

private extension NhCallEvent {
    var wires: [String] {
        if case let .signals(wires) = self { wires } else { [] }
    }
}

final class CallVideoTests: XCTestCase {
    func testVideoSurvivesEncodingAndDecoding() throws {
        let frames = LockIsolated<[RtcVideoFrame]>([])
        let encoder = NhVideoEncoder { frame in frames.withValue { $0.append(frame) } }
        for index in 0..<20 {
            if index == 10 {
                encoder.tune(bitrate: 200_000, keyframeWanted: true)
            }
            let time = CMTime(value: CMTimeValue(index), timescale: 15)
            encoder.encode(try picture(width: 320, height: 240), at: time, rotation: .deg90)
            Thread.sleep(forTimeInterval: 0.02)
        }
        waitUntil { frames.value.count >= 20 }
        encoder.stop()

        let sent = frames.value
        XCTAssertEqual(sent.count, 20)
        XCTAssertTrue(sent[0].keyframe)
        XCTAssertTrue(sent[10].keyframe, "a wanted keyframe must come with the next picture")
        XCTAssertFalse(sent[1].keyframe)
        XCTAssertEqual(sent[15].timestampUs, 1_000_000)
        XCTAssertEqual(NhH264.splitAnnexB(sent[0].payload).filter(NhH264.isParameterSet).count, 2)

        let shown = LockIsolated<[(Int, CGImagePropertyOrientation)]>([])
        let decoder = NhVideoDecoder { picture in
            shown.withValue { $0.append((CVPixelBufferGetWidth(picture.pixels), picture.orientation)) }
        }
        sent.forEach(decoder.decode)
        waitUntil { shown.value.count >= 20 }
        decoder.stop()
        XCTAssertEqual(shown.value.count, 20)
        XCTAssertTrue(shown.value.allSatisfy { $0 == (320, .right) })
    }

    /// The old code kept the time in 32 bits and crashed once the phone had been on for 13 hours.
    func testTimestampsOfAPhoneThatHasBeenOnForWeeks() throws {
        let frames = LockIsolated<[RtcVideoFrame]>([])
        let encoder = NhVideoEncoder { frame in frames.withValue { $0.append(frame) } }
        encoder.encode(try picture(width: 320, height: 240), at: CMTime(value: 3_000_000, timescale: 1), rotation: .deg0)
        waitUntil { !frames.value.isEmpty }
        encoder.stop()
        XCTAssertEqual(frames.value.first?.timestampUs, 3_000_000_000_000)
    }

    func testDecoderFollowsAChangedPictureSize() throws {
        let sps320 = Data([0x67, 0x42, 0xC0, 0x1E, 0xF4, 0x0A, 0x0F, 0xC8])
        let sps640 = Data([0x67, 0x42, 0xC0, 0x1E, 0xF4, 0x05, 0x01, 0xEC, 0x80])
        let pps = Data([0x68, 0xCE, 0x3C, 0x80])
        let decoder = NhVideoDecoder { _ in }
        defer { decoder.stop() }
        for (sps, width, height) in [(sps320, 320, 240), (sps640, 640, 480)] as [(Data, Int32, Int32)] {
            decoder.decode(RtcVideoFrame(keyframe: true, timestampUs: 0, rotation: .deg0, payload: NhH264.annexB([sps, pps])))
            let size = CMVideoFormatDescriptionGetDimensions(try XCTUnwrap(decoder.format))
            XCTAssertEqual([size.width, size.height], [width, height])
        }
    }

    func testH264UnitsSurviveBothForms() {
        let nals = [Data([0x67, 1, 0, 0]), Data([0x68, 2]), Data([0x65, 0, 0, 3, 1, 9])]
        // A unit never ends in zeros, so the first one loses them to the start code after it.
        let split = [Data([0x67, 1]), nals[1], nals[2]]
        XCTAssertEqual(NhH264.splitAnnexB(NhH264.annexB(split)), split)
        XCTAssertEqual(NhH264.splitAnnexB(Data([0, 0, 1, 0x65, 7, 0, 0, 1, 0x41])), [Data([0x65, 7]), Data([0x41])])
        XCTAssertEqual(NhH264.splitLengthPrefixed(NhH264.lengthPrefixed(nals)), nals)
        XCTAssertEqual(NhH264.splitLengthPrefixed(Data([0, 0, 0, 9, 1])), [], "longer than the data")
        XCTAssertEqual(NhH264.splitAnnexB(Data()), [])
    }

    func testRotationIsTheNearestQuarterTurn() {
        let turns: [(CGFloat, RtcVideoRotation)] = [(0, .deg0), (90, .deg90), (181, .deg180), (270, .deg270), (360, .deg0), (-90, .deg270)]
        for (degrees, rotation) in turns {
            XCTAssertEqual(RtcVideoRotation(degrees: degrees), rotation, "\(degrees)")
        }
    }

    private func picture(width: Int, height: Int) throws -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        let options = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary
        CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, options, &buffer)
        return try XCTUnwrap(buffer)
    }

    private func waitUntil(_ condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(10)
        while !condition(), Date() < deadline {
            Thread.sleep(forTimeInterval: 0.02)
        }
    }
}

final class CallAudioTests: XCTestCase {
    func testMicrophoneBuffersBecomeWholeFrames() throws {
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
        let framer = try XCTUnwrap(NhMicrophoneFramer(format: format))
        var frames: [Data] = []
        for _ in 0..<10 {
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1_000))
            buffer.frameLength = 1_000
            for index in 0..<1_000 {
                buffer.floatChannelData?[0][index] = 0.5
                buffer.floatChannelData?[1][index] = -1
            }
            frames += framer.frames(from: buffer)
        }
        // 10,000 samples hold ten frames of 960.
        XCTAssertEqual(frames.count, 10)
        XCTAssertTrue(frames.allSatisfy { $0.count == NhCallAudio.frameBytes })
        let sample = frames[5].withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 0, as: Int16.self) }
        XCTAssertEqual(Double(Int16(littleEndian: sample)), 16_384, accuracy: 40, "the voice is in the first channel")
    }

    func testMicrophonesWithAnotherRateAreResampled() throws {
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
        let framer = try XCTUnwrap(NhMicrophoneFramer(format: format))
        var count = 0
        for _ in 0..<50 {
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 320))
            buffer.frameLength = 320
            count += framer.frames(from: buffer).count
        }
        XCTAssertEqual(Double(count), 50, accuracy: 2)
    }

    func testSpeakerFramesKeepTheirSamples() throws {
        var pcm = Data()
        for index in 0..<NhCallAudio.frameSamples {
            withUnsafeBytes(of: Int16(index == 1 ? -32_768 : 16_384).littleEndian) { pcm.append(contentsOf: $0) }
        }
        let buffer = try XCTUnwrap(NhCallAudio.speakerBuffer(pcm))
        XCTAssertEqual(buffer.frameLength, 960)
        XCTAssertEqual(buffer.floatChannelData?[0][0], 0.5)
        XCTAssertEqual(buffer.floatChannelData?[0][1], -1)
        XCTAssertNil(NhCallAudio.speakerBuffer(pcm.dropLast()))
    }

    /// A call can end while its audio still starts. The microphone must stay off afterwards.
    func testStoppedAudioStaysOff() {
        let pushes = LockIsolated(0)
        for _ in 0..<3 {
            let audio = NhCallAudio(push: { _ in pushes.withValue { $0 += 1 } }, pull: { nil })
            audio.stop()
            audio.start()
        }
        Thread.sleep(forTimeInterval: 0.3)
        XCTAssertEqual(pushes.value, 0)
    }
}
