//
//  DaoVisualsTests.swift
//  stealthTests
//
//  What the DAO pictures show. Desktop and Android test the same numbers.
//

import XCTest
import SDKSynchronizer
@testable import Home
@testable import Models
@testable import stealth_testnet

extension ProposalTally {
    static func sample(
        yes: String = "3",
        no: String = "1",
        missing: String = "0",
        passing: Bool = true,
        early: Bool = false,
        ownVote: Bool? = nil
    ) -> ProposalTally {
        ProposalTally(
            yesDisplay: yes,
            noDisplay: no,
            quorumDisplay: "4",
            missingDisplay: missing,
            yesPercent: 75,
            neededPercent: 60,
            turnoutPercent: 100,
            passing: passing,
            passingEarly: early,
            ownVote: ownVote,
            ownVotePending: false
        )
    }

    static let nobody = ProposalTally.sample(yes: "0", no: "0", missing: "4", passing: false)
}

final class DaoVisualsTests: XCTestCase {
    private let voting = DaoProposalPhase.voting(secondsLeft: 3_600)

    private func dao(canVote: Bool = true, canExec: Bool = true) -> DaoBrief {
        DaoBrief(
            name: "Guild",
            bullaB58: "bulla-guild",
            govTokenId: "VOTE",
            quorumDisplay: "4",
            proposerLimitDisplay: "1",
            approvalRatioPercent: 60,
            mintHeight: 1,
            canPropose: true,
            canVote: canVote,
            canExec: canExec
        )
    }

    private func proposal(
        _ tally: ProposalTally?,
        summaryLine: String = "Open · Pay 2.5 DRK to abcdef…"
    ) -> ProposalBrief {
        ProposalBrief(
            proposalBullaB58: "p1",
            daoName: "Guild",
            daoBullaB58: "bulla-guild",
            authCallCount: 1,
            durationBlockwindows: 18,
            creationBlockwindow: 800,
            mintHeight: 96_000,
            execHeight: nil,
            isExecuted: false,
            summaryLine: summaryLine,
            tally: tally
        )
    }

    func testStarSign_IsTheSameOnEveryPlatform() {
        let bulla = "AWnAra8wXPxKfJ6qBqXt3Kto83RLCrC32wWZCZUMfwgy"
        let sign = DaoStarSign(id: bulla)
        let stars = sign.stars.map { [Int(($0.x * 1000).rounded()), Int(($0.y * 1000).rounded())] }
        XCTAssertEqual(stars, [[467, 82], [877, 478], [715, 785], [377, 799], [230, 377]])
        XCTAssertEqual(sign.lines.map { [$0.from, $0.to] }, [[0, 1], [1, 2], [2, 3], [3, 4], [0, 3]])
        XCTAssertEqual(sign.bright, 3)
        XCTAssertNotEqual(sign, DaoStarSign(id: bulla.dropLast() + "z"))
    }

    func testStanding_FollowsPhaseAndCount() {
        XCTAssertEqual(DaoStanding(.pending, .sample()), .none)
        XCTAssertEqual(DaoStanding(.paid, .sample()), .none)
        XCTAssertEqual(DaoStanding(voting, nil), .hidden)
        XCTAssertEqual(DaoStanding(voting, .nobody), .noVotes)
        XCTAssertEqual(DaoStanding(voting, .sample(missing: "2", passing: false)), .short(missing: "2"))
        XCTAssertEqual(DaoStanding(voting, .sample(passing: false)), .behind)
        XCTAssertEqual(DaoStanding(voting, .sample()), .passing)
        XCTAssertEqual(DaoStanding(.ended, .sample()), .passed)
        XCTAssertEqual(DaoStanding(.ended, .nobody), .failed)
    }

    func testNextStep_AsksOnlyForWhatTheMemberCanDo() {
        XCTAssertEqual(DaoNextStep(dao(), proposal(.sample()), voting), .vote)
        XCTAssertNil(DaoNextStep(dao(), proposal(.sample(ownVote: false)), voting))
        XCTAssertNil(DaoNextStep(dao(canVote: false), proposal(.sample()), voting))
        XCTAssertEqual(DaoNextStep(dao(), proposal(.sample()), .ended), .payOut)
        XCTAssertNil(DaoNextStep(dao(), proposal(.sample(), summaryLine: "Open · 1 payment · Guild"), .ended))
        XCTAssertNil(DaoNextStep(dao(), proposal(.nobody), .ended))
        XCTAssertNil(DaoNextStep(dao(), proposal(nil), voting))
    }

    func testPayOut_IsOfferedOnlyWhenTheNetworkWouldAcceptIt() {
        XCTAssertFalse(dao().canPayOut(proposal(.sample()), voting))
        XCTAssertTrue(dao().canPayOut(proposal(.sample(early: true)), voting))
        XCTAssertTrue(dao().canPayOut(proposal(.sample()), .ended))
        XCTAssertFalse(dao().canPayOut(proposal(.sample(passing: false)), .ended))
        XCTAssertFalse(dao(canExec: false).canPayOut(proposal(.sample()), .ended))
        XCTAssertFalse(dao().canPayOut(proposal(.sample()), .paid))
    }

    func testClock_LastMarkGoesOutWhenVotingCloses() {
        func marks(_ windows: Int64, _ phase: DaoProposalPhase) -> [Int] {
            let clock = DaoClockMarks(durationWindows: windows, phase: phase)
            return [clock.marks, clock.left]
        }
        let window = DaoVotingClock.windowSeconds
        XCTAssertEqual(marks(18, .voting(secondsLeft: 18 * window)), [18, 18])
        XCTAssertEqual(marks(18, .voting(secondsLeft: window + 1)), [18, 2])
        XCTAssertEqual(marks(1, .voting(secondsLeft: 60)), [1, 1])
        XCTAssertEqual(marks(42, .voting(secondsLeft: 21 * window)), [24, 12])
        XCTAssertEqual(marks(18, .voting(secondsLeft: nil)), [18, 18])
        XCTAssertEqual(marks(18, .ended), [18, 0])
    }

    func testYesShare_IsAWholePercent() {
        var flow = DaoTxFlow.State(kind: .create)
        flow.yesSharePercent = "66.5"
        XCTAssertNil(flow.yesShare)
        flow.yesSharePercent = "67"
        XCTAssertEqual(flow.yesShare, 0.67)
        flow.yesSharePercent = "100"
        XCTAssertEqual(flow.yesShare, 1)
    }

    func testAmount_KeepsToTheDecimalsOfTheChain() {
        XCTAssertEqual(DaoDecimalInput.normalizedPositive("0,00000001", separator: ","), "0.00000001")
        XCTAssertNil(DaoDecimalInput.normalizedPositive("1,000", separator: "."), "a thousands separator")
        XCTAssertNil(DaoDecimalInput.normalizedPositive("0.000000015"))
    }

    func testDuration_SaysOneHour() {
        XCTAssertEqual(DaoVotingClock.durationText(seconds: 25 * 3_600), "1 day 1 hour")
    }

    func testFudLink_KeepsTheLetterCaseOfTheHash() {
        let hash = "4L33PJPqRTAnyVTKGcFVFN8ZC7xk2WEKQXnGFnBbqTc3"
        XCTAssertEqual(FudUri.parse("FUD://\(hash)/Notes.txt")?.raw, "fud://\(hash)/Notes.txt")
    }
}
