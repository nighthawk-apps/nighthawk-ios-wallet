//
//  DaoHubTests.swift
//  stealthTests
//
//  DAO hub navigation and loading, the DAO transaction flow, and the
//  governance helpers that turn chain data into plain language.
//

import XCTest
import ComposableArchitecture
import LocalAuthenticationClient
import SDKSynchronizer
import Utils
import Generated
@testable import Home
@testable import stealth_testnet

private func makeDao(
    name: String = "Guild",
    canPropose: Bool = true,
    canVote: Bool = true,
    canExec: Bool = true,
    mintHeight: Int64? = 1_234,
    govTokenId: String = "VOTE"
) -> DaoBrief {
    DaoBrief(
        name: name,
        bullaB58: "bulla-\(name)",
        govTokenId: govTokenId,
        quorumDisplay: "1",
        proposerLimitDisplay: "1",
        approvalRatioPercent: 51,
        mintHeight: mintHeight,
        canPropose: canPropose,
        canVote: canVote,
        canExec: canExec
    )
}

/// A proposal created at window 800 that votes for 18 windows (3 days).
/// Voting closes at block 98_160.
private func makeProposal(
    id: String = "p1",
    dao: DaoBrief = makeDao(),
    mintHeight: Int64? = 96_000,
    isExecuted: Bool = false,
    summaryLine: String = "Open · Pay 2.5 DRK to abcdef…",
    tally: ProposalTally? = nil
) -> ProposalBrief {
    ProposalBrief(
        proposalBullaB58: id,
        daoName: dao.name,
        daoBullaB58: dao.bullaB58,
        authCallCount: 1,
        durationBlockwindows: 18,
        creationBlockwindow: 800,
        mintHeight: mintHeight,
        execHeight: nil,
        isExecuted: isExecuted,
        summaryLine: summaryLine,
        tally: tally
    )
}

private struct TestFailure: LocalizedError {
    var errorDescription: String? { "Not enough DRK for the fee" }
}

@MainActor
class DaoHubTests: XCTestCase {
    // MARK: - Initial state

    func testInitialState() {
        let state = DaoHub.State()
        XCTAssertEqual(state.screen, .hub)
        XCTAssertFalse(state.isLoading)
        XCTAssertNil(state.errorMessage)
        XCTAssertTrue(state.daos.isEmpty)
        XCTAssertTrue(state.proposals.isEmpty)
        XCTAssertNil(state.selectedDao)
        XCTAssertNil(state.proposalDetail)
        XCTAssertNil(state.treasury)
        XCTAssertNil(state.flow)
    }

    // MARK: - Hub loading

    func testLoadHub_LoadsDaosThenOverview() async {
        let dao = makeDao()
        let proposal = makeProposal(dao: dao)
        let authority = MintAuthorityBrief(tokenId: "tok-vote-1234567890", alias: "VOTE", frozen: false)
        let store = TestStore(initialState: DaoHub.State(), reducer: DaoHub.init) {
            $0.sdkSynchronizer.isWalletPrepared = { true }
            $0.sdkSynchronizer.refreshNow = { }
            $0.sdkSynchronizer.latestState = {
                SynchronizerState(syncStatus: .upToDate, latestBlockHeight: 96_000)
            }
            $0.sdkSynchronizer.listDaos = { [dao] }
            $0.sdkSynchronizer.listProposals = { _ in [proposal] }
            $0.sdkSynchronizer.listMintAuthorities = { [authority] }
            $0.sdkSynchronizer.listTokenBalances = { [] }
        }

        await store.send(.loadHub) {
            $0.isLoading = true
            $0.chainTip = 96_000
        }
        await store.receive(.hubLoaded([dao])) {
            $0.isLoading = false
            $0.daos = [dao]
        }
        await store.receive(.overviewLoaded([proposal], [authority], [])) {
            $0.allProposals = [proposal]
            $0.mintAuthorities = [authority]
            $0.tokenNames = DaoTokenNames(authorities: [authority])
        }

        XCTAssertEqual(store.state.openProposalCount(for: dao), 1)
        XCTAssertEqual(store.state.tokenNames.label("tok-vote-1234567890"), "VOTE")
    }

    func testLoadHub_WhenWalletSyncing_StillLoads() async {
        let store = TestStore(initialState: DaoHub.State(), reducer: DaoHub.init) {
            $0.sdkSynchronizer.isWalletPrepared = { true }
            $0.sdkSynchronizer.refreshNow = { }
            $0.sdkSynchronizer.latestState = {
                SynchronizerState(syncStatus: .syncing(progress: 0.4))
            }
            $0.sdkSynchronizer.listDaos = { [] }
            $0.sdkSynchronizer.listProposals = { _ in [] }
            $0.sdkSynchronizer.listMintAuthorities = { [] }
            $0.sdkSynchronizer.listTokenBalances = { [] }
        }

        await store.send(.loadHub) { $0.isLoading = true }
        await store.receive(.hubLoaded([])) { $0.isLoading = false }
        await store.receive(.overviewLoaded([], [], []))
    }

