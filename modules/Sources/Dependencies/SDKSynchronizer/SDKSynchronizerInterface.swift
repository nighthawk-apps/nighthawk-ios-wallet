//
//  SDKSynchronizerInterface.swift
//  stealth
//
//  Wallet-facing sync API.
//  All operations route to Rust core via UniFFI.
//

import Combine
import ComposableArchitecture
import Foundation
import Utils

extension DependencyValues {
    public var sdkSynchronizer: SDKSynchronizerClient {
        get { self[SDKSynchronizerClient.self] }
        set { self[SDKSynchronizerClient.self] = newValue }
    }
}

/// Wallet synchronizer used by the home screen.
/// Balance is a single atomic DRK value from the DarkFi wallet layer
/// (no transparent vs shielded split — all consensus transfers are private).
public struct SDKSynchronizerClient {
    // MARK: - Streams

    /// Synchronizer state stream (status + balance + block height)
    public var stateStream: () -> AnyPublisher<SynchronizerState, Never>

    /// Get the latest synchronizer state (snapshot)
    public var latestState: () -> SynchronizerState

    // MARK: - Lifecycle

    /// Prepare the synchronizer (init wallet from seed)
    public var prepareWith: ([UInt8], BlockHeight, WalletInitMode) async throws -> Void

    /// Start syncing
    public var start: (_ retry: Bool) async throws -> Void

    /// Stop syncing
    public var stop: () -> Void

    /// Whether the Rust wallet handle was created (prepare succeeded).
    public var isWalletPrepared: () -> Bool

    /// Scan blocks from darkfid and refresh local wallet state (required before DAO list is current).
    public var refreshNow: () async throws -> Void

    // MARK: - Balance (single atomic value from Rust)

    /// Confirmed spendable balance in smallest DRK units
    public var getConfirmedBalance: () -> DrkAmount

    // MARK: - Address (single privacy address from Rust)

    /// Get the wallet's DarkFi privacy address (account-based)
    public var getReceiveAddress: (_ account: Int) async throws -> DarkfiAddress?

    /// Convenience: get address for default account (0)
    public var getAddress: () async throws -> DarkfiAddress?

    /// Generate a new derived address
    public var generateNewAddress: () async throws -> String

    /// Money addresses currently held by the wallet (default first, then HD extras).
    public var listAddresses: () async throws -> [String]

    /// Advertise `address` as the current receive address without deriving a new HD index.
    public var pinReceiveAddress: (String) -> Void

    // MARK: - Transactions (from Rust core)

    /// Get all transactions
    public var getAllTransactions: () async throws -> [DarkfiTransactionOverview]

    /// Propose a transfer (estimate fees, validate) before sending.
    /// `tokenId` is nil for native DRK; otherwise the selected token id.
    public var proposeTransfer: (Int, Recipient, DrkAmount, Memo?, String?) async throws -> Proposal

    /// Estimate fee for a transfer (`tokenId` nil = native DRK).
    public var estimateFee: (DarkfiAddress, DrkAmount, String?) async throws -> DrkAmount

    // MARK: - Send (via Rust core `drk` plugin)

    /// Send a transaction. Accepts spending key, amount, recipient, memo, optional tokenId.
    /// Passes the opaque `nhTxEnv1` bytes from `build_transfer` unmodified to `broadcast_transfer`.
    public var sendTransaction: (Any, DrkAmount, Recipient, Memo?, String?) async throws -> DarkfiTransactionOverview

    /// Toggle UnifOMR v4 sync (turning it off reads on via padded trial decryption).
    public var setUnifomrV4Enabled: (_ enabled: Bool) -> Void

    /// Share this wallet's signed clue key over a verified `"omr4"` Double Ratchet DM.
    public var shareClueKey: (_ contact: String, _ paymentAddress: String) async throws -> Bool

    /// Send an `NHPAY1:` payment notice over a verified `"omr4"` Double Ratchet DM.
    public var sendPaymentNotice: (_ contact: String, _ txHash: String) async throws -> Void

    /// Describe an `NHPAY1:` chat frame strictly from local wallet state (zero RPCs).
    public var paymentNotice: (_ message: String) async throws -> DarkfiPaymentNotice

    // MARK: - Transaction details

    /// Retrieve decrypted payment memo for a transaction
    public var getTransactionMemo: (_ txHash: String) async throws -> String?

