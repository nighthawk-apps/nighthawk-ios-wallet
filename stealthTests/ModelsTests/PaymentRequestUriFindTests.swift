import DarkfiCore
import Models
import XCTest

final class PaymentRequestUriFindTests: XCTestCase {
    private let sampleB58Key = "4wBqpZM9xaSheZzJSMawUKKwhdpChKbZ5eu5ky4Vigw"

    func testFindDrkInvoiceInChatLine() {
        let line = "please pay drk:drk1abc?amount=1.25&memo=bHVuY2g thanks"
        let parsed = PaymentRequestUri.find(in: line)
        XCTAssertEqual(parsed?.address, "drk1abc")
        XCTAssertEqual(parsed?.amount, "1.25")
        XCTAssertEqual(parsed?.memo, "lunch")
    }

    func testInviteUriRoundTrip() {
        let contact = NighthawkContact(
            id: "alice",
            nickname: "alice",
            dmPublicKey: "deadbeef",
            walletAddress: "drk1xyz"
        )
        XCTAssertEqual(NighthawkContacts.inviteUri(contact), "drk:drk1xyz")
        let parsed = NighthawkContacts.parseInvite(NighthawkContacts.inviteUri(contact) ?? "")
        XCTAssertEqual(parsed?.walletAddress, "drk1xyz")
        XCTAssertFalse(NighthawkContacts.safetyNumber(dmPublicKey: "deadbeef", walletAddress: "drk1xyz").isEmpty)
    }

    func testClearnetLinkGuard() {
        XCTAssertTrue(ChatLinkGuard.isClearnetHttp("https://example.com"))
        XCTAssertFalse(ChatLinkGuard.isClearnetHttp("drk:drk1abc"))
    }

    func testContactCardUriExcludesDrkAddressAndRoundTrips() throws {
        let uri = try XCTUnwrap(
            NighthawkContacts.contactCardUri(
                nhId: "nhid1alice000000000000001",
                dmPublicKey: sampleB58Key,
                dmEpoch: 3,
                nickname: "Alice"
            )
        )
        XCTAssertTrue(uri.hasPrefix("nighthawk://card?"))
        XCTAssertFalse(uri.contains("drk:"))
        XCTAssertFalse(uri.contains("drk1"))
        XCTAssertFalse(uri.contains("addr="))

        let parsed = try XCTUnwrap(NighthawkContacts.parseInvite(uri))
        XCTAssertEqual(parsed.nhId, "nhid1alice000000000000001")
        XCTAssertEqual(parsed.dmPublicKey, sampleB58Key)
        XCTAssertEqual(parsed.dmEpoch, 3)
        XCTAssertEqual(parsed.nickname, "Alice")
        XCTAssertEqual(parsed.capabilities, NighthawkIdentityBridge.defaultCapabilities)
        XCTAssertTrue(parsed.ratchetCapable)
        XCTAssertNil(parsed.walletAddress)
    }

    func testParseInviteJsonCard() throws {
        let json = """
        {"id":"nhid1bob000000000000002","dm":"\(sampleB58Key)","ep":2,"cap":["dm","dr","rtc-audio"],"nick":"Bob"}
        """
        let parsed = try XCTUnwrap(NighthawkContacts.parseInvite(json))
        XCTAssertEqual(parsed.nhId, "nhid1bob000000000000002")
        XCTAssertEqual(parsed.dmPublicKey, sampleB58Key)
        XCTAssertEqual(parsed.dmEpoch, 2)
        XCTAssertEqual(parsed.capabilities, ["dm", "dr", "rtc-audio"])
        XCTAssertTrue(parsed.ratchetCapable)
        XCTAssertEqual(parsed.nickname, "Bob")
    }

