//
//  DaoVisuals.swift
//  Home
//
//  What the DAO pictures show, without the drawing. Desktop (`dao-visuals.ts`)
//  and Android (`DaoVisuals.kt`) compute the same values; the tests share vectors.
//

import Foundation
import Generated
import SDKSynchronizer

/// The small constellation of a DAO, computed from its id. It is the same on
/// every device, so a member can tell two DAOs with one name apart.
struct DaoStarSign: Equatable {
    struct Line: Equatable {
        let from: Int
        let to: Int
    }

    /// Positions in a unit square, 0 to 1.
    let stars: [CGPoint]
    let lines: [Line]
    /// Index of the brightest star.
    let bright: Int

    init(id: String) {
        var numbers = Numbers(id: id)
        let count = 5 + numbers.below(4)
        stars = (0..<count).map { index in
            let turn = (Double(index) + (numbers.fraction() - 0.5) * 0.7) / Double(count)
            let radius = 0.18 + numbers.fraction() * 0.26
            return CGPoint(
                x: 0.5 + radius * sin(turn * 2 * .pi),
                y: 0.5 - radius * cos(turn * 2 * .pi)
            )
        }
        // An open line through the stars, with one branch across.
        let start = numbers.below(2)
        let branch = Line(from: start, to: 3 + numbers.below(count - 3))
        lines = (0..<count - 1).map { Line(from: $0, to: $0 + 1) } + [branch]
        bright = numbers.below(count)
    }

    /// FNV-1a over the id, then xorshift32: 32-bit steps every platform repeats exactly.
    private struct Numbers {
        private var state: UInt32

        init(id: String) {
            let hash = id.utf8.reduce(UInt32(0x811c_9dc5)) { ($0 ^ UInt32($1)) &* 0x0100_0193 }
            state = hash == 0 ? 1 : hash
        }

        mutating func below(_ limit: Int) -> Int {
            state ^= state << 13
            state ^= state >> 17
            state ^= state << 5
            return Int(state % UInt32(limit))
        }

        mutating func fraction() -> Double { Double(below(100)) / 100 }
    }
}

extension ProposalTally {
    var hasVotes: Bool { yesDisplay != "0" || noDisplay != "0" }

    /// How this wallet voted, or nil when it did not.
    var ownVoteText: String? {
        guard let ownVote else { return nil }
        if ownVotePending { return L10n.Nighthawk.DaoHub.voteWaiting }
        return ownVote ? L10n.Nighthawk.DaoHub.youVotedYes : L10n.Nighthawk.DaoHub.youVotedNo
    }

    /// "60", "82.8".
    static func percentText(_ percent: Double) -> String {
        percent == percent.rounded() ? String(Int(percent)) : String(format: "%.1f", percent)
    }
}

/// Where a vote stands.
enum DaoStanding: Equatable {
    /// Not on chain yet, or paid: there is no result to show.
    case none
    /// The wallet does not hold the key that reads votes.
    case hidden
    case noVotes
    /// Fewer votes than the quorum.
    case short(missing: String)
    case passing
    case behind
    case passed
    case failed

    init(_ phase: DaoProposalPhase, _ tally: ProposalTally?) {
        guard phase.isVoting || phase == .ended else {
            self = .none
            return
        }
        guard let tally else {
            self = .hidden
            return
        }
        if phase == .ended {
            self = tally.passing ? .passed : .failed
        } else if tally.passing {
            self = .passing
        } else if !tally.hasVotes {
            self = .noVotes
        } else {
            self = tally.missingDisplay == "0" ? .behind : .short(missing: tally.missingDisplay)
        }
    }

    var isFinal: Bool { self == .passed || self == .failed }

    var text: String {
        switch self {
        case .none: return ""
        case .hidden: return L10n.Nighthawk.DaoHub.votesHidden
        case .noVotes: return L10n.Nighthawk.DaoHub.noVotesYet
        case let .short(missing): return L10n.Nighthawk.DaoHub.votesMissing(missing)
        case .passing: return L10n.Nighthawk.DaoHub.passing
        case .behind: return L10n.Nighthawk.DaoHub.notPassing
        case .passed: return L10n.Nighthawk.DaoHub.passed
        case .failed: return L10n.Nighthawk.DaoHub.notPassed
        }
    }
}

/// What a member can do next about a proposal.
enum DaoNextStep: Equatable {
    case vote
    case payOut

    /// What waits for this member: a missing vote, or a proposal that passed and is not paid.
    init?(_ dao: DaoBrief, _ proposal: ProposalBrief, _ phase: DaoProposalPhase) {
        if phase.isVoting, dao.canVote, let tally = proposal.tally, tally.ownVote == nil {
            self = .vote
        } else if phase == .ended, dao.canPayOut(proposal, phase) {
            self = .payOut
        } else {
            return nil
        }
    }
}

extension DaoBrief {
    /// Whether to offer the payout. The network refuses it unless the vote passed.
    func canPayOut(_ proposal: ProposalBrief, _ phase: DaoProposalPhase) -> Bool {
        guard canExec, let tally = proposal.tally, DaoPayment(summaryLine: proposal.summaryLine) != nil else {
            return false
        }
        if phase == .ended { return tally.passing }
        return phase.isVoting && tally.passingEarly
    }
}

/// Marks around the vote dial, one for each 4-hour window up to `maxMarks`, and
/// how many are still ahead. A window that has begun counts, so the last mark
/// goes out only when voting closes.
struct DaoClockMarks: Equatable {
    static let maxMarks: Int64 = 24
    let marks: Int
    let left: Int

    init(durationWindows: Int64, phase: DaoProposalPhase) {
        let marks = Int(min(Self.maxMarks, max(1, durationWindows)))
        self.marks = marks
        switch phase {
        case .pending, .voting(secondsLeft: nil):
            left = marks
        case let .voting(secondsLeft?):
            let share = Double(secondsLeft) / Double(max(1, durationWindows) * DaoVotingClock.windowSeconds)
            left = min(marks, max(1, Int((share * Double(marks)).rounded(.up))))
        case .ended, .paid:
            left = 0
        }
    }
}

extension DaoProposalPhase {
    /// The step a proposal is at: 0 proposed, 1 voting, 2 result, 3 paid.
    var pathStep: Int {
        switch self {
        case .pending: return 0
        case .voting: return 1
        case .ended: return 2
        case .paid: return 3
        }
    }
}
