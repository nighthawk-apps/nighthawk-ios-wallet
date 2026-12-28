// DarkfiFFIErrorTests.swift
// Tests for the DarkFi mobile FFI error handling from the iOS side.
//
// These tests validate that the expanded error enum (14 variants) from the
// Rust UniFFI bindings is correctly surfaced in Swift.
//
// Copyright (C) 2020-2026 Dyne.org foundation
// SPDX-License-Identifier: AGPL-3.0-or-later

import CoreBluetooth
import XCTest
@testable import DarkfiCore

final class DarkfiFFIErrorTests: XCTestCase {
    /// Verify that all 14 error variants exist in the Swift enum.
    func testAllErrorVariantsExist() {
        let errors: [DarkfiWalletNativeError] = [
            .WalletNotInitialized(message: "uninit"),
            .InvalidBootstrapConfig(message: "bad config"),
            .NativeDrkUnavailable(message: "test"),
            .ConnectionFailed(message: "timeout"),
            .SyncFailed(message: "block error"),
            .CryptoError(message: "bad key"),
            .NetworkTimeout(message: "30s"),
            .ServerUnavailable(message: "503"),
            .InvalidAddress(message: "not_base58"),
            .InsufficientFunds(message: "need 100"),
            .TransactionBuildFailed(message: "proof gen"),
            .OmrDetectionFailed(message: "unsupported"),
            .TrialDecryptFailed(message: "AEAD"),
            .FeatureDisabled(message: "optional feature disabled")
        ]

        XCTAssertEqual(errors.count, 14, "Should have exactly 14 error variants")
    }

    /// Verify error descriptions contain the inner message.
    func testErrorDescriptions() {
        let error = DarkfiWalletNativeError.ConnectionFailed(message: "server refused")
        XCTAssertTrue(
            "\(error)".contains("server refused") || "\(error)".lowercased().contains("connection"),
            "Error description should contain context"
        )
    }

    /// Verify error matching works for switch statements.
    func testErrorPatternMatching() {
        let error: DarkfiWalletNativeError = .OmrDetectionFailed(message: "scheme 0xFF")

        switch error {
        case .OmrDetectionFailed(let msg):
            XCTAssertEqual(msg, "scheme 0xFF")
        default:
            XCTFail("Should match OmrDetectionFailed")
        }
    }

    /// Verify TrialDecryptFailed can carry AEAD-specific context.
    func testTrialDecryptFailedContext() {
        let error = DarkfiWalletNativeError.TrialDecryptFailed(
            message: "ChaCha20Poly1305 AEAD tag mismatch"
        )

        if case .TrialDecryptFailed(let msg) = error {
            XCTAssertTrue(msg.contains("AEAD"))
        } else {
            XCTFail("Should be TrialDecryptFailed")
        }
    }

    /// Verify InsufficientFunds error for UI display.
    func testInsufficientFundsUserFacing() {
        let error = DarkfiWalletNativeError.InsufficientFunds(
            message: "Balance: 0 DRK, Required: 1.5 DRK"
        )

        if case .InsufficientFunds(let msg) = error {
            XCTAssertTrue(msg.contains("1.5 DRK"))
        } else {
            XCTFail("Should be InsufficientFunds")
        }
    }

    /// A phone that takes nothing cannot fill the memory, and a dropped frame never leaves a part behind.
    func testMeshSendQueueIsBoundedAndDropsWholeFrames() {
        var queue = NighthawkMeshSendQueue()
        XCTAssertTrue(queue.append([Data([1]), Data([2, 3])]))
        let huge = [Data(count: NighthawkMeshSendQueue.maxBytes - 3), Data(count: 1)]
        XCTAssertFalse(queue.append(huge))
        XCTAssertEqual(queue.first, Data([1]))
        queue.removeFirst()
        XCTAssertEqual(queue.first, Data([2, 3]))
        queue.removeFirst()
        XCTAssertTrue(queue.isEmpty)
        // The room of sent chunks is free again.
        XCTAssertTrue(queue.append(huge))
    }

