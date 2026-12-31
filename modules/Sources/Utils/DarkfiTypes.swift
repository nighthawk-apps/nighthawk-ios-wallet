//
//  DarkfiTypes.swift
//  stealth
//
//  DarkFi type definitions for the wallet UI.
//  All wallet operations handled by Rust core via UniFFI.
//  DarkFi has ONLY privacy addresses. No tokenomics defined yet.
//

import Combine
import DarkfiCore
import Foundation
import Generated

// MARK: - Amount

/// Raw atomic balance value from the DarkFi Rust layer.
/// Represented directly as Int64 atomic DRK units.
/// Atomic balance is a 64-bit integer.
public typealias DrkAmount = Int64

/// Display scale for DRK amount formatting.
public let drkDisplayDecimals: Int = 8

extension DrkAmount {
    /// Human-readable string from atomic value (e.g. 100_000_000 → "1.0").
    public func formattedDrk(decimals: Int = drkDisplayDecimals) -> String {
        let divisor = NSDecimalNumber(decimal: pow(10, decimals))
        let value = NSDecimalNumber(value: self).dividing(by: divisor)
        let formatter = NumberFormatter()
        formatter.maximumFractionDigits = decimals
        formatter.minimumFractionDigits = 0
        formatter.numberStyle = .decimal
        return formatter.string(from: value) ?? "0"
    }

    /// Parse an amount the user typed into atomic DrkAmount. `separator` is the
    /// decimal separator of the phone's region.
    public static func fromDecimalString(
        _ string: String,
        decimals: Int = drkDisplayDecimals,
        separator: String = Locale.current.decimalSeparator ?? "."
    ) -> DrkAmount? {
        guard let plain = plainDecimal(string, separator: separator), let decimal = Decimal(string: plain) else { return nil }
        let atomic = NSDecimalNumber(decimal: decimal * pow(10, decimals))
        // Too large for the chain, or more decimals than it stores.
        guard atomic.decimalValue <= Decimal(Int64.max),
              Decimal(atomic.int64Value) == atomic.decimalValue
        else { return nil }
        return atomic.int64Value
    }

    /// The number with ASCII digits and a dot. The keypad types the decimal
    /// separator and the digits of the phone's region. `Decimal(string:)` stops
    /// at the first character it does not know, so it reads "7,25" as 7.
    private static func plainDecimal(_ string: String, separator: String) -> String? {
        var plain = ""
        for character in string {
            if let digit = character.wholeNumberValue, digit < 10 {
                plain.append(String(digit))
            } else if String(character) == separator, !plain.contains(".") {
                plain.append(".")
            } else {
                return nil
            }
        }
        return plain.contains(where: \.isNumber) ? plain : nil
    }

    // MARK: - Display helpers

    public var decimalValue: NSDecimalNumber {
        let decimal = Decimal(self) / Decimal(100_000_000)
        return NSDecimalNumber(decimal: decimal)
    }

    public func decimalString(formatter: NumberFormatter? = nil) -> String {
        formattedDrk()
    }

    /// Amount for a text field that `from(decimalString:)` reads back:
    /// "." decimal separator, no grouping, whatever the device locale.
    public func inputDecimalString(decimals: Int = drkDisplayDecimals) -> String {
        let divisor = NSDecimalNumber(decimal: pow(10, decimals))
        let value = NSDecimalNumber(value: self).dividing(by: divisor)
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.maximumFractionDigits = decimals
        formatter.minimumFractionDigits = 0
        return formatter.string(from: value) ?? "0"
    }

    /// Parse an amount from a payment link, blackhawk or `inputDecimalString()`.
    /// These have a dot as decimal separator, whatever the phone's region.
    public static func from(decimalString: String) -> DrkAmount? {
        fromDecimalString(decimalString, separator: ".")
    }
}

// MARK: - Block Height

public typealias BlockHeight = UInt32
public typealias CompactBlockRange = Range<BlockHeight>
public typealias RedactableBlockHeight = RedactableUInt32

public struct RedactableUInt32: Equatable, Redactable {
    public let data: UInt32
    public init(_ data: UInt32) { self.data = data }
}

extension UInt32 {
    public var redacted: RedactableUInt32 { RedactableUInt32(self) }
}

// MARK: - Address

/// DarkFi privacy address — the ONLY address type.
/// Generated and managed by the Rust `drk` plugin.
public struct DarkfiAddress: Equatable {
    public let stringEncoded: String
    public init(stringEncoded: String) { self.stringEncoded = stringEncoded }
}

// MARK: - Memo

public struct Memo: Equatable, Codable {
    /// Limit of the DarkFi note, in UTF-8 bytes: "ä" counts as two.
    public static let maxBytes = 255

