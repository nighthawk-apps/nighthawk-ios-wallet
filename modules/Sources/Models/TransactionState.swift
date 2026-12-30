//
//  TransactionState.swift
//  stealth
//
//  Created by Lukáš Korba on 26.04.2022.
//

import Foundation
import Utils

/// Representation of the transaction on the SDK side, used as a bridge to the TCA wallet side.
public struct TransactionState: Codable, Equatable, Identifiable {
    public enum Status: Codable, Equatable {
        case paid(success: Bool)
        case received
        case failed
        case sending
        case receiving
    }

    public var errorMessage: String?
    public var expiryHeight: BlockHeight?
    public var memos: [Memo]?
    public var minedHeight: BlockHeight?
    public var shielded = true
    public var address: String?

    public var fee: DrkAmount
    public var id: String
    public var status: Status
    public var timestamp: TimeInterval?
    public var drkAmount: DrkAmount
    /// Retrieval/encryption path this transaction was discovered/built with.
    public var syncMethod: DarkfiSyncMethod = .unknown
    /// Optional, so that events cached by an older version still decode.
    public var contractSummary: String?

    public var unarySymbol: String {
        switch status {
        case .paid, .sending:
            return "-"
        case .received, .receiving:
            return "+"
        case .failed:
            return ""
        }
    }

    public var date: Date? {
        guard let timestamp else { return nil }

        return Date(timeIntervalSince1970: timestamp)
    }

    public var isSending: Bool {
        switch status {
        case .paid, .sending:
            return true
        default:
            return false
        }
    }

    private static func explorerBase(for networkType: String) -> String {
        networkType.lowercased() == "mainnet"
            ? "https://explorer.dark.fi"
            : "https://explorer.testnet.dark.fi"
    }

    public var isNoticeOnly: Bool {
        DarkfiNoticeTransaction.isNoticeId(id)
    }

    public func viewOnlineURL(for networkType: String) -> URL? {
        guard !isNoticeOnly else { return nil }
        return URL(string: "\(Self.explorerBase(for: networkType))/tx/\(id)")
    }

    public var textMemo: Memo? {
        guard let memos else { return nil }
        return memos.first
    }

    public init(
        errorMessage: String? = nil,
        expiryHeight: BlockHeight? = nil,
        memos: [Memo]? = nil,
        minedHeight: BlockHeight? = nil,
        shielded: Bool = true,
        address: String? = nil,
        fee: DrkAmount,
        id: String,
        status: Status,
        timestamp: TimeInterval? = nil,
        drkAmount: DrkAmount
    ) {
        self.errorMessage = errorMessage
        self.expiryHeight = expiryHeight
        self.memos = memos
        self.minedHeight = minedHeight
        self.shielded = shielded
        self.address = address
        self.fee = fee
        self.id = id
        self.status = status
        self.timestamp = timestamp
        self.drkAmount = drkAmount
    }

    public func confirmationsWith(_ latestMinedHeight: BlockHeight?) -> BlockHeight {
        guard let minedHeight, let latestMinedHeight, minedHeight > 0, latestMinedHeight > 0 else {
            return 0
        }
        // Saturating subtract — UInt32 underflow traps on reorg/rescan when
        // minedHeight > latestMinedHeight.
        return latestMinedHeight >= minedHeight ? latestMinedHeight - minedHeight : 0
    }
}

// MARK: - Placeholders

extension TransactionState {
    public static func placeholder(
        amount: DrkAmount = .zero,
        fee: DrkAmount = .zero,
        shielded: Bool = true,
        status: Status = .received,
        timestamp: TimeInterval = 0.0,
        uuid: String = UUID().debugDescription
    ) -> TransactionState {
        .init(
            expiryHeight: 0,
            memos: nil,
            minedHeight: 0,
            shielded: shielded,
            address: nil,
            fee: fee,
            id: uuid,
            status: status,
            timestamp: timestamp,
            drkAmount: status == .received ? amount : -amount
        )
    }
}

public struct TransactionStateMockHelper {
    public var date: TimeInterval
    public var amount: DrkAmount
    public var shielded = true
    public var status: TransactionState.Status = .received
    public var uuid = ""

    public init(
        date: TimeInterval,
        amount: DrkAmount,
        shielded: Bool = true,
        status: TransactionState.Status = .received,
        uuid: String = ""
    ) {
        self.date = date
        self.amount = amount
        self.shielded = shielded
        self.status = status
        self.uuid = uuid
    }
}

// MARK: - DarkfiTransactionOverview -> TransactionState conversion

extension TransactionState {
    /// Convert a DarkfiTransactionOverview (from the SDK layer) to a TransactionState (for the UI layer)
    public init(from overview: DarkfiTransactionOverview) {
        var memos: [Memo]?
        if let memoStr = overview.memo, !memoStr.isEmpty,
           let memoData = memoStr.data(using: .utf8) {
            memos = [Memo(data: memoData)]
        }

        // Rust `net_value_atomic` is already signed (received − spent). Fresh
        // broadcast overviews may still carry a positive amount with isSending.
        let signedAmount: DrkAmount = overview.isSending
            ? -abs(overview.totalAtomicValue)
            : abs(overview.totalAtomicValue)
        let isMined = (overview.minedHeight ?? 0) > 0
        let status: Status
        if !isMined, overview.status == "Failed" {
            // A send that never reached a block. "Reverted" is not it: after a
            // reorg the next blocks hold the payment again.
            status = .failed
        } else if overview.isSending {
            status = isMined ? .paid(success: true) : .sending
        } else {
            status = isMined ? .received : .receiving
        }
        self.init(
            memos: memos,
            minedHeight: overview.minedHeight,
            shielded: true, // DarkFi: all transactions are private
            address: overview.recipientAddress,
            fee: overview.fee,
            id: overview.rawId,
            status: status,
            timestamp: overview.timestampEpochSeconds,
            drkAmount: signedAmount
        )
        self.syncMethod = overview.syncMethod
        self.contractSummary = overview.contractSummary
    }
}