    /// Retrieve recipient address for a transaction
    public var getTransactionRecipient: (_ txHash: String) async throws -> String?

    // MARK: - DAO Hub (read-only governance)

    /// List all DAOs the wallet is aware of
    public var listDaos: () async throws -> [DaoBrief]

    /// List proposals for a DAO (or all DAOs if name is nil)
    public var listProposals: (_ daoName: String?) async throws -> [ProposalBrief]

    /// Get full detail for a specific proposal
    public var getProposal: (_ proposalBullaB58: String) async throws -> ProposalFull?

    /// Build + broadcast a DAO transfer proposal (ZK proofs on-device). Returns proposal bulla b58.
    public var daoProposeTransfer: (
        _ daoName: String,
        _ durationBlockwindows: UInt64,
        _ amount: String,
        _ tokenId: String?,
        _ recipientAddress: String
    ) async throws -> String

    /// Vote yes/no on a DAO proposal (full governance token weight). Returns tx hash.
    public var daoVote: (_ proposalBullaB58: String, _ voteYes: Bool) async throws -> String

    public var daoExec: (_ proposalBullaB58: String) async throws -> String
    public var daoTreasury: (_ daoName: String) async throws -> String
    public var daoCreate: (
        _ name: String,
        _ proposerLimit: String,
        _ quorum: String,
        _ earlyExecQuorum: String,
        _ approvalRatio: Double,
        _ govTokenId: String
    ) async throws -> String
    public var daoImport: (_ name: String, _ toml: String) async throws -> String
    public var daoFund: (_ daoName: String, _ amount: String, _ tokenId: String?) async throws -> String
    public var daoExportRole: (_ daoName: String, _ role: String) async throws -> String
    public var tokenGenerate: (_ alias: String?) async throws -> String
    public var tokenMint: (_ tokenId: String, _ amount: String, _ recipient: String) async throws -> String
    public var tokenFreeze: (_ tokenId: String) async throws -> String
    public var listMintAuthorities: () async throws -> [MintAuthorityBrief]

    // MARK: - Wallet management

    /// Wipe wallet data
    public var wipe: () async throws -> Void

    /// Delete on-disk wallet DB + sled cache only (keeps seed / passphrase).
    /// Use after native upgrades that cannot open an older local database.
    public var nukeLocalDatabases: () async throws -> Void

    /// Rewind the wallet
    public var rewind: () -> AnyPublisher<Void, Error>

    // MARK: - Token balances

    /// List all token balances in the wallet (DRK native + any custom tokens)
    public var listTokenBalances: () async throws -> [TokenBalanceInfo]

    // MARK: - New wallet birthday

    /// Current lightwalletd chain tip over the wallet route (Nym/Tor/direct, TLS pin).
    /// Runs before any wallet exists so a new wallet can store a checkpoint birthday.
    public var lightwalletChainTip: () async throws -> BlockHeight
}

// MARK: - DAO Hub models (thin wrappers for UI)

public struct MintAuthorityBrief: Equatable, Identifiable {
    public let id: String
    public let tokenId: String
    public let alias: String?
    public let frozen: Bool

    public init(tokenId: String, alias: String?, frozen: Bool) {
        self.id = tokenId
        self.tokenId = tokenId
        self.alias = alias
        self.frozen = frozen
    }
}

public struct DaoBrief: Equatable, Identifiable {
    public let id: String
    public let name: String
    public let bullaB58: String
    public let govTokenId: String
    public let quorumDisplay: String
    public let proposerLimitDisplay: String
    public let approvalRatioPercent: Double
    public let mintHeight: Int64?
    public let canPropose: Bool
    public let canVote: Bool
    public let canExec: Bool

    public init(
        name: String,
        bullaB58: String,
        govTokenId: String,
        quorumDisplay: String,
        proposerLimitDisplay: String,
        approvalRatioPercent: Double,
        mintHeight: Int64?,
        canPropose: Bool,
        canVote: Bool,
        canExec: Bool
    ) {
        self.id = bullaB58
        self.name = name
        self.bullaB58 = bullaB58
        self.govTokenId = govTokenId
        self.quorumDisplay = quorumDisplay
        self.proposerLimitDisplay = proposerLimitDisplay
        self.approvalRatioPercent = approvalRatioPercent
        self.mintHeight = mintHeight
        self.canPropose = canPropose
        self.canVote = canVote
        self.canExec = canExec
    }
}