    func testLoadHub_WhenWalletNotPrepared_ShowsMessage() async {
        let store = TestStore(initialState: DaoHub.State(), reducer: DaoHub.init) {
            $0.sdkSynchronizer.isWalletPrepared = { false }
        }

        await store.send(.loadHub) {
            $0.isLoading = false
            $0.errorMessage = "Wallet is not ready yet. Finish setup or wait for the wallet to initialize."
        }
    }

    func testLoadHub_WhenRefreshFails_ShowsError() async {
        let store = TestStore(initialState: DaoHub.State(), reducer: DaoHub.init) {
            $0.sdkSynchronizer.isWalletPrepared = { true }
            $0.sdkSynchronizer.refreshNow = { throw TestFailure() }
            $0.sdkSynchronizer.latestState = { SynchronizerState(syncStatus: .upToDate) }
        }

        await store.send(.loadHub) { $0.isLoading = true }
        await store.receive(.errorOccurred("Not enough DRK for the fee")) {
            $0.isLoading = false
            $0.errorMessage = "Not enough DRK for the fee"
        }
    }

    // MARK: - One DAO

    func testDaoSelected_UnknownDaoShowsNotFound() async {
        let store = TestStore(initialState: DaoHub.State(), reducer: DaoHub.init) {
            $0.sdkSynchronizer.latestState = { SynchronizerState(syncStatus: .upToDate) }
            $0.sdkSynchronizer.listProposals = { _ in [] }
        }

        await store.send(.daoSelected("Missing")) {
            $0.isLoading = true
            $0.screen = .daoDetail("Missing")
        }
        await store.receive(.daoLoaded(nil, [])) {
            $0.isLoading = false
            $0.errorMessage = "DAO not found"
        }
    }

    func testDaoSelected_ClearsStaleTreasuryAndLoadsBalances() async {
        let dao = makeDao(name: "Next")
        var initial = DaoHub.State()
        initial.daos = [dao]
        initial.treasury = DaoTreasury(text: "9 OTHER")
        initial.proposals = [makeProposal()]
        let store = TestStore(initialState: initial, reducer: DaoHub.init) {
            $0.sdkSynchronizer.latestState = {
                SynchronizerState(syncStatus: .upToDate, latestBlockHeight: 96_000)
            }
            $0.sdkSynchronizer.listProposals = { _ in [] }
            $0.sdkSynchronizer.daoTreasury = { _ in "12.50000000 DRK\n0.00000000 VOTE" }
        }

        await store.send(.daoSelected("Next")) {
            $0.isLoading = true
            $0.screen = .daoDetail("Next")
            $0.proposals = []
            $0.treasury = nil
            $0.chainTip = 96_000
        }
        await store.receive(.daoLoaded(dao, [])) {
            $0.isLoading = false
            $0.selectedDao = dao
        }
        await store.receive(.treasuryLoaded("12.50000000 DRK\n0.00000000 VOTE")) {
            $0.treasury = DaoTreasury(balances: [DaoTreasuryBalance(amount: "12.50000000", token: "DRK")])
        }
    }

    // MARK: - One proposal

    func testProposalSelected_UnknownProposalShowsNotFound() async {
        let store = TestStore(initialState: DaoHub.State(), reducer: DaoHub.init) {
            $0.sdkSynchronizer.latestState = { SynchronizerState(syncStatus: .upToDate) }
            $0.sdkSynchronizer.getProposal = { _ in nil }
        }

        await store.send(.proposalSelected("bulla123")) {
            $0.isLoading = true
            $0.screen = .proposalDetail("bulla123")
        }
        await store.receive(.proposalLoaded(nil)) {
            $0.isLoading = false
            $0.errorMessage = "Proposal not found"
        }
    }

    // MARK: - Back

    func testBack_ProposalReturnsToDaoThenHub() async {
        let dao = makeDao()
        var initial = DaoHub.State()
        initial.selectedDao = dao
        initial.screen = .proposalDetail("p1")
        let store = TestStore(initialState: initial, reducer: DaoHub.init)

        await store.send(.backTapped) { $0.screen = .daoDetail(dao.name) }
        await store.send(.backTapped) {
            $0.screen = .hub
            $0.selectedDao = nil
        }
    }

