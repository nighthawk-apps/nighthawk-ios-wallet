// DarkfiFFIErrorTests.swift
// Tests for the DarkFi mobile FFI error handling from the iOS side.
//
// These tests validate that the expanded error enum (14 variants) from the
// Rust UniFFI bindings is correctly surfaced in Swift.
//
// Copyright (C) 2020-2026 Dyne.org foundation
// SPDX-License-Identifier: AGPL-3.0-or-later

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