/// How the vote on a proposal stands. Amounts are governance tokens, percentages 0 to 100.
public struct ProposalTally: Equatable {
    public var yesDisplay: String
    public var noDisplay: String
    public var quorumDisplay: String
    /// Votes still needed to reach the quorum.
    public var missingDisplay: String
    /// Share of yes votes, rounded down to a tenth.
    public var yesPercent: Double
    public var neededPercent: Double
    /// Votes cast, in percent of the quorum, at most 100.
    public var turnoutPercent: Double
    /// The treasury would pay if voting closed now.
    public var passing: Bool
    /// The votes also reach the early pay-out quorum.
    public var passingEarly: Bool
    /// How this wallet voted; nil when it did not.
    public var ownVote: Bool?
    /// This wallet's vote was sent and is not in a block yet.
    public var ownVotePending: Bool

    public init(
        yesDisplay: String,
        noDisplay: String,
        quorumDisplay: String,
        missingDisplay: String,
        yesPercent: Double,
        neededPercent: Double,
        turnoutPercent: Double,
        passing: Bool,
        passingEarly: Bool,
        ownVote: Bool?,
        ownVotePending: Bool
    ) {
        self.yesDisplay = yesDisplay
        self.noDisplay = noDisplay
        self.quorumDisplay = quorumDisplay
        self.missingDisplay = missingDisplay
        self.yesPercent = yesPercent
        self.neededPercent = neededPercent
        self.turnoutPercent = turnoutPercent
        self.passing = passing
        self.passingEarly = passingEarly
        self.ownVote = ownVote
        self.ownVotePending = ownVotePending
    }
}

public struct ProposalBrief: Equatable, Identifiable {
    public let id: String
    public let proposalBullaB58: String
    public let daoName: String
    public let daoBullaB58: String
    public let authCallCount: Int
    public let durationBlockwindows: Int64
    public let creationBlockwindow: Int64
    public let mintHeight: Int64?
    public let execHeight: Int64?
    public let isExecuted: Bool
    public let summaryLine: String
    /// Nil when the wallet does not hold the key that reads the votes.
    public let tally: ProposalTally?

    public init(
        proposalBullaB58: String,
        daoName: String,
        daoBullaB58: String,
        authCallCount: Int,
        durationBlockwindows: Int64,
        creationBlockwindow: Int64,
        mintHeight: Int64?,
        execHeight: Int64?,
        isExecuted: Bool,
        summaryLine: String,
        tally: ProposalTally? = nil
    ) {
        self.id = proposalBullaB58
        self.proposalBullaB58 = proposalBullaB58
        self.daoName = daoName
        self.daoBullaB58 = daoBullaB58
        self.authCallCount = authCallCount
        self.durationBlockwindows = durationBlockwindows
        self.creationBlockwindow = creationBlockwindow
        self.mintHeight = mintHeight
        self.execHeight = execHeight
        self.isExecuted = isExecuted
        self.summaryLine = summaryLine
        self.tally = tally
    }
}

public struct ProposalFull: Equatable {
    public let brief: ProposalBrief
    public let proposeTxHash: String?
    public let execTxHash: String?
    public let hasPlaintextData: Bool

    public init(brief: ProposalBrief, proposeTxHash: String?, execTxHash: String?, hasPlaintextData: Bool) {
        self.brief = brief
        self.proposeTxHash = proposeTxHash
        self.execTxHash = execTxHash
        self.hasPlaintextData = hasPlaintextData
    }
}

/// Token balance info for UI (wraps FFI DrkTokenBalance)
public struct TokenBalanceInfo: Equatable, Identifiable {
    public let id: String
    public let tokenId: String
    public let displayLabel: String?
    public let balanceAtomic: Int64

    public var balanceFormatted: String {
        let drk = Double(balanceAtomic) / 100_000_000.0
        return String(format: "%.8f", drk)
    }

    public init(tokenId: String, displayLabel: String?, balanceAtomic: Int64) {
        self.id = tokenId
        self.tokenId = tokenId
        self.displayLabel = displayLabel
        self.balanceAtomic = balanceAtomic
    }
}