    func testParseContactCardAllFormats() throws {
        let legacy = try XCTUnwrap(
            NighthawkIdentityBridge.parseContactCard("nighthawk://contact?nick=Ada&k=dmPk123&addr=drk1xyz&dr=1")
        )
        XCTAssertEqual(legacy.nickname, "Ada")
        XCTAssertEqual(legacy.dmPublicKeyB58, "dmPk123")
        XCTAssertEqual(legacy.walletAddress, "drk1xyz")
        XCTAssertTrue(legacy.ratchetCapable)

        let pubkeyMarker = try XCTUnwrap(
            NighthawkIdentityBridge.parseContactCard("add me !darkfi-dm-pubkey:\(sampleB58Key) please")
        )
        XCTAssertEqual(pubkeyMarker.dmPublicKeyB58, sampleB58Key)

        let drk = try XCTUnwrap(NighthawkIdentityBridge.parseContactCard("drk:drk1abc?amount=1.5"))
        XCTAssertEqual(drk.walletAddress, "drk1abc")
        XCTAssertEqual(drk.dmPublicKeyB58, "")

        let rawKey = try XCTUnwrap(NighthawkIdentityBridge.parseContactCard(sampleB58Key))
        XCTAssertEqual(rawKey.dmPublicKeyB58, sampleB58Key)
        XCTAssertNil(rawKey.nhid)
    }

    func testNhidDerivationRejectsBadInputAndIsDeterministic() throws {
        // The FFI needs a 22-word phrase and a 32-byte root.
        XCTAssertNil(NighthawkIdentityBridge.nhidRootFromWalletMnemonic(["abandon", "ability"]))
        XCTAssertNil(NighthawkIdentityBridge.deriveNhIdentity(nhidRoot: Data()))
        XCTAssertNil(NighthawkIdentityBridge.deriveNhIdentity(nhidRoot: Data(repeating: 1, count: 31)))

        let root = Data(repeating: 1, count: 32)
        let first = try XCTUnwrap(NighthawkIdentityBridge.deriveNhIdentity(nhidRoot: root))
        let again = try XCTUnwrap(NighthawkIdentityBridge.deriveNhIdentity(nhidRoot: root))
        XCTAssertTrue(first.nhid.hasPrefix("nhid1"))
        XCTAssertFalse(first.dmPublicKeyB58.isEmpty)
        XCTAssertEqual(first.nhid, again.nhid)
        XCTAssertEqual(first.dmPublicKeyB58, again.dmPublicKeyB58)

        // A new persona is a new ID; a new DM epoch keeps the ID and rotates the DM key.
        let persona = try XCTUnwrap(NighthawkIdentityBridge.deriveNhIdentity(nhidRoot: root, personaIndex: 1))
        XCTAssertNotEqual(persona.nhid, first.nhid)
        let rotated = try XCTUnwrap(NighthawkIdentityBridge.deriveNhIdentity(nhidRoot: root, dmEpoch: 1))
        XCTAssertEqual(rotated.nhid, first.nhid)
        XCTAssertNotEqual(rotated.dmPublicKeyB58, first.dmPublicKeyB58)
    }

    func testSymmetricNhidSafetyNumber() {
        let a = NighthawkContacts.safetyNumber(localNhid: "nhid1alice", peerNhid: "nhid1bob")
        let b = NighthawkContacts.safetyNumber(localNhid: "nhid1bob", peerNhid: "nhid1alice")
        XCTAssertEqual(a, b)
        let groups = a.split(separator: " ")
        XCTAssertEqual(groups.count, 10)
        XCTAssertTrue(groups.allSatisfy { $0.count == 5 && $0.allSatisfy(\.isNumber) })
    }