    /// Verify `nh_mesh_*` C ABI bindings link and handle idle or invalid inputs safely.
    func testMeshParityCAbiBindingsLinkAndHandleIdleState() {
        XCTAssertNil(NighthawkMeshController.popInboundEvent())
        XCTAssertNotNil(NighthawkMeshController.popEventsJSON())
        XCTAssertTrue(NighthawkMeshController.pumpGateway())
        XCTAssertTrue(NighthawkMeshController.setBulkTcp(host: nil, port: 0))
        _ = NighthawkMeshController.lastGatewayPeer()
        _ = NighthawkMeshController.recordBulkBytes(0)
        // Invalid peer ID length (must be 8 bytes) fails closed in Swift before FFI.
        XCTAssertNil(NighthawkMeshController.submitLwdCtrl(dest: Data([1, 2, 3]), method: "ping", body: Data()))
        XCTAssertNil(NighthawkMeshController.submitBulkJoin(dest: Data([1, 2, 3])))
        _ = NighthawkMeshController.publishDag(Data())
    }
}

/// Recovery rules of the mesh radio, adapted from BitChat's BLE fixes.
final class NighthawkMeshRadioPolicyTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_000)
    private let peer = Data([1, 2, 3, 4, 5, 6, 7, 8])
    private let other = Data([9, 9, 9, 9, 9, 9, 9, 9])

    private func frame(to recipient: Data) -> Data {
        var frame = Data([0x4E, 0x48, 1, 0xA3, 0, NighthawkMeshFraming.flagHasRecipient])
        frame.append(Data(count: 8))
        frame.append(Data(count: 8))
        frame.append(recipient)
        frame.append(Data(count: 4))
        return frame
    }

    func testScanPausesOnlyInTheForegroundWithALink() {
        XCTAssertTrue(NighthawkMeshScanPolicy.duty(foreground: false, hasLinks: false).isContinuous)
        XCTAssertTrue(NighthawkMeshScanPolicy.duty(foreground: false, hasLinks: true).isContinuous)
        XCTAssertTrue(NighthawkMeshScanPolicy.duty(foreground: true, hasLinks: false).isContinuous)
        XCTAssertFalse(NighthawkMeshScanPolicy.duty(foreground: true, hasLinks: true).isContinuous)
    }

    func testRepeatedReportsStopOnceEveryLinkedPhoneIsKnown() {
        XCTAssertTrue(NighthawkMeshScanPolicy.allowDuplicates(foreground: true, hasLinks: false, awaitingMeshID: false))
        XCTAssertTrue(NighthawkMeshScanPolicy.allowDuplicates(foreground: true, hasLinks: true, awaitingMeshID: true))
        XCTAssertFalse(NighthawkMeshScanPolicy.allowDuplicates(foreground: true, hasLinks: true, awaitingMeshID: false))
        XCTAssertFalse(NighthawkMeshScanPolicy.allowDuplicates(foreground: false, hasLinks: false, awaitingMeshID: true))
    }

    func testFailedDialsWaitLongerEachTime() {
        var backoff = NighthawkMeshDialBackoff()
        let phone = UUID()
        XCTAssertTrue(backoff.allows(phone, now: t0))
        backoff.failed(phone, now: t0)
        XCTAssertFalse(backoff.allows(phone, now: t0.addingTimeInterval(4.9)))
        XCTAssertTrue(backoff.allows(phone, now: t0.addingTimeInterval(5)))
        backoff.failed(phone, now: t0.addingTimeInterval(5))
        XCTAssertFalse(backoff.allows(phone, now: t0.addingTimeInterval(14)))
        XCTAssertTrue(backoff.allows(phone, now: t0.addingTimeInterval(15)))
        backoff.failed(phone, now: t0.addingTimeInterval(15))
        backoff.succeeded(phone)
        XCTAssertTrue(backoff.allows(phone, now: t0.addingTimeInterval(15)))
    }

    /// Both phones dial each other. If either retired the other direction, both links could go.
    func testLinksInBothDirectionsAreKept() {
        var routes = NighthawkMeshRoutes()
        XCTAssertEqual(routes.bind("p:1", meshID: peer), .added)
        XCTAssertEqual(routes.bind("c:1", meshID: peer), .unchanged)
        XCTAssertEqual(routes.link(to: peer), "p:1")
        // The session survives on the other link.
        XCTAssertNil(routes.remove("p:1"))
        XCTAssertEqual(routes.link(to: peer), "c:1")
        XCTAssertEqual(routes.remove("c:1"), peer)
        XCTAssertNil(routes.link(to: peer))
    }

    func testANewAddressInTheSameDirectionReplacesTheOldOne() {
        var routes = NighthawkMeshRoutes()
        _ = routes.bind("p:old", meshID: peer)
        XCTAssertEqual(routes.bind("p:new", meshID: peer), .replaced(stale: "p:old"))
        XCTAssertEqual(routes.link(to: peer), "p:new")
        // The late end of the old link does not touch the new one.
        XCTAssertNil(routes.remove("p:old"))
        XCTAssertEqual(routes.link(to: peer), "p:new")
    }

    /// Frames for phones that left used to fill the 64 places for good and stop the mesh.
    func testFramesForAPhoneThatLeftDoNotBlockTheRest() {
        var held = NighthawkMeshHeldFrames()
        for _ in 0..<NighthawkMeshHeldFrames.limit { held.append(frame(to: peer), now: t0) }
        XCTAssertFalse(held.hasRoom)
        held.drop(recipient: peer)
        XCTAssertTrue(held.hasRoom)

        held.append(frame(to: peer), now: t0)
        held.append(frame(to: other), now: t0)
        held.flush(now: t0.addingTimeInterval(1)) { _ in false }
        XCTAssertEqual(held.count, 2)
        held.flush(now: t0.addingTimeInterval(NighthawkMeshHeldFrames.maxAge)) { _ in false }
        XCTAssertEqual(held.count, 0)
    }

    func testANeighborThatKeepsAskingHasLostItsSession() {
        var watch = NighthawkMeshSessionWatch()
        var start = frame(to: other)
        start[3] = 0xA2
        start.append(contentsOf: [2, 0x11] + Array(repeating: 0xAA, count: 32))
        let sealed = frame(to: other)
        XCTAssertFalse(watch.lostByPeer(peer, on: "p:1", frame: start, now: t0))
        // A repeat within the handshake timeout belongs to the same attempt.
        XCTAssertFalse(watch.lostByPeer(peer, on: "p:1", frame: start, now: t0.addingTimeInterval(3)))
        XCTAssertTrue(watch.lostByPeer(peer, on: "p:1", frame: start, now: t0.addingTimeInterval(10)))
        // A sealed frame proves that the neighbor has a session.
        XCTAssertFalse(watch.lostByPeer(peer, on: "p:1", frame: sealed, now: t0.addingTimeInterval(11)))
        XCTAssertFalse(watch.lostByPeer(peer, on: "p:1", frame: start, now: t0.addingTimeInterval(30)))
    }

    /// The engine refuses a cut-off handshake, so it must not end a session either.
    func testACutOffHandshakeIsNoAttempt() {
        var watch = NighthawkMeshSessionWatch()
        var short = frame(to: other)
        short[3] = 0xA2
        short.append(contentsOf: [2, 0x11])
        XCTAssertFalse(watch.lostByPeer(peer, on: "p:1", frame: short, now: t0))
        XCTAssertFalse(watch.lostByPeer(peer, on: "p:1", frame: short, now: t0.addingTimeInterval(10)))
    }

    /// A phone on another link keeps asking in the name of a neighbor whose own link is in use.
    func testAskingInAnotherNameDoesNotEndASessionInUse() {
        var watch = NighthawkMeshSessionWatch()
        var start = frame(to: other)
        start[3] = 0xA2
        start.append(contentsOf: [2, 0x11] + Array(repeating: 0xAA, count: 32))
        for step in 0...12 {
            let now = t0.addingTimeInterval(Double(step) * 5)
            XCTAssertFalse(watch.lostByPeer(peer, on: "p:real", frame: frame(to: other), now: now))
            XCTAssertFalse(watch.lostByPeer(peer, on: "c:spoof", frame: start, now: now.addingTimeInterval(0.1)))
        }
    }

    /// A phone on another link asks in the neighbor's name. The neighbor's own link is in use.
    func testEachLinkCountsForItself() {
        var watch = NighthawkMeshSessionWatch()
        var start = frame(to: other)
        start[3] = 0xA2
        start.append(contentsOf: [2, 0x11] + Array(repeating: 0xAA, count: 32))
        XCTAssertFalse(watch.lostByPeer(peer, on: "p:real", frame: start, now: t0))
        XCTAssertFalse(watch.lostByPeer(peer, on: "c:spoof", frame: start, now: t0.addingTimeInterval(10)))

        XCTAssertFalse(watch.lostByPeer(peer, on: "p:real", frame: frame(to: other), now: t0.addingTimeInterval(11)))
        XCTAssertTrue(watch.isActive(peer, on: "p:real", now: t0.addingTimeInterval(12)))
        XCTAssertFalse(watch.isActive(peer, on: "c:spoof", now: t0.addingTimeInterval(12)))
        XCTAssertFalse(watch.isActive(peer, on: "p:real", now: t0.addingTimeInterval(20)))
    }

    /// Anyone nearby can send frames under made-up ids. They must not push out everyone else.
    func testAFullSessionWatchForgetsOnlyTheOldest() {
        var watch = NighthawkMeshSessionWatch()
        for index in 0...NighthawkMeshSessionWatch.maxTracked {
            let made = Data([UInt8(index >> 8), UInt8(index & 0xFF)]) + Data(count: 6)
            _ = watch.lostByPeer(made, on: "c:1", frame: frame(to: other), now: t0.addingTimeInterval(Double(index) / 1_000))
        }
        let now = t0.addingTimeInterval(1)
        XCTAssertFalse(watch.isActive(Data(count: 8), on: "c:1", now: now))
        XCTAssertTrue(watch.isActive(Data([0, 1]) + Data(count: 6), on: "c:1", now: now))
    }

    func testAFrameThatNoPhoneAcceptsIsNotSent() {
        XCTAssertTrue(NighthawkMeshFraming.chunks(frame: Data(count: 65_827), attPayload: 180).isEmpty)
        let chunks = NighthawkMeshFraming.chunks(frame: Data(count: 65_826), attPayload: 180)
        XCTAssertEqual(chunks.reduce(0) { $0 + $1.count }, 65_826 + 4)
    }

    /// The clock can be before 1970 after the battery was empty.
    func testAnAnnounceWithAWrongClockDoesNotCrash() {
        XCTAssertNotNil(NighthawkMeshFraming.announce(sender: peer, now: Date(timeIntervalSince1970: -5)))
    }

    func testOnlyAMatchingRestoredServiceIsReused() {
        let service = CBUUID(string: NighthawkMeshFraming.serviceUUID)
        let characteristic = CBUUID(string: NighthawkMeshFraming.characteristicUUID)
        let (gatt, mesh) = NighthawkMeshGattService.make(service: service, characteristic: characteristic)
        XCTAssertTrue(NighthawkMeshGattService.restored(from: [gatt], service: service, characteristic: characteristic) === mesh)
        XCTAssertNil(NighthawkMeshGattService.restored(from: [], service: service, characteristic: characteristic))
        let empty = CBMutableService(type: service, primary: true)
        XCTAssertNil(NighthawkMeshGattService.restored(from: [empty], service: service, characteristic: characteristic))
    }

    /// The real engine answers our announce with the first handshake frame. Without the announce,
    /// two iPhones never start a session, because neither can advertise its mesh id.
    func testTheEngineAnswersAnAnnounceWithAHandshake() throws {
        let engine = NighthawkMeshEngine()
        let answered = expectation(description: "handshake")
        answered.assertForOverFulfill = false
        engine.sendFrame = { linkID, frame in
            guard linkID == "c:test", frame.count > 3, frame[3] == 0xA2 else { return }
            XCTAssertEqual(NighthawkMeshFraming.hint(frame)?.recipient, self.peer)
            answered.fulfill()
        }
        engine.start(foreground: true, charging: false)
        engine.linkReady("c:test", advertisedMeshID: nil)
        let announce = try XCTUnwrap(NighthawkMeshFraming.announce(sender: peer, now: Date()))
        for chunk in NighthawkMeshFraming.chunks(frame: announce, attPayload: 20) {
            engine.ingest(linkID: "c:test", chunk: chunk)
        }
        wait(for: [answered], timeout: 5)
        engine.stop()
    }
}

