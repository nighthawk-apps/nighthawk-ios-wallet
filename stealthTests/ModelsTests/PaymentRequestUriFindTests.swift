import DarkfiCore
@testable import Models
import Utils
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

    /// Two amounts in one link: one wallet would pay the first and another the second.
    func testALinkThatCanBeReadInTwoWaysIsRefused() {
        XCTAssertNil(PaymentRequestUri.parse("drk:drk1abc?amount=1&amount=1000"))
        XCTAssertNil(PaymentRequestUri.parse("drk:drk1abc?amount=1&AMOUNT=1000"))
        XCTAssertNil(PaymentRequestUri.parse("drk:drk1abc?amount=1&token=USDC"), "would be paid in DRK")
        XCTAssertNotNil(PaymentRequestUri.parse("drk:drk1abc?amount=1&token=drk"))
    }

    func testAnImpossibleAmountRefusesTheLink() {
        let bad = ["0", "-1", "1e9", "1,5", "0.000000001", "21000001", "abc", String(repeating: "0", count: 64) + "1"]
        for amount in bad {
            XCTAssertNil(PaymentRequestUri.parse("drk:drk1abc?amount=\(amount)"), amount)
        }
        XCTAssertEqual(PaymentRequestUri.parse("drk:drk1abc?amount=21000000")?.amount, "21000000")
        XCTAssertEqual(PaymentRequestUri.parse("drk:drk1abc?amount=")?.address, "drk1abc")
    }

    func testAnImpossibleAddressRefusesTheLink() {
        XCTAssertNil(PaymentRequestUri.parse("drk:?amount=1"))
        XCTAssertNil(PaymentRequestUri.parse("drk:drk1 abc"))
        XCTAssertNil(PaymentRequestUri.parse("drk:drk1\u{0007}abc"))
        XCTAssertNil(PaymentRequestUri.parse("drk:" + String(repeating: "a", count: 257)))
    }

    /// A memo is shown before the payment. One that cannot be read is left out, not shown as it is.
    func testAMemoThatCannotBeReadIsLeftOut() {
        let link = { (memo: String) in PaymentRequestUri.parse("drk:drk1abc?amount=1&memo=\(memo)") }
        for memo in ["coffee", "%%%", Data("a\u{0007}b".utf8).base64EncodedString(), Data(count: 256).base64EncodedString()] {
            XCTAssertEqual(link(memo)?.amount, "1", memo)
            XCTAssertNil(link(memo)?.memo, memo)
        }
        // Not escaped, not padded, and in the alphabet for URLs.
        XCTAssertEqual(link("YT5+Yj8+")?.memo, "a>~b?>")
        XCTAssertEqual(link("YT5-Yj8-")?.memo, "a>~b?>")
        XCTAssertEqual(link("bHVuY2g")?.memo, "lunch")
    }

    func testARequestIsMadeOnlyForAnAmountThatTheOtherWalletAccepts() {
        XCTAssertEqual(PaymentRequestUri.build(address: "drk1abc", amount: "21000001", memo: nil, separator: "."), "drk:drk1abc")
    }

    /// The Keychain cannot be read while the phone is locked. A save would then replace all contacts.
    func testContactsThatCannotBeReadAreNotAnEmptyList() {
        XCTAssertEqual(NighthawkContactStore.decode(nil, status: errSecItemNotFound), [])
        XCTAssertNil(NighthawkContactStore.decode(nil, status: errSecInteractionNotAllowed))
        XCTAssertNil(NighthawkContactStore.decode(Data("broken".utf8), status: errSecSuccess))
        XCTAssertEqual(NighthawkContactStore.decode(Data("[]".utf8), status: errSecSuccess), [])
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
        // Nothing to sign without an NHID root: the bare DM key, with no nickname or address.
        XCTAssertEqual(uri, sampleB58Key)
        XCTAssertFalse(uri.contains("nighthawk://contact"))
        XCTAssertFalse(uri.contains("drk:"))

        let parsed = try XCTUnwrap(NighthawkContacts.parseInvite(uri))
        XCTAssertEqual(parsed.dmPublicKey, sampleB58Key)
        XCTAssertEqual(parsed.nickname, "")
        XCTAssertFalse(parsed.ratchetCapable)
        XCTAssertNil(parsed.nhId)
        XCTAssertNil(parsed.walletAddress)
    }

    func testParseInviteJsonCard() throws {
        let json = """
        {"id":"nhid1bob000000000000002","dm":"\(sampleB58Key)","ep":2,"cap":["dm","dr","rtc-audio"],"nick":"Bob"}
        """
        // An unsigned JSON card is not a card: only blackhawk-verified cards parse.
        XCTAssertNil(NighthawkIdentityBridge.parseContactCard(json))
    }

    func testParseContactCardAllFormats() throws {
        XCTAssertNil(
            NighthawkIdentityBridge.parseContactCard("nighthawk://contact?nick=Ada&k=dmPk123&addr=drk1xyz&dr=1")
        )
        let spoofed = try XCTUnwrap(
            NighthawkIdentityBridge.parseContactCard(
                "nighthawk://contact?nick=Ada&id=nhid1spoof&ep=9&k=\(sampleB58Key)&addr=drk1xyz"
            )
        )
        XCTAssertFalse(spoofed.signatureVerified)
        XCTAssertEqual(spoofed.dmPublicKeyB58, sampleB58Key)
        XCTAssertNil(spoofed.nickname)
        XCTAssertNil(spoofed.nhid)
        XCTAssertNil(spoofed.walletAddress)
        XCTAssertEqual(spoofed.capabilities, ["dm"])
        XCTAssertFalse(spoofed.ratchetCapable)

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

    func testSymmetricNhidSafetyNumber() throws {
        // blackhawk computes it, so iOS shows the same number as Android and desktop.
        let alice = try XCTUnwrap(NighthawkIdentityBridge.deriveNhIdentity(nhidRoot: Data(repeating: 1, count: 32))).nhid
        let bob = try XCTUnwrap(NighthawkIdentityBridge.deriveNhIdentity(nhidRoot: Data(repeating: 2, count: 32))).nhid
        let a = NighthawkContacts.safetyNumber(localNhid: alice, peerNhid: bob)
        let b = NighthawkContacts.safetyNumber(localNhid: bob, peerNhid: alice)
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

    func testSignedCardsCarryThePostQuantumKeyAndOldCardsAreRejected() throws {
        // A v1 card (signed before cards carried an ML-KEM key) must not come back as a
        // verified contact without a post-quantum key.
        let rustNhid = "nhid1qyupvxfsu2zhgqck7htzn9ast94qllh84capzje2uz9g53p4cy2vuj6z4w9"
        let rustDmPub = "Edhj23NJGsp7VhWuBWvhr28ALakgFoeyDvPFS4MsyHR6"
        let v1Sig = "5IMyKUNp3vwaXfVr-6-kMuP4L_6Nbp7d8a2CS8KQTNipbKk9ex-9cOH1lFuHN-Podv6C1Dw9T9kNSr7O2MW9DA"
        let v1Card =
            "nighthawk://card?id=\(rustNhid)&k=\(rustDmPub)&e=1&cap=dm,dr,rtc-audio,rtc-video&ts=1700000000&sig=\(v1Sig)&n=Alice"
        XCTAssertNil(NighthawkIdentityBridge.parseContactCard(v1Card))
        XCTAssertEqual(NighthawkIdentityBridge.diagnoseCardError(v1Card), .signatureInvalid)
        XCTAssertEqual(NighthawkIdentityBridge.diagnoseCardError("nighthawk://card?id=\(rustNhid)"), .notAContact)
        XCTAssertNil(NighthawkIdentityBridge.diagnoseCardError(rustDmPub))

        // A fresh card signs the ML-KEM key; it round-trips verified, embedded or not.
        let root = Data(repeating: 7, count: 32)
        let identity = try XCTUnwrap(NighthawkIdentityBridge.deriveNhIdentity(nhidRoot: root))
        let card = NighthawkIdentityBridge.formatContactCard(
            nhidRoot: root,
            dmPublicKeyB58: identity.dmPublicKeyB58,
            nickname: "Alice",
            timestampUnix: 1_700_000_000
        )
        XCTAssertTrue(card.hasPrefix("nighthawk://card?"))
        let parsed = try XCTUnwrap(NighthawkIdentityBridge.parseContactCard(card))
        XCTAssertTrue(parsed.signatureVerified)
        XCTAssertEqual(parsed.nhid, identity.nhid)
        XCTAssertNotNil(parsed.pqPublicB64)
        XCTAssertTrue(parsed.ratchetCapable)
        XCTAssertEqual(try NighthawkIdentityBridge.pqKeyBytes(parsed.pqPublicB64)?.count, 1184)
        XCTAssertTrue(parsed.capabilities.contains("pq"))
        XCTAssertTrue(parsed.capabilities.contains("omr4"))
        XCTAssertLessThanOrEqual(card.utf8.count, 2_000)
        let embedded = try XCTUnwrap(NighthawkIdentityBridge.parseContactCard("Add me (\(card)) thanks"))
        XCTAssertTrue(embedded.signatureVerified)

        // Tampering with the nickname or swapping the ML-KEM key fails closed.
        XCTAssertNil(NighthawkIdentityBridge.parseContactCard(card.replacingOccurrences(of: "&n=Alice", with: "&n=Mallory")))
        let other = try XCTUnwrap(NighthawkIdentityBridge.deriveNhIdentity(nhidRoot: Data(repeating: 8, count: 32)))
        let otherCard = NighthawkIdentityBridge.formatContactCard(nhidRoot: Data(repeating: 8, count: 32), dmPublicKeyB58: other.dmPublicKeyB58)
        let otherPq = try XCTUnwrap(NighthawkIdentityBridge.parseContactCard(otherCard)?.pqPublicB64)
        let mine = try XCTUnwrap(parsed.pqPublicB64)
        XCTAssertNil(NighthawkIdentityBridge.parseContactCard(card.replacingOccurrences(of: mine, with: otherPq)))
    }

    func testALoneLinkOrReceiptIsShownAsItsCardOnly() {
        let link = "drk:fRGoBKrJuxKutPqQVGu6Mpp94uEREg6yDG9MZponXoJ1KzMGEeSAtjxm?amount=2"
        XCTAssertTrue(ChatPaymentText.isOnlyPayment(" \(link) "))
        XCTAssertTrue(ChatPaymentText.isOnlyPayment("\(ChatReceiptCodec.prefix)|broadcasted|r-1|2|fRGo|-|-"))
        XCTAssertTrue(ChatPaymentText.isOnlyPayment("  NHPAY1:abc123"))
        XCTAssertFalse(ChatPaymentText.isOnlyPayment("for the coffee \(link)"))
        XCTAssertFalse(ChatPaymentText.isOnlyPayment("hello"))
    }

    func testChatWalletFrameHelpersAndNoticeOnlyTransaction() {
        XCTAssertTrue(ChatWalletFrames.isClueKeyFrame("  NHCLUE1:chunk"))
        XCTAssertTrue(ChatWalletFrames.isPaymentNoticeFrame("NHPAY1:frame"))
        XCTAssertTrue(ChatWalletFrames.isReservedWalletFrame("  NHCLUE1:chunk"))
        XCTAssertTrue(ChatWalletFrames.isReservedWalletFrame("NHPAY1:frame"))
        XCTAssertFalse(ChatWalletFrames.isReservedWalletFrame("hello"))
        XCTAssertEqual(ChatWalletFrames.canonicalDedupEventId("NHMSG:ABCDEF0123456789"), "nhmsg:abcdef0123456789")
        XCTAssertEqual(ChatWalletFrames.canonicalDedupEventId("Local-ABC"), "Local-ABC")

        let drkNotice = DarkfiPaymentNotice(
            isOutgoing: false,
            valueAtomic: 150_000_000,
            tokenId: "241vANigf1Cy3ytjM1KHXiVECxgxdK4yApddL8KcLssb",
            tokenLabel: nil,
            recipientAddress: "drk1dest",
            claimedTxHash: "claimed",
            status: .pending
        )
        XCTAssertEqual(ChatWalletFrames.formatNoticeAmount(drkNotice), "1.5 DRK")

        let customNotice = DarkfiPaymentNotice(
            isOutgoing: true,
            valueAtomic: 200_000_000,
            tokenId: "abcdef0123456789",
            tokenLabel: "DAO",
            recipientAddress: "drk1dest",
            claimedTxHash: "claimed",
            status: .sent
        )
        XCTAssertEqual(ChatWalletFrames.formatNoticeAmount(customNotice), "2 DAO")

        let noticeTx = TransactionState(
            fee: 0,
            id: "notice:\(String(repeating: "a", count: 64))",
            status: .received,
            drkAmount: 100_000_000
        )
        XCTAssertTrue(noticeTx.isNoticeOnly)
        XCTAssertNil(noticeTx.viewOnlineURL(for: "testnet"))

        let realTx = TransactionState(
            fee: 0,
            id: String(repeating: "b", count: 64),
            status: .received,
            drkAmount: 100_000_000
        )
        XCTAssertFalse(realTx.isNoticeOnly)
        XCTAssertNotNil(realTx.viewOnlineURL(for: "testnet"))
    }
}