    func testNighthawkContactStorePersistsNhidFields() {
        NighthawkContactStore.removeAll()
        defer { NighthawkContactStore.removeAll() }

        let contact = NighthawkContact(
            id: "alice",
            nickname: "Alice",
            dmPublicKey: sampleB58Key,
            ratchetCapable: true,
            nhId: "nhid1alice99",
            dmEpoch: 4,
            capabilities: ["dm", "dr"]
        )
        _ = NighthawkContactStore.upsert(contact, syncAddressBook: false)

        let loaded = NighthawkContactStore.findByNhId("nhid1alice99")
        XCTAssertEqual(loaded?.nhId, "nhid1alice99")
        XCTAssertEqual(loaded?.dmEpoch, 4)
        XCTAssertEqual(loaded?.capabilities, ["dm", "dr"])
        XCTAssertTrue(loaded?.ratchetCapable ?? false)
    }

    func testRustGoldenSignedContactCardVerifiesEd25519AndRejectsTampering() throws {
        let rustNhid = "nhid1qyupvxfsu2zhgqck7htzn9ast94qllh84capzje2uz9g53p4cy2vuj6z4w9"
        let rustDmPub = "Edhj23NJGsp7VhWuBWvhr28ALakgFoeyDvPFS4MsyHR6"
        let rustSig = "5IMyKUNp3vwaXfVr-6-kMuP4L_6Nbp7d8a2CS8KQTNipbKk9ex-9cOH1lFuHN-Podv6C1Dw9T9kNSr7O2MW9DA"
        let goldenUri =
            "nighthawk://card?id=\(rustNhid)&k=\(rustDmPub)&e=1&cap=dm,dr,rtc-audio,rtc-video&ts=1700000000&sig=\(rustSig)&n=Alice"

        let parsed = try XCTUnwrap(NighthawkIdentityBridge.parseContactCard(goldenUri))
        XCTAssertEqual(parsed.sourceKind, "card_uri")
        XCTAssertEqual(parsed.nhid, rustNhid)
        XCTAssertEqual(parsed.dmPublicKeyB58, rustDmPub)
        XCTAssertEqual(parsed.dmEpoch, 1)
        XCTAssertEqual(parsed.nickname, "Alice")
        XCTAssertEqual(parsed.timestampUnix, 1_700_000_000)
        XCTAssertTrue(parsed.signatureVerified)
        XCTAssertTrue(parsed.ratchetCapable)
        XCTAssertNil(NighthawkIdentityBridge.diagnoseCardError(goldenUri))

        // Embedded inside a message still verifies.
        let embedded = try XCTUnwrap(NighthawkIdentityBridge.parseContactCard("Hey! Add me (\(goldenUri)) thanks"))
        XCTAssertTrue(embedded.signatureVerified)

        // JSON mirror verifies.
        // swiftlint:disable:next line_length
        let goldenJson = #"{"id":"\#(rustNhid)","k":"\#(rustDmPub)","e":1,"cap":["dm","dr","rtc-audio","rtc-video"],"ts":1700000000,"sig":"\#(rustSig)","n":"Alice"}"#
        let parsedJson = try XCTUnwrap(NighthawkIdentityBridge.parseContactCard(goldenJson))
        XCTAssertTrue(parsedJson.signatureVerified)

        // Tampering epoch, nick, capabilities, or sig MUST fail closed.
        let tamperedEpoch = goldenUri.replacingOccurrences(of: "&e=1&", with: "&e=2&")
        XCTAssertNil(NighthawkIdentityBridge.parseContactCard(tamperedEpoch))
        XCTAssertNotNil(NighthawkIdentityBridge.diagnoseCardError(tamperedEpoch))

        let tamperedNick = goldenUri.replacingOccurrences(of: "&n=Alice", with: "&n=Mallory")
        XCTAssertNil(NighthawkIdentityBridge.parseContactCard(tamperedNick))

        let tamperedCap = goldenUri.replacingOccurrences(of: "rtc-video", with: "rtc-screen")
        XCTAssertNil(NighthawkIdentityBridge.parseContactCard(tamperedCap))

        let tamperedSig = goldenUri.replacingOccurrences(of: rustSig, with: "A\(rustSig.dropFirst())")
        XCTAssertNil(NighthawkIdentityBridge.parseContactCard(tamperedSig))
    }
}