    func testBack_ProposalOpenedFromHubReturnsToHub() async {
        let dao = makeDao()
        let proposal = makeProposal(dao: dao)
        let detail = ProposalFull(brief: proposal, proposeTxHash: nil, execTxHash: nil, hasPlaintextData: true)
        var initial = DaoHub.State()
        initial.daos = [makeDao(name: "Other"), dao]
        initial.allProposals = [proposal]
        let store = TestStore(initialState: initial, reducer: DaoHub.init) {
            $0.sdkSynchronizer.latestState = { SynchronizerState(syncStatus: .upToDate) }
            $0.sdkSynchronizer.getProposal = { _ in detail }
        }

        await store.send(.waitingProposalSelected(proposal)) {
            $0.isLoading = true
            $0.proposalCameFromHub = true
            $0.selectedDao = dao
            $0.screen = .proposalDetail("p1")
        }
        await store.receive(.proposalLoaded(detail)) {
            $0.isLoading = false
            $0.proposalDetail = detail
        }
        await store.send(.backTapped) {
            $0.screen = .hub
            $0.selectedDao = nil
        }
    }

    // MARK: - Opening flows

    func testProposeTapped_OffersTreasuryTokens() async {
        let dao = makeDao()
        var initial = DaoHub.State()
        initial.selectedDao = dao
        initial.treasury = DaoTreasury(text: "5.00000000 DRK\n100.00000000 VOTE")
        let store = TestStore(initialState: initial, reducer: DaoHub.init)

        await store.send(.proposeTapped) {
            $0.flow = DaoTxFlow.State(kind: .propose, dao: dao, treasury: initial.treasury!)
        }
        XCTAssertEqual(store.state.flow?.step, .amount)
        XCTAssertEqual(store.state.flow?.tokens.map(\.label), ["DRK", "VOTE"])
        XCTAssertEqual(store.state.flow?.tokens.map(\.available), ["5.00000000", "100.00000000"])
    }

    func testProposeTapped_EmptyTreasuryStillOffersDrk() {
        let flow = DaoTxFlow.State(kind: .propose, dao: makeDao(), treasury: DaoTreasury(text: "0 DRK"))
        XCTAssertEqual(flow.tokens.map(\.label), ["DRK"])
        XCTAssertNil(flow.tokens.first?.tokenArg)
    }

    func testPropose_BlocksMoreThanTheTreasuryHolds() {
        func canContinue(treasury: String, amount: String) -> Bool {
            var flow = DaoTxFlow.State(kind: .propose, dao: makeDao(), treasury: DaoTreasury(text: treasury))
            flow.amountInput = amount
            return flow.canContinue
        }
        XCTAssertFalse(canContinue(treasury: "1 DRK", amount: "3"))
        XCTAssertTrue(canContinue(treasury: "1 DRK", amount: "1"))
        XCTAssertFalse(canContinue(treasury: "0 DRK", amount: "1"))
    }

    func testFlowActions_RequireRole() async {
        let viewer = makeDao(canPropose: false, canVote: false, canExec: false)
        var initial = DaoHub.State()
        initial.selectedDao = viewer
        initial.proposalDetail = ProposalFull(
            brief: makeProposal(dao: viewer),
            proposeTxHash: nil,
            execTxHash: nil,
            hasPlaintextData: true
        )
        let store = TestStore(initialState: initial, reducer: DaoHub.init)

        await store.send(.proposeTapped)
        await store.send(.voteTapped(yes: true))
        await store.send(.payOutTapped)
    }

    func testVoteTapped_CarriesPhase() async {
        let dao = makeDao()
        let proposal = makeProposal(dao: dao)
        var initial = DaoHub.State()
        initial.selectedDao = dao
        initial.chainTip = 96_000
        initial.proposalDetail = ProposalFull(brief: proposal, proposeTxHash: nil, execTxHash: nil, hasPlaintextData: true)
        let store = TestStore(initialState: initial, reducer: DaoHub.init)

        await store.send(.voteTapped(yes: false)) {
            $0.flow = DaoTxFlow.State(
                kind: .vote(yes: false),
                dao: dao,
                proposal: proposal,
                phase: .voting(secondsLeft: (98_160 - 96_001) * 120)
            )
        }
        XCTAssertEqual(store.state.flow?.step, .review)
    }