    /// The start of `text` that fits, without cutting a character apart.
    public static func fitting(_ text: String) -> String {
        guard text.utf8.count > maxBytes else { return text }
        var bytes = 0
        return String(text.prefix { character in
            bytes += character.utf8.count
            return bytes <= maxBytes
        })
    }

    public let data: Data
    public init(data: Data) { self.data = data }

    public init(string: String) throws {
        guard let data = string.data(using: .utf8) else {
            throw DarkfiError(message: "Failed to encode memo as UTF-8")
        }
        self.data = data
    }

    /// Text representation of the memo
    public var text: String? { String(data: data, encoding: .utf8) }

    public func toString() -> String? {
        String(data: data, encoding: .utf8)
    }

    public static var empty: Memo { Memo(data: Data()) }
}

// MARK: - Sync status

public enum DarkfiSyncStatus: Equatable {
    case unprepared
    case syncing(progress: Float)
    case upToDate
    case stopped
    case error(String)

    public var isSyncing: Bool {
        if case .syncing = self { return true }
        return false
    }

    public var isSynced: Bool { self == .upToDate }
}

// MARK: - Sync Method (mirrors Rust `SyncMethod` exported via UniFFI)

/// Retrieval / encryption path used to discover and sync notes.
///
/// This is the app-side mirror of the canonical Rust `SyncMethod` enum
/// (shared source of truth, exported to Swift + Kotlin via UniFFI). The SDK
/// layer maps `DarkfiCore.SyncMethod` into this type so the rest of the app
/// never depends on stringly-typed sync labels.
public enum DarkfiSyncMethod: String, Equatable, Codable, CaseIterable {
    /// UnifOMR v4 (opt-in)
    case unifOmr
    /// Client-side trial decryption of compact blocks (default and recovery path).
    case trialDecrypt
    /// Idle or not yet determined.
    case unknown

    /// Full display name for transaction detail / settings.
    public var displayName: String {
        switch self {
        case .unifOmr: return L10n.Nighthawk.Sync.Method.unifOmr
        case .trialDecrypt: return L10n.Nighthawk.Sync.Method.trialDecrypt
        case .unknown: return L10n.General.unknown
        }
    }

    /// Compact label for the live home-screen indicator.
    public var shortLabel: String {
        switch self {
        case .unifOmr: return L10n.Nighthawk.Sync.Method.unifOmr
        case .trialDecrypt: return L10n.Nighthawk.Sync.Method.trialDecryptShort
        case .unknown: return "—"
        }
    }

    /// OMR-family methods provide oblivious (private) retrieval.
    public var isPrivateRetrieval: Bool {
        switch self {
        case .unifOmr: return true
        case .trialDecrypt, .unknown: return false
        }
    }
}

// MARK: - Clue-Key Directory Status & Payment Notices

/// Whether senders can find this wallet's clue keys on the server.
public enum DarkfiClueKeyStatus: String, Equatable, Codable, CaseIterable, Sendable {
    case unknown
    case registered
    case directoryFull
    case failed

    public init(_ core: ClueKeyStatus) {
        switch core {
        case .unknown: self = .unknown
        case .registered: self = .registered
        case .directoryFull: self = .directoryFull
        case .failed: self = .failed
        }
    }
}

/// What the wallet knows locally about an `NHPAY1:` chat payment notice.
public enum DarkfiPaymentNoticeStatus: String, Equatable, Codable, CaseIterable, Sendable {
    case sent
    case pending
    case maybeMissed
    case verified
    case expired

    public init(_ core: PaymentNoticeStatus) {
        switch core {
        case .sent: self = .sent
        case .pending: self = .pending
        case .maybeMissed: self = .maybeMissed
        case .verified: self = .verified
        case .expired: self = .expired
        }
    }
}

public struct DarkfiPaymentNotice: Equatable, Sendable {
    public let isOutgoing: Bool
    public let valueAtomic: UInt64
    public let tokenId: String
    public let tokenLabel: String?
    public let recipientAddress: String
    /// Sender's unverified claim; never display as verified.
    public let claimedTxHash: String
    public let status: DarkfiPaymentNoticeStatus
    public let verifiedHeight: UInt32?

    public init(
        isOutgoing: Bool,
        valueAtomic: UInt64,
        tokenId: String,
        tokenLabel: String? = nil,
        recipientAddress: String,
        claimedTxHash: String,
        status: DarkfiPaymentNoticeStatus,
        verifiedHeight: UInt32? = nil
    ) {
        self.isOutgoing = isOutgoing
        self.valueAtomic = valueAtomic
        self.tokenId = tokenId
        self.tokenLabel = tokenLabel
        self.recipientAddress = recipientAddress
        self.claimedTxHash = claimedTxHash
        self.status = status
        self.verifiedHeight = verifiedHeight
    }

