//
//  DaoGovernance.swift
//  Home
//
//  Plain-language views of DarkFi DAO data: voting clock, proposal phase,
//  payment summary, treasury balances, and token names.
//

import Foundation
import Generated
import SDKSynchronizer
import SendFlow
import Utils

/// Voting-window math from the DarkFi DAO contract (`blockwindow`).
/// A window is 4 hours of blocks. The FFI does not report the block target, so
/// DarkFi's 120 s target is assumed and times derived from it are estimates.
enum DaoVotingClock {
    static let blockTargetSeconds: Int64 = 120
    static let windowSeconds: Int64 = 14_400
    static var blocksPerWindow: Int64 { windowSeconds / blockTargetSeconds }

    static func window(atHeight height: Int64) -> Int64 {
        height * blockTargetSeconds / windowSeconds
    }

    /// First block height after the voting window closes.
    static func endHeight(_ proposal: ProposalBrief) -> Int64 {
        (proposal.creationBlockwindow + proposal.durationBlockwindows) * blocksPerWindow
    }

    static func hours(windows: Int64) -> Int64 {
        windows * windowSeconds / 3600
    }

    /// "3 days", "1 day 4 hours", "8 hours".
    static func durationText(seconds: Int64) -> String {
        let hours = max(0, seconds) / 3600
        let days = hours / 24
        let rest = hours % 24
        if days == 0 {
            return hours <= 1 ? L10n.Nighthawk.DaoHub.oneHourOrLess : L10n.Nighthawk.DaoHub.hours(hours)
        }
        let dayText = days == 1 ? L10n.Nighthawk.DaoHub.oneDay : L10n.Nighthawk.DaoHub.days(days)
        if rest == 0 { return dayText }
        let hourText = rest == 1 ? L10n.Nighthawk.DaoHub.oneHourOrLess : L10n.Nighthawk.DaoHub.hours(rest)
        return "\(dayText) \(hourText)"
    }

    static func durationText(windows: Int64) -> String {
        durationText(seconds: windows * windowSeconds)
    }

    /// Voting lengths offered when proposing, in windows.
    static let presets: [Int64] = [1, 6, 18, 42]

    /// First block height after voting closes for a proposal mined in the block
    /// after `tip`. The chain counts `windows` from the start of the window that
    /// block falls in, not from the block itself.
    static func closeHeight(proposedAfter tip: Int64, windows: Int64) -> Int64 {
        (window(atHeight: tip + 1) + windows) * blocksPerWindow
    }

    /// Voting time a proposal mined in the block after `tip` really gets. It is
    /// shorter than `windows` by however much of the current window has passed.
    static func votingSeconds(proposedAfter tip: Int64, windows: Int64) -> Int64 {
        max(0, closeHeight(proposedAfter: tip, windows: windows) - (tip + 1)) * blockTargetSeconds
    }

    /// "Closes in about 23 hours, at block 840" for a proposal sent now, or nil without a chain tip.
    static func closesText(tip: Int64?, windows: Int64) -> String? {
        guard let tip, tip > 0 else { return nil }
        let seconds = votingSeconds(proposedAfter: tip, windows: windows)
        let block = String(closeHeight(proposedAfter: tip, windows: windows))
        if seconds < 3600 { return L10n.Nighthawk.DaoHub.closesSoon(block) }
        return L10n.Nighthawk.DaoHub.closesIn(durationText(seconds: seconds), block)
    }
}

/// Where a proposal stands, from the wallet's view of the chain.
enum DaoProposalPhase: Equatable {
    /// The propose transaction is not on chain yet.
    case pending
    /// Members can vote. `secondsLeft` is nil when the chain tip is unknown.
    case voting(secondsLeft: Int64?)
    /// Voting has closed and the treasury has not paid.
    case ended
    case paid

    init(_ proposal: ProposalBrief, tip: Int64?) {
        if proposal.isExecuted {
            self = .paid
            return
        }
        guard proposal.mintHeight != nil else {
            self = .pending
            return
        }
        guard let tip, tip > 0 else {
            self = .voting(secondsLeft: nil)
            return
        }
        let next = tip + 1
        let closes = proposal.creationBlockwindow + proposal.durationBlockwindows
        if DaoVotingClock.window(atHeight: next) < closes {
            let blocksLeft = max(0, DaoVotingClock.endHeight(proposal) - next)
            self = .voting(secondsLeft: blocksLeft * DaoVotingClock.blockTargetSeconds)
        } else {
            self = .ended
        }
    }

    var isVoting: Bool {
        if case .voting = self { return true }
        return false
    }

    var title: String {
        switch self {
        case .pending: return L10n.Nighthawk.DaoHub.phasePending
        case .voting: return L10n.Nighthawk.DaoHub.phaseVoting
        case .ended: return L10n.Nighthawk.DaoHub.phaseEnded
        case .paid: return L10n.Nighthawk.DaoHub.phasePaid
        }
    }

    var detail: String {
        switch self {
        case .pending:
            return L10n.Nighthawk.DaoHub.phasePendingDetail
        case let .voting(secondsLeft):
            guard let secondsLeft else { return L10n.Nighthawk.DaoHub.phaseVotingDetailUnknown }
            return L10n.Nighthawk.DaoHub.phaseVotingDetail(DaoVotingClock.durationText(seconds: secondsLeft))
        case .ended:
            return L10n.Nighthawk.DaoHub.phaseEndedDetail
        case .paid:
            return L10n.Nighthawk.DaoHub.phasePaidDetail
        }
    }
}