    func testFlowCompleted_ReloadsOpenProposal() async {
        let dao = makeDao()
        let before = makeProposal(dao: dao)
        let after = makeProposal(dao: dao, isExecuted: true)
        var initial = DaoHub.State()
        initial.selectedDao = dao
        initial.screen = .proposalDetail(before.proposalBullaB58)
        initial.proposals = [before]
        initial.proposalDetail = ProposalFull(brief: before, proposeTxHash: nil, execTxHash: nil, hasPlaintextData: true)
        initial.flow = DaoTxFlow.State(kind: .exec, dao: dao, proposal: before)
        let store = TestStore(initialState: initial, reducer: DaoHub.init) {
            $0.sdkSynchronizer.refreshNow = { }
            $0.sdkSynchronizer.listProposals = { _ in [after] }
            $0.sdkSynchronizer.getProposal = { _ in
                ProposalFull(brief: after, proposeTxHash: nil, execTxHash: "tx", hasPlaintextData: true)
            }
            $0.sdkSynchronizer.daoTreasury = { _ in "0 DRK" }
        }
        store.exhaustivity = .off

        await store.send(.flow(.presented(.delegate(.completed))))
        await store.finish()
        // Treasury and proposal reloads race; check where they leave the state.
        await store.skipReceivedActions()

        XCTAssertEqual(store.state.proposals, [after])
        XCTAssertEqual(store.state.proposalDetail?.execTxHash, "tx")
        XCTAssertEqual(store.state.screen, .proposalDetail(before.proposalBullaB58))
    }

    func testPullToRefresh_StaysOnTheOpenDao() async {
        let dao = makeDao()
        let paid = makeProposal(dao: dao, isExecuted: true)
        var initial = DaoHub.State()
        initial.selectedDao = dao
        initial.screen = .daoDetail(dao.name)
        initial.proposals = [makeProposal(dao: dao)]
        let store = TestStore(initialState: initial, reducer: DaoHub.init) {
            $0.sdkSynchronizer.refreshNow = { }
            $0.sdkSynchronizer.listProposals = { _ in [paid] }
            $0.sdkSynchronizer.daoTreasury = { _ in "180 DRK" }
        }

        await store.send(.pulledToRefresh)
        await store.receive(.daoLoaded(dao, [paid])) { $0.proposals = [paid] }
        await store.receive(.treasuryLoaded("180 DRK")) { $0.treasury = DaoTreasury(text: "180 DRK") }
        XCTAssertEqual(store.state.screen, .daoDetail(dao.name))
    }

    func testChainAdvanced_ReloadsOpenProposal() async {
        let dao = makeDao()
        let before = makeProposal(dao: dao)
        let after = makeProposal(dao: dao, isExecuted: true)
        var initial = DaoHub.State()
        initial.selectedDao = dao
        initial.chainTip = 96_000
        initial.screen = .proposalDetail(before.proposalBullaB58)
        initial.proposalDetail = ProposalFull(brief: before, proposeTxHash: nil, execTxHash: nil, hasPlaintextData: true)
        let detail = ProposalFull(brief: after, proposeTxHash: nil, execTxHash: "tx", hasPlaintextData: true)
        let store = TestStore(initialState: initial, reducer: DaoHub.init) {
            $0.sdkSynchronizer.getProposal = { _ in detail }
        }

        await store.send(.chainAdvanced(96_000))
        await store.send(.chainAdvanced(96_001)) { $0.chainTip = 96_001 }
        await store.receive(.proposalLoaded(detail)) {
            $0.isLoading = false
            $0.proposalDetail = detail
        }
    }

    func testChainAdvanced_HubWithNothingPendingDoesNotReload() async {
        var initial = DaoHub.State()
        initial.daos = [makeDao()]
        initial.allProposals = [makeProposal(isExecuted: true)]
        let store = TestStore(initialState: initial, reducer: DaoHub.init)

        await store.send(.chainAdvanced(96_001)) { $0.chainTip = 96_001 }
    }

    func testChainAdvanced_HubFollowsAnOpenVote() async {
        let dao = makeDao()
        var initial = DaoHub.State()
        initial.daos = [dao]
        initial.allProposals = [makeProposal(dao: dao)]
        let voted = makeProposal(dao: dao, tally: .sample(ownVote: true))
        let store = TestStore(initialState: initial, reducer: DaoHub.init) {
            $0.sdkSynchronizer.listDaos = { [dao] }
            $0.sdkSynchronizer.listProposals = { _ in [voted] }
            $0.sdkSynchronizer.listMintAuthorities = { [] }
            $0.sdkSynchronizer.listTokenBalances = { [] }
        }

        await store.send(.chainAdvanced(96_001)) { $0.chainTip = 96_001 }
        await store.receive(.hubLoaded([dao]))
        await store.receive(.overviewLoaded([voted], [], [])) { $0.allProposals = [voted] }
    }

    // MARK: - Import and tokens