    public init(_ core: PaymentNotice) {
        self.init(
            isOutgoing: core.isOutgoing,
            valueAtomic: core.valueAtomic,
            tokenId: core.tokenId,
            tokenLabel: core.tokenLabel,
            recipientAddress: core.recipientAddress,
            claimedTxHash: core.claimedTxHash,
            status: DarkfiPaymentNoticeStatus(core.status),
            verifiedHeight: core.verifiedHeight
        )
    }
}

/// Synthetic `list_transactions()` IDs for payments known only via `NHPAY1:`.
public enum DarkfiNoticeTransaction {
    public static let prefix = "notice:"

    public static func isNoticeId(_ txHash: String) -> Bool {
        txHash.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix(prefix)
    }
}

extension DarkfiSyncStatus {
    /// DarkFi reports a finished scan as "synced".
    public static var synced: DarkfiSyncStatus { .upToDate }
    /// Alias: DarkFi uses "disconnected"
    public static var disconnected: DarkfiSyncStatus { .unprepared }
}

// MARK: - Synchronizer State (simplified — single balance)

public struct SynchronizerState: Equatable {
    public var syncStatus: DarkfiSyncStatus
    /// Single confirmed spendable balance in atomic DRK units (from Rust)
    public var confirmedBalance: DrkAmount
    public var latestBlockHeight: BlockHeight
    /// Canonical retrieval/encryption path currently in use (live sync method).
    public var activeSyncMethod: DarkfiSyncMethod
    /// Reason for fallback if activeSyncMethod is TrialDecrypt when UnifOMR was expected.
    public var fallbackReason: String
    /// User-facing message explaining the fallback. Empty when no fallback.
    public var fallbackUserMessage: String
    /// The Rust sync engine has a live lightwalletd session. `activeSyncMethod`
    /// sticks from the last good cycle, so it alone must not read as connected.
    public var lightwalletdConnected: Bool
    /// Human-readable status from Rust `DrkLightSyncState.status_message` (includes stale-tip warnings).
    public var lightStatusMessage: String?
    /// Compact blocks applied so far. Drives the sync-stream download rate.
    public var scannedHeight: BlockHeight
    /// First block UnifOMR v4 could not read on `OmrWindowOverflow` (may be 0).
    public var omrOverflowHeight: BlockHeight?
    /// Whether senders can find this wallet's clue keys on the server.
    public var clueKeyStatus: DarkfiClueKeyStatus

    public var isOmrWindowOverflow: Bool {
        fallbackReason.caseInsensitiveCompare("omrWindowOverflow") == .orderedSame
    }

    public var isOmrHalted: Bool {
        if isOmrWindowOverflow { return true }
        guard case .error = syncStatus else { return false }
        return fallbackReason.caseInsensitiveCompare("serverOmrUnsupported") == .orderedSame
            || fallbackReason.caseInsensitiveCompare("omrDetectionFailed") == .orderedSame
    }

    /// Preserves block 0 when `omrOverflowHeight == 0`.
    public var overflowDisplayHeight: BlockHeight {
        omrOverflowHeight ?? scannedHeight
    }

    public static var zero: SynchronizerState {
        SynchronizerState(syncStatus: .disconnected, confirmedBalance: 0, latestBlockHeight: 0)
    }

    public init(
        syncStatus: DarkfiSyncStatus,
        confirmedBalance: DrkAmount = 0,
        latestBlockHeight: BlockHeight = 0,
        activeSyncMethod: DarkfiSyncMethod = .unknown,
        fallbackReason: String = "None",
        fallbackUserMessage: String = "",
        lightwalletdConnected: Bool = false,
        lightStatusMessage: String? = nil,
        scannedHeight: BlockHeight = 0,
        omrOverflowHeight: BlockHeight? = nil,
        clueKeyStatus: DarkfiClueKeyStatus = .unknown
    ) {
        self.syncStatus = syncStatus
        self.confirmedBalance = confirmedBalance
        self.latestBlockHeight = latestBlockHeight
        self.activeSyncMethod = activeSyncMethod
        self.fallbackReason = fallbackReason
        self.fallbackUserMessage = fallbackUserMessage
        self.lightwalletdConnected = lightwalletdConnected
        self.lightStatusMessage = lightStatusMessage
        self.scannedHeight = scannedHeight
        self.omrOverflowHeight = omrOverflowHeight
        self.clueKeyStatus = clueKeyStatus
    }

    /// Map the Rust `LightSyncStatus` display string to a live-session flag.
    public static func lightwalletdLive(_ rustStatus: String) -> Bool {
        rustStatus == "Synced" || rustStatus == "Syncing" || rustStatus == "Scanning"
    }
}

// MARK: - Transaction overview