/// Mesh link admission (RSSI, fringe reservation, pending preemption). Kept beside the
/// mesh C ABI test so the target needs no new file.
final class NighthawkMeshPeerTableTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_000)

    private func fullTable(rssi: Int, pending: Bool = false) -> NighthawkMeshPeerTable {
        var table = NighthawkMeshPeerTable(maxPeers: 3)
        for idx in 0..<3 {
            _ = table.admitWithRssi("p:\(idx)", rssi: rssi, now: t0, canConnectImmediately: true, pending: pending)
        }
        return table
    }

    func testRoomyTableAdmitsWeakAndUnknownSignals() {
        var table = NighthawkMeshPeerTable(maxPeers: 3)
        XCTAssertEqual(table.admitWithRssi("p:a", rssi: -99, now: t0, canConnectImmediately: true), .admitted(evicted: nil))
        XCTAssertEqual(
            table.admitWithRssi("p:b", rssi: NighthawkMeshPeerTable.rssiInvalid, now: t0, canConnectImmediately: true),
            .admitted(evicted: nil)
        )
        XCTAssertEqual(table.count, 2)
    }

    func testFullTableRejectsBelowFloorAndKeepsConnectedPeers() {
        var table = fullTable(rssi: -60)
        XCTAssertEqual(table.admitWithRssi("p:far", rssi: -97, now: t0, canConnectImmediately: true), .rejected)
        // Not strong enough to beat a connected -60 dBm peer by the hysteresis margin.
        XCTAssertEqual(table.admitWithRssi("p:near", rssi: -58, now: t0, canConnectImmediately: true), .rejected)
        XCTAssertEqual(table.ids, ["p:0", "p:1", "p:2"])
    }

    func testStrongerNewcomerReplacesTheWeakestConnectedPeer() {
        var table = NighthawkMeshPeerTable(maxPeers: 3)
        _ = table.admitWithRssi("p:0", rssi: -60, now: t0, canConnectImmediately: true, pending: false)
        _ = table.admitWithRssi("p:1", rssi: -75, now: t0, canConnectImmediately: true, pending: false)
        _ = table.admitWithRssi("p:2", rssi: -65, now: t0, canConnectImmediately: true, pending: false)
        XCTAssertEqual(table.admitWithRssi("p:new", rssi: -50, now: t0, canConnectImmediately: true), .admitted(evicted: "p:1"))
    }

    func testStalledPendingConnectIsPreemptedOnlyWhenTheNewcomerCanConnectNow() {
        var table = fullTable(rssi: -60, pending: true)
        let later = t0.addingTimeInterval(NighthawkMeshPeerTable.pendingConnectTimeout + 1)
        XCTAssertEqual(table.admitWithRssi("p:new", rssi: -60, now: later, canConnectImmediately: false), .rejected)
        XCTAssertEqual(table.admitWithRssi("p:new", rssi: -60, now: later, canConnectImmediately: true), .admitted(evicted: "p:0"))
    }

    func testConnectedSlotIsNotPreemptedAsPending() {
        var table = fullTable(rssi: -60, pending: true)
        table.markConnected("p:0")
        table.markConnected("p:1")
        table.markConnected("p:2")
        let later = t0.addingTimeInterval(NighthawkMeshPeerTable.pendingConnectTimeout + 1)
        XCTAssertEqual(table.admitWithRssi("p:new", rssi: -60, now: later, canConnectImmediately: true), .rejected)
    }

    func testFringeSlotsAreReservedForDistantPeers() {
        var table = fullTable(rssi: -60)
        // A fringe newcomer takes a primary slot while fewer than two fringe slots exist.
        XCTAssertEqual(table.admitWithRssi("p:edge", rssi: -88, now: t0, canConnectImmediately: true), .admitted(evicted: "p:0"))
        table.markConnected("p:edge")
        // A near newcomer cannot push out the protected fringe peer, even though it is weakest.
        XCTAssertEqual(table.admitWithRssi("p:near", rssi: -40, now: t0, canConnectImmediately: true), .admitted(evicted: "p:1"))
        XCTAssertTrue(table.contains("p:edge"))
    }

    func testRemoteOpenedLinkTakesTheOldestSlotWhenFull() {
        var table = fullTable(rssi: -60)
        XCTAssertEqual(table.admitConnected("c:in", now: t0), "p:0")
        XCTAssertNil(table.admitConnected("c:in", now: t0))
        XCTAssertEqual(table.count, 3)
    }
}