    func testSubmitImport_ReloadsHub() async {
        let imported = LockIsolated<String?>(nil)
        let store = TestStore(initialState: DaoHub.State(), reducer: DaoHub.init) {
            $0.sdkSynchronizer.daoImport = { name, _ in
                imported.setValue(name)
                return "ok"
            }
            $0.sdkSynchronizer.isWalletPrepared = { true }
            $0.sdkSynchronizer.refreshNow = { }
            $0.sdkSynchronizer.latestState = { SynchronizerState(syncStatus: .upToDate) }
            $0.sdkSynchronizer.listDaos = { [] }
            $0.sdkSynchronizer.listProposals = { _ in [] }
            $0.sdkSynchronizer.listMintAuthorities = { [] }
            $0.sdkSynchronizer.listTokenBalances = { [] }
        }

        await store.send(.submitImport(" Guild ", "toml")) { $0.actionInProgress = true }
        await store.receive(.actionFinished(.success("DAO imported."), .hub)) {
            $0.actionInProgress = false
            $0.actionResult = .success("DAO imported.")
        }
        await store.receive(.loadHub) { $0.isLoading = true }
        await store.receive(.hubLoaded([])) { $0.isLoading = false }
        await store.receive(.overviewLoaded([], [], []))
        XCTAssertEqual(imported.value, "Guild")
    }

    func testSubmitIssue_TryingAgainUsesTheSameToken() async {
        let made = LockIsolated(0)
        let minted = LockIsolated<[String]>([])
        let store = TestStore(initialState: DaoHub.State(), reducer: DaoHub.init) {
            $0.userStoredPreferences.areBiometricsEnabled = { false }
            $0.sdkSynchronizer.tokenGenerate = { _ in
                made.withValue { $0 += 1 }
                return "token\(made.value)"
            }
            $0.sdkSynchronizer.tokenMint = { token, _, _ in
                minted.withValue { $0.append(token) }
                if minted.value.count == 1 { throw TestFailure() }
                return "tx"
            }
            $0.sdkSynchronizer.listProposals = { _ in [] }
            $0.sdkSynchronizer.listMintAuthorities = { [] }
            $0.sdkSynchronizer.listTokenBalances = { [] }
        }
        store.exhaustivity = .off

        await store.send(.submitIssue("VOTE", "10", "addr"))
        await store.finish()
        await store.skipReceivedActions()
        XCTAssertEqual(store.state.actionResult, .error("Not enough DRK for the fee"))

        await store.send(.submitIssue("VOTE", "10", "addr"))
        await store.finish()
        await store.skipReceivedActions()
        XCTAssertEqual(store.state.actionResult, .success("Tokens issued."))
        XCTAssertEqual(minted.value, ["token1", "token1"])
        XCTAssertNil(store.state.unissuedToken)
    }

    func testSubmitIssue_IgnoredWhileActionInProgress() async {
        var initial = DaoHub.State()
        initial.actionInProgress = true
        let store = TestStore(initialState: initial, reducer: DaoHub.init)

        await store.send(.submitIssue("VOTE", "10", "addr"))
    }
}

// MARK: - DAO transaction flow

@MainActor
final class DaoTxFlowTests: XCTestCase {
    func testPropose_WalksStepsAndBroadcastsAfterReview() async {
        struct Call: Equatable {
            let dao: String
            let windows: UInt64
            let amount: String
            let token: String?
            let recipient: String
        }
        let call = LockIsolated<Call?>(nil)
        let dao = makeDao()
        let store = TestStore(
            initialState: DaoTxFlow.State(kind: .propose, dao: dao, treasury: DaoTreasury(text: "5 DRK")),
            reducer: DaoTxFlow.init
        ) {
            $0.derivationTool.isDarkFiAddress = { address, _ in address == "good-address" }
            $0.userStoredPreferences.areBiometricsEnabled = { false }
            $0.sdkSynchronizer.daoProposeTransfer = { dao, windows, amount, token, recipient in
                call.setValue(Call(dao: dao, windows: windows, amount: amount, token: token, recipient: recipient))
                return "proposal-bulla"
            }
        }

        await store.send(.continueTapped)
        // The keypad types the decimal separator of the phone's region.
        let typed = "2\(Locale.current.decimalSeparator ?? ".")50"
        await store.send(.binding(.set(\.amountInput, typed))) { $0.amountInput = typed }
        await store.send(.continueTapped) { $0.step = .recipient }

        await store.send(.binding(.set(\.recipient, "bad"))) { $0.recipient = "bad" }
        await store.send(.continueTapped)
        await store.send(.binding(.set(\.recipient, " good-address "))) {
            $0.recipient = " good-address "
            $0.isRecipientValid = true
        }
        await store.send(.continueTapped) { $0.step = .duration }
        await store.send(.durationSelected(6)) { $0.durationWindows = 6 }
        await store.send(.continueTapped) { $0.step = .review }

        await store.send(.confirmTapped) { $0.step = .sending }
        await store.receive(.finished(.success("proposal-bulla"))) {
            $0.resultId = "proposal-bulla"
            $0.step = .success
        }
        await store.receive(.delegate(.completed))

        XCTAssertEqual(
            call.value,
            Call(dao: "Guild", windows: 6, amount: "2.5", token: "DRK", recipient: "good-address")
        )
    }