/// The payout a transfer proposal commits to, read from its summary line
/// ("<status> · Pay <amount> <token id> to <address prefix>…").
struct DaoPayment: Equatable {
    let amount: String
    let tokenId: String
    let recipientPrefix: String

    init?(summaryLine: String) {
        guard let pay = summaryLine.range(of: "Pay ") else { return nil }
        let words = summaryLine[pay.upperBound...].split(separator: " ")
        guard words.count >= 4, words[2] == "to" else { return nil }
        amount = String(words[0])
        tokenId = String(words[1])
        recipientPrefix = String(words[3]).replacingOccurrences(of: "…", with: "")
    }

    func title(tokens: DaoTokenNames) -> String {
        L10n.Nighthawk.DaoHub.payTitle(amount, tokens.label(tokenId))
    }

    var recipientShort: String { "\(recipientPrefix)…" }
}

extension ProposalBrief {
    /// "Pay 2.5 DRK", or "1 payment · 7db3Bx…" when this wallet cannot read the transfer.
    func title(tokens: DaoTokenNames) -> String {
        DaoPayment(summaryLine: summaryLine)?.title(tokens: tokens)
            ?? "\(L10n.Nighthawk.DaoHub.onePayment) · \(proposalBullaB58.prefix(6))…"
    }
}

/// Token names the wallet knows: DRK, aliases, then a short id.
struct DaoTokenNames: Equatable {
    var aliases: [String: String] = [:]

    init(balances: [TokenBalanceInfo] = [], authorities: [MintAuthorityBrief] = []) {
        for balance in balances {
            if let label = balance.displayLabel, !label.isEmpty {
                aliases[balance.tokenId] = label
            }
        }
        for authority in authorities {
            if let alias = authority.alias, !alias.isEmpty {
                aliases[authority.tokenId] = alias
            }
        }
    }

    func label(_ tokenId: String) -> String {
        let trimmed = tokenId.trimmingCharacters(in: .whitespacesAndNewlines)
        if SendFlow.State.isNativeDrkToken(tokenId: trimmed) { return "DRK" }
        if let alias = aliases[trimmed] { return alias }
        guard trimmed.count > 12 else { return trimmed }
        return "\(trimmed.prefix(6))…\(trimmed.suffix(4))"
    }
}

/// One token the treasury holds.
struct DaoTreasuryBalance: Equatable, Identifiable {
    var id: String { token }
    let amount: String
    /// Alias or token id, as `dao_treasury` prints it. Also what propose accepts.
    let token: String
}

/// `dao_treasury` output: one "<amount> <token>" line per token, or a status sentence.
struct DaoTreasury: Equatable {
    var balances: [DaoTreasuryBalance] = []
    var note: String?

    init(balances: [DaoTreasuryBalance] = [], note: String? = nil) {
        self.balances = balances
        self.note = note
    }

    init(text: String) {
        var balances: [DaoTreasuryBalance] = []
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 1)
            guard parts.count == 2, DrkAmount.from(decimalString: String(parts[0])) != nil else {
                let sentence = text.trimmingCharacters(in: .whitespacesAndNewlines)
                // blackhawk reports these two states with fixed English sentences.
                if sentence.hasPrefix("Waiting for the group") {
                    self.init(note: L10n.Nighthawk.DaoHub.phasePendingDetailDao)
                } else if sentence.hasPrefix("No key to see the treasury") {
                    self.init(note: L10n.Nighthawk.DaoHub.treasuryNoKey)
                } else {
                    self.init(note: sentence)
                }
                return
            }
            let amount = String(parts[0])
            if DrkAmount.from(decimalString: amount) == 0 { continue }
            balances.append(DaoTreasuryBalance(amount: amount, token: String(parts[1])))
        }
        self.init(balances: balances, note: balances.isEmpty ? L10n.Nighthawk.DaoHub.treasuryEmpty : nil)
    }

    func balance(for token: String?) -> DaoTreasuryBalance? {
        let wanted = token ?? "DRK"
        return balances.first { $0.token == wanted || (token == nil && SendFlow.State.isNativeDrkToken(tokenId: $0.token)) }
    }
}

extension DaoBrief {
    /// A DAO the scanner saw on chain whose file this wallet has not imported.
    var isUnimported: Bool {
        govTokenId == "unknown" && !canPropose && !canVote && !canExec
    }

    var roleSummary: String {
        var roles: [String] = []
        if canPropose { roles.append(L10n.Nighthawk.DaoHub.rolePropose) }
        if canVote { roles.append(L10n.Nighthawk.DaoHub.roleVote) }
        if canExec { roles.append(L10n.Nighthawk.DaoHub.rolePay) }
        if roles.isEmpty { return L10n.Nighthawk.DaoHub.roleViewOnly }
        return L10n.Nighthawk.DaoHub.youCan(roles.joined(separator: " · "))
    }

    var rulesSummary: String {
        L10n.Nighthawk.DaoHub.rulesSummary(quorumDisplay, String(format: "%.0f", approvalRatioPercent))
    }
}