public struct DarkfiTransactionOverview: Equatable, Identifiable {
    public let rawId: String
    public let minedHeight: BlockHeight?
    public let timestampEpochSeconds: TimeInterval?
    public let totalAtomicValue: DrkAmount
    public let fee: DrkAmount
    public let isSending: Bool
    public let status: String
    public let contractSummary: String
    public let recipientAddress: String?
    public let memo: String?
    /// How this transaction was discovered/built (from Rust `SyncMethod`).
    public let syncMethod: DarkfiSyncMethod

    public var id: String { rawId }

    public var date: Date? {
        guard let timestamp = timestampEpochSeconds else { return nil }
        return Date(timeIntervalSince1970: timestamp)
    }

    public init(
        rawId: String,
        minedHeight: BlockHeight? = nil,
        timestampEpochSeconds: TimeInterval? = nil,
        totalAtomicValue: DrkAmount,
        fee: DrkAmount = 0,
        isSending: Bool = false,
        status: String = "Confirmed",
        contractSummary: String = "Money::TransferV1",
        recipientAddress: String? = nil,
        memo: String? = nil,
        syncMethod: DarkfiSyncMethod = .unknown
    ) {
        self.rawId = rawId
        self.minedHeight = minedHeight
        self.timestampEpochSeconds = timestampEpochSeconds
        self.totalAtomicValue = totalAtomicValue
        self.fee = fee
        self.isSending = isSending
        self.status = status
        self.contractSummary = contractSummary
        self.recipientAddress = recipientAddress
        self.memo = memo
        self.syncMethod = syncMethod
    }
}

// MARK: - Seed phrase

public enum DarkfiSeedPhrase {
    public static let wordCount: Int = 22
    public static let delimiter: String = " "
}

// MARK: - Wallet Init Mode

public enum WalletInitMode: Equatable {
    case newWallet
    case restoreWallet
    case existingWallet
}

// MARK: - Connection State

public enum ConnectionState: Equatable {
    case online
    case reconnecting
    case offline
}

// MARK: - DarkFi Network

public enum DarkfiNetwork: String {
    case mainnet
    case testnet

    public static let infoPlistKey = "DarkfiNetwork"

    /// Runtime network detection via host app `Info.plist` (`DarkfiNetwork`),
    /// with bundle identifier and display name fallbacks so SwiftPM modules
    /// resolve mainnet vs testnet reliably without `#if STEALTH_MAINNET`.
    public static func active(bundle: Bundle = .main) -> DarkfiNetwork {
        if let raw = bundle.object(forInfoDictionaryKey: infoPlistKey) as? String {
            let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if let parsed = DarkfiNetwork(rawValue: normalized) {
                return parsed
            }
        }
        if let bundleId = bundle.bundleIdentifier?.lowercased() {
            if bundleId.contains("mainnet") {
                return .mainnet
            }
            if bundleId.contains("testnet") {
                return .testnet
            }
        }
        if let displayName = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String {
            let lower = displayName.lowercased()
            if lower.contains("testnet") {
                return .testnet
            }
            if lower == "nighthawk" || lower.contains("mainnet") {
                return .mainnet
            }
        }
        return .testnet
    }

    public static var activeLabel: String {
        active().rawValue
    }
}

// MARK: - Error

public struct DarkfiError: Error, Equatable {
    public let message: String
    public init(message: String) {
        self.message = message
    }
}

extension Error {
    public func toDarkFiError() -> DarkfiError {
        if let e = self as? DarkfiError { return e }
        if let e = self as? DarkfiWalletNativeError {
            return DarkfiError(message: e.userFacingMessage)
        }
        return DarkfiError(message: localizedDescription)
    }
}

extension DarkfiWalletNativeError {
    /// Prefer the associated message over `String(reflecting:)`, so UI alerts
    /// surface bootstrap failures like sled lock / SQLCipher errors.
    var userFacingMessage: String {
        switch self {
        case let .WalletNotInitialized(message),
            let .InvalidBootstrapConfig(message),
            let .NativeDrkUnavailable(message),
            let .ConnectionFailed(message),
            let .SyncFailed(message),
            let .CryptoError(message),
            let .NetworkTimeout(message),
            let .ServerUnavailable(message),
            let .InvalidAddress(message),
            let .InsufficientFunds(message),
            let .TransactionBuildFailed(message),
            let .OmrDetectionFailed(message),
            let .TrialDecryptFailed(message),
            let .FeatureDisabled(message):
            return message.isEmpty ? String(describing: self) : message
        }
    }
}

// MARK: - Recipient

public enum Recipient: Equatable {
    case address(String)
}

// MARK: - Transaction Proposal (stub for send flow)

/// Represents a transaction proposal with estimated fees.
/// In DarkFi, fees are computed by the Rust core.
public struct Proposal: Equatable {
    public let estimatedFee: DrkAmount

    public init(estimatedFee: DrkAmount = 10_000) {
        self.estimatedFee = estimatedFee
    }
}