    func testPropose_BackWalksStepsThenCloses() async {
        let dismissed = LockIsolated(false)
        var initial = DaoTxFlow.State(kind: .propose, dao: makeDao())
        initial.step = .duration
        let store = TestStore(initialState: initial, reducer: DaoTxFlow.init) {
            $0.dismiss = DismissEffect { dismissed.setValue(true) }
        }

        await store.send(.backTapped) { $0.step = .recipient }
        await store.send(.backTapped) { $0.step = .amount }
        await store.send(.backTapped)
        XCTAssertTrue(dismissed.value)
    }

    func testFund_LoadsWalletTokensAndBlocksOverspend() async {
        let drk = TokenBalanceInfo(tokenId: "DRK", displayLabel: "DRK", balanceAtomic: 150_000_000)
        let store = TestStore(
            initialState: DaoTxFlow.State(kind: .fund, dao: makeDao()),
            reducer: DaoTxFlow.init
        ) {
            $0.userStoredPreferences.areBiometricsEnabled = { false }
            $0.sdkSynchronizer.listTokenBalances = { [drk] }
            $0.sdkSynchronizer.listMintAuthorities = { [] }
            $0.sdkSynchronizer.daoFund = { _, amount, token in
                XCTAssertEqual(amount, "1")
                XCTAssertNil(token)
                return "fund-tx"
            }
        }

        await store.send(.onAppear)
        await store.receive(.tokensLoaded([drk], [])) {
            $0.tokenNames = DaoTokenNames(balances: [drk])
            $0.tokens = [DaoTxFlow.State.TokenChoice(tokenArg: nil, label: "DRK", available: "1.5")]
        }

        await store.send(.binding(.set(\.amountInput, "2"))) { $0.amountInput = "2" }
        XCTAssertTrue(store.state.amountExceedsAvailable)
        await store.send(.continueTapped)

        await store.send(.binding(.set(\.amountInput, "1"))) { $0.amountInput = "1" }
        await store.send(.continueTapped) { $0.step = .review }
        await store.send(.confirmTapped) { $0.step = .sending }
        await store.receive(.finished(.success("fund-tx"))) {
            $0.resultId = "fund-tx"
            $0.step = .success
        }
        await store.receive(.delegate(.completed))
    }

    func testVote_FailureShowsMessageAndRetryReturnsToReview() async {
        let proposal = makeProposal()
        let store = TestStore(
            initialState: DaoTxFlow.State(kind: .vote(yes: true), dao: makeDao(), proposal: proposal),
            reducer: DaoTxFlow.init
        ) {
            $0.userStoredPreferences.areBiometricsEnabled = { false }
            $0.sdkSynchronizer.daoVote = { _, _ in throw DarkfiError(message: "Not enough DRK for the fee") }
        }

        XCTAssertEqual(store.state.step, .review)
        await store.send(.confirmTapped) { $0.step = .sending }
        await store.receive(.finished(.failure(.init(message: "Not enough DRK for the fee")))) {
            $0.errorMessage = "Not enough DRK for the fee"
            $0.step = .failed
        }
        await store.send(.retryTapped) {
            $0.errorMessage = nil
            $0.step = .review
        }
    }

    /// A vote, a proposal and a payout take coins out of the wallet, as Send does.
    func testADaoTransactionAsksForThePin() async {
        for knowsPin in [true, false] {
            let votes = LockIsolated(0)
            let store = TestStore(
                initialState: DaoTxFlow.State(kind: .vote(yes: true), dao: makeDao(), proposal: makeProposal()),
                reducer: DaoTxFlow.init
            ) {
                $0.userStoredPreferences.areBiometricsEnabled = { false }
                $0.localAuthenticationContext = Self.noDevice
                $0.ownerPin = OwnerPinClient(isSet: { true }, ask: { _ in knowsPin })
                $0.sdkSynchronizer.daoVote = { _, _ in
                    votes.withValue { $0 += 1 }
                    return "vote-tx"
                }
            }
            store.exhaustivity = .off(showSkippedAssertions: false)
            await store.send(.confirmTapped)
            await store.receive(.ownerAnswered(knowsPin))
            await store.finish()
            XCTAssertEqual(votes.value, knowsPin ? 1 : 0)
        }
    }

    func testIssuingAndFreezingATokenAskForThePin() async {
        let store = TestStore(initialState: DaoHub.State(), reducer: DaoHub.init) {
            $0.userStoredPreferences.areBiometricsEnabled = { false }
            $0.localAuthenticationContext = Self.noDevice
            $0.ownerPin = OwnerPinClient(isSet: { true }, ask: { _ in false })
            $0.sdkSynchronizer.tokenMint = { _, _, _ in XCTFail("issued"); return "" }
            $0.sdkSynchronizer.tokenGenerate = { _ in XCTFail("created"); return "" }
            $0.sdkSynchronizer.tokenFreeze = { _ in XCTFail("frozen"); return "" }
        }
        for action in [DaoHub.Action.submitFreeze("t"), .submitMint("t", "1", "r"), .submitIssue("a", "1", "r")] {
            await store.send(action) { $0.actionInProgress = true }
            await store.receive(.actionCancelled) { $0.actionInProgress = false }
        }
    }

    func testAVoteThatMayStillLandIsNotOfferedAgain() async {
        var initial = DaoTxFlow.State(kind: .vote(yes: true), dao: makeDao(), proposal: makeProposal())
        initial.step = .failed
        initial.errorMessage = "Timed out. The payment may still go through. Check your history before you send it again."
        let store = TestStore(initialState: initial, reducer: DaoTxFlow.init)
        XCTAssertTrue(store.state.mayStillLand)
        await store.send(.retryTapped)
    }

    private static let noDevice = LocalAuthContextClientGenerator {
        LocalAuthenticationContextClient(
            biometryType: { .none },
            canEvaluatePolicy: { _ in false },
            evaluatePolicy: { _, _ in false }
        )
    }

    func testSending_IgnoresBackAndSecondConfirm() async {
        var initial = DaoTxFlow.State(kind: .exec, dao: makeDao(), proposal: makeProposal())
        initial.step = .sending
        let store = TestStore(initialState: initial, reducer: DaoTxFlow.init)

        await store.send(.backTapped)
        await store.send(.confirmTapped)
    }

    func testCreate_ValidatesRulesAndPassesValues() async {
        let created = LockIsolated<[String]>([])
        let ratio = LockIsolated<Double>(0)
        let store = TestStore(
            initialState: DaoTxFlow.State(kind: .create),
            reducer: DaoTxFlow.init
        ) {
            $0.userStoredPreferences.areBiometricsEnabled = { false }
            $0.sdkSynchronizer.daoCreate = { name, proposer, quorum, early, approval, token in
                created.setValue([name, proposer, quorum, early, token])
                ratio.setValue(approval)
                return "dao-bulla"
            }
        }

        await store.send(.continueTapped)
        await store.send(.binding(.set(\.name, " Guild "))) { $0.name = " Guild " }
        await store.send(.knownTokenSelected("tok-vote")) { $0.governanceToken = "tok-vote" }
        await store.send(.continueTapped) { $0.step = .rules }

        await store.send(.binding(.set(\.quorum, "10"))) { $0.quorum = "10" }
        await store.send(.binding(.set(\.earlyQuorum, "5"))) { $0.earlyQuorum = "5" }
        XCTAssertNil(store.state.earlyValue, "Early quorum below the quorum is refused")
        await store.send(.continueTapped)

        await store.send(.binding(.set(\.yesSharePercent, "150"))) { $0.yesSharePercent = "150" }
        await store.send(.binding(.set(\.earlyQuorum, "20"))) { $0.earlyQuorum = "20" }
        XCTAssertNil(store.state.yesShare)
        await store.send(.continueTapped)

        await store.send(.binding(.set(\.yesSharePercent, "67"))) { $0.yesSharePercent = "67" }
        await store.send(.continueTapped) { $0.step = .review }
        await store.send(.confirmTapped) { $0.step = .sending }
        await store.receive(.finished(.success("dao-bulla"))) {
            $0.resultId = "dao-bulla"
            $0.step = .success
        }
        await store.receive(.delegate(.completed))

        XCTAssertEqual(created.value, ["Guild", "1", "10", "20", "tok-vote"])
        XCTAssertEqual(ratio.value, 0.67, accuracy: 0.0001)
    }

    func testCreate_BlankEarlyQuorumUsesQuorum() {
        var state = DaoTxFlow.State(kind: .create)
        state.quorum = "3"
        XCTAssertEqual(state.earlyValue, "3")
    }
}

// MARK: - Governance helpers

final class DaoGovernanceTests: XCTestCase {
    /// L10n runs every string through `String(format:)`; a bare `%` would vanish.
    func testYesShareLabel_KeepsPercentSign() {
        XCTAssertEqual(L10n.Nighthawk.DaoHub.yesShare, "Yes share (%)")
    }

    func testPhase_FollowsChainTip() {
        let proposal = makeProposal()
        XCTAssertEqual(DaoProposalPhase(makeProposal(mintHeight: nil), tip: 96_000), .pending)
        XCTAssertEqual(DaoProposalPhase(proposal, tip: nil), .voting(secondsLeft: nil))
        XCTAssertEqual(DaoProposalPhase(proposal, tip: 96_000), .voting(secondsLeft: 2_159 * 120))
        XCTAssertEqual(DaoProposalPhase(proposal, tip: 98_158), .voting(secondsLeft: 120))
        XCTAssertEqual(DaoProposalPhase(proposal, tip: 98_159), .ended)
        XCTAssertEqual(DaoProposalPhase(makeProposal(isExecuted: true), tip: 96_000), .paid)
    }

    func testDurationText() {
        XCTAssertEqual(DaoVotingClock.durationText(windows: 1), "4 hours")
        XCTAssertEqual(DaoVotingClock.durationText(windows: 6), "1 day")
        XCTAssertEqual(DaoVotingClock.durationText(windows: 18), "3 days")
        XCTAssertEqual(DaoVotingClock.durationText(seconds: 2_159 * 120), "2 days 23 hours")
        XCTAssertEqual(DaoVotingClock.durationText(seconds: 120), "1 hour")
    }

    func testCloseHeight_CountsFromTheStartOfTheProposalWindow() {
        // Mined at 119 (window 0): one window closes at 120, a block later.
        XCTAssertEqual(DaoVotingClock.closeHeight(proposedAfter: 118, windows: 1), 120)
        // Mined at 120 (window 1): one window closes at 240.
        XCTAssertEqual(DaoVotingClock.closeHeight(proposedAfter: 119, windows: 1), 240)
        XCTAssertEqual(DaoVotingClock.closeHeight(proposedAfter: 123, windows: 6), 840)
    }

    func testClosesText_ShowsRealTimeLeftAndBlock() {
        XCTAssertNil(DaoVotingClock.closesText(tip: nil, windows: 1))
        XCTAssertEqual(DaoVotingClock.closesText(tip: 118, windows: 1), "Closes in under an hour, at block 120")
        XCTAssertEqual(DaoVotingClock.closesText(tip: 119, windows: 1), "Closes in about 4 hours, at block 240")
        XCTAssertEqual(DaoVotingClock.closesText(tip: 123, windows: 6), "Closes in about 23 hours, at block 840")
    }

    func testPayment_ParsesSummaryLine() {
        let payment = DaoPayment(summaryLine: "Open · Pay 2.5 DRK to abcdef…")
        XCTAssertEqual(payment?.amount, "2.5")
        XCTAssertEqual(payment?.recipientShort, "abcdef…")
        XCTAssertEqual(payment?.title(tokens: DaoTokenNames()), "Pay 2.5 DRK")
        XCTAssertNil(DaoPayment(summaryLine: "Open · something else"))
    }

    func testProposalTitle_TellsUnreadablePaymentsApart() {
        XCTAssertEqual(makeProposal(id: "7db3BxhvXMYW").title(tokens: DaoTokenNames()), "Pay 2.5 DRK")
        let unreadable = makeProposal(id: "7db3BxhvXMYW", summaryLine: "Open · 1 call")
        XCTAssertEqual(unreadable.title(tokens: DaoTokenNames()), "1 payment · 7db3Bx…")
    }

    func testTreasury_ParsesBalancesAndNotes() {
        XCTAssertEqual(
            DaoTreasury(text: "1.5 DRK\n0 VOTE\n2 tok-abc").balances.map(\.token),
            ["DRK", "tok-abc"]
        )
        XCTAssertEqual(DaoTreasury(text: "0 DRK").note, "The treasury is empty.")
        XCTAssertEqual(
            DaoTreasury(text: "Waiting for the group to be confirmed on chain").note,
            "Waiting for the network to confirm this DAO."
        )
        XCTAssertEqual(
            DaoTreasury(text: "No key to see the treasury").note,
            "This wallet has no key to see the treasury."
        )
    }

    func testTokenNames_PreferAliasThenShortId() {
        let names = DaoTokenNames(authorities: [MintAuthorityBrief(tokenId: "tok-vote", alias: "VOTE", frozen: false)])
        XCTAssertEqual(names.label("DRK"), "DRK")
        XCTAssertEqual(names.label("tok-vote"), "VOTE")
        XCTAssertEqual(names.label("abcdefghijklmnopqrstuvwxyz"), "abcdef…wxyz")
    }

    func testDaoBrief_RolesAndImportState() {
        XCTAssertEqual(makeDao().roleSummary, "You can propose · vote · pay out")
        let viewer = makeDao(canPropose: false, canVote: false, canExec: false, govTokenId: "unknown")
        XCTAssertEqual(viewer.roleSummary, "View only")
        XCTAssertTrue(viewer.isUnimported)
        XCTAssertEqual(makeDao().rulesSummary, "Quorum 1 · passes at 51% yes")
    }
}
