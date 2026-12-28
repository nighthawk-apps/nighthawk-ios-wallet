//
//  DaoTxFlow.swift
//  Home
//
//  Step-by-step DAO transactions, shaped like the wallet send flow:
//  enter details → review → broadcast → result. Nothing is broadcast
//  before the review step's confirm button.
//

import ComposableArchitecture
import DerivationTool
import Foundation
import Generated
import Models
import Pasteboard
import SDKSynchronizer
import SendFlow
import Utils

@Reducer
public struct DaoTxFlow {
    @ObservableState
    public struct State: Equatable {
        public enum Kind: Equatable {
            case propose
            case fund
            case vote(yes: Bool)
            case exec
            case create
        }

        public enum Step: Equatable {
            case amount
            case recipient
            case duration
            case details
            case rules
            case review
            case sending
            case success
            case failed
        }

        public struct TokenChoice: Equatable, Identifiable {
            public var id: String { label }
            /// Token argument for the FFI; nil is native DRK.
            let tokenArg: String?
            let label: String
            /// What can be spent, when known.
            let available: String?
        }

        public var kind: Kind
        public var step: Step
        var dao: DaoBrief?
        var proposal: ProposalBrief?
        var phase: DaoProposalPhase?
        var tokenNames: DaoTokenNames
        var treasury: DaoTreasury

        // Amount
        var tokens: [TokenChoice] = []
        var selectedTokenLabel = "DRK"
        var amountInput = ""
        // Recipient
        var recipient = ""
        // Voting length, in 4-hour windows
        var durationWindows: Int64 = 18
        /// Wallet's chain tip when the flow opened, for real voting close times.
        var chainTip: Int64?
        // Create
        var name = ""
        var governanceToken = ""
        var knownTokens: [TokenChoice] = []
        var yesSharePercent = "51"
        var quorum = "1"
        var proposerMinimum = "1"
        var earlyQuorum = ""
        // Result
        var resultId: String?
        var errorMessage: String?
        var isRecipientValid = false

        init(
            kind: Kind,
            dao: DaoBrief? = nil,
            proposal: ProposalBrief? = nil,
            phase: DaoProposalPhase? = nil,
            tokenNames: DaoTokenNames = DaoTokenNames(),
            treasury: DaoTreasury = DaoTreasury(),
            chainTip: Int64? = nil
        ) {
            self.kind = kind
            self.chainTip = chainTip
            self.dao = dao
            self.proposal = proposal
            self.phase = phase
            self.tokenNames = tokenNames
            self.treasury = treasury
            self.step = Self.steps(for: kind).first ?? .review
            if kind == .propose {
                tokens = Self.treasuryChoices(treasury, names: tokenNames)
            }
        }

        static func steps(for kind: Kind) -> [Step] {
            switch kind {
            case .propose: return [.amount, .recipient, .duration, .review]
            case .fund: return [.amount, .review]
            case .vote, .exec: return [.review]
            case .create: return [.details, .rules, .review]
            }
        }
    }

    public enum Action: BindableAction, Equatable {
        case binding(BindingAction<State>)
        case onAppear
        case tokensLoaded([TokenBalanceInfo], [MintAuthorityBrief])
        case tokenSelected(String)
        case knownTokenSelected(String)
        case durationSelected(Int64)
        case pasteRecipientTapped
        case continueTapped
        case backTapped
        case confirmTapped
        case ownerAnswered(Bool)
        case finished(Result<String, Failure>)
        case retryTapped
        case doneTapped
        case delegate(Delegate)

        public struct Failure: Error, Equatable {
            let message: String
        }

        public enum Delegate: Equatable {
            /// The flow broadcast something; the hub should reload.
            case completed
        }
    }

    private enum CancelID { case spendCheck }

    private let spendCheck = SpendCheck()

    @Dependency(\.derivationTool) var derivationTool
    @Dependency(\.dismiss) var dismiss
    @Dependency(\.pasteboard) var pasteboard
    @Dependency(\.sdkSynchronizer) var sdkSynchronizer

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .binding(\.recipient):
                state.isRecipientValid = derivationTool.isDarkFiAddress(
                    state.recipient.trimmingCharacters(in: .whitespacesAndNewlines),
                    DarkfiNetwork.activeLabel
                )
                return .none

            case .binding:
                return .none

            case .onAppear:
                guard state.kind == .fund || state.kind == .create else { return .none }
                let sdk = sdkSynchronizer
                return .run { send in
                    let balances = (try? await sdk.listTokenBalances()) ?? []
                    let authorities = (try? await sdk.listMintAuthorities()) ?? []
                    await send(.tokensLoaded(balances, authorities))
                }

            case let .tokensLoaded(balances, authorities):
                let names = DaoTokenNames(balances: balances, authorities: authorities)
                state.tokenNames = names
                if state.kind == .fund {
                    state.tokens = balances.map {
                        let native = SendFlow.State.isNativeDrkToken(tokenId: $0.tokenId, displayLabel: $0.displayLabel)
                        return State.TokenChoice(
                            tokenArg: native ? nil : $0.tokenId,
                            label: native ? "DRK" : names.label($0.tokenId),
                            available: DaoTxFlow.trimmed($0.balanceFormatted)
                        )
                    }
                    if state.tokens.isEmpty {
                        state.tokens = [State.TokenChoice(tokenArg: nil, label: "DRK", available: nil)]
                    }
                    if state.selectedToken == nil, let first = state.tokens.first {
                        state.selectedTokenLabel = first.label
                    }
                } else {
                    var seen = Set<String>()
                    state.knownTokens = (authorities.map(\.tokenId) + balances.map(\.tokenId))
                        .filter { seen.insert($0).inserted }
                        .map { State.TokenChoice(tokenArg: $0, label: names.label($0), available: nil) }
                }
                return .none

            case let .tokenSelected(label):
                state.selectedTokenLabel = label
                return .none

            case let .knownTokenSelected(tokenId):
                state.governanceToken = tokenId
                return .none

            case let .durationSelected(windows):
                state.durationWindows = max(1, windows)
                return .none

            case .pasteRecipientTapped:
                if let text = pasteboard.getString()?.data {
                    state.recipient = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    state.isRecipientValid = derivationTool.isDarkFiAddress(state.recipient, DarkfiNetwork.activeLabel)
                }
                return .none

            case .continueTapped:
                guard state.canContinue else { return .none }
                let steps = State.steps(for: state.kind)
                if let index = steps.firstIndex(of: state.step), index + 1 < steps.count {
                    state.step = steps[index + 1]
                }
                return .none

            case .backTapped:
                let steps = State.steps(for: state.kind)
                switch state.step {
                case .sending, .success:
                    return .none
                case .failed:
                    state.step = .review
                    return .none
                default:
                    guard let index = steps.firstIndex(of: state.step), index > 0 else {
                        return .run { _ in await dismiss() }
                    }
                    state.step = steps[index - 1]
                    return .none
                }

            case .confirmTapped:
                guard state.step == .review else { return .none }
                guard spendCheck.isNeeded else { return broadcast(&state) }
                return .run { [spendCheck] send in
                    await send(.ownerAnswered(await spendCheck.passes()))
                }
                .cancellable(id: CancelID.spendCheck, cancelInFlight: true)

            case let .ownerAnswered(isOwner):
                guard isOwner, state.step == .review else { return .none }
                return broadcast(&state)

            case let .finished(.success(id)):
                state.resultId = id
                state.step = .success
                return .send(.delegate(.completed))

            case let .finished(.failure(failure)):
                state.errorMessage = failure.message
                state.step = .failed
                return .none

            case .retryTapped:
                guard !state.mayStillLand else { return .none }
                state.step = .review
                state.errorMessage = nil
                return .none

            case .doneTapped:
                return .run { _ in await dismiss() }

            case .delegate:
                return .none
            }
        }
    }
}

// MARK: - Derived values

extension DaoTxFlow.State {
    var mayStillLand: Bool { SendOutcome.mayStillLand(errorMessage) }

    static func treasuryChoices(_ treasury: DaoTreasury, names: DaoTokenNames) -> [TokenChoice] {
        let held = treasury.balances.map {
            TokenChoice(tokenArg: $0.token, label: names.label($0.token), available: $0.amount)
        }
        if held.contains(where: { $0.label == "DRK" }) { return held }
        return [TokenChoice(tokenArg: nil, label: "DRK", available: nil)] + held
    }

    var selectedToken: TokenChoice? {
        tokens.first { $0.label == selectedTokenLabel }
    }

    var amount: String? { DaoDecimalInput.normalizedPositive(amountInput) }

    /// Funding cannot exceed the wallet balance, a proposal cannot exceed what
    /// the treasury holds: drk refuses both.
    var amountExceedsAvailable: Bool {
        guard let amount, let wanted = DrkAmount.from(decimalString: amount) else { return false }
        guard let available = selectedToken?.available else { return kind == .propose }
        guard let have = DrkAmount.from(decimalString: available) else { return false }
        return wanted > have
    }

    /// Yes share as a ratio (51 → 0.51), or nil outside 1–100. The DAO stores whole percents only.
    var yesShare: Double? {
        guard let percent = DaoDecimalInput.normalizedPositive(yesSharePercent),
              let value = Double(percent), value <= 100, value == value.rounded()
        else { return nil }
        return value / 100
    }

    var quorumValue: String? { DaoDecimalInput.normalizedPositive(quorum) }
    var proposerValue: String? { DaoDecimalInput.normalizedPositive(proposerMinimum) }
    var earlyValue: String? {
        let trimmed = earlyQuorum.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return quorumValue }
        guard let early = DaoDecimalInput.normalizedPositive(trimmed),
              let quorum = quorumValue,
              let earlyAmount = DrkAmount.from(decimalString: early),
              let quorumAmount = DrkAmount.from(decimalString: quorum),
              earlyAmount >= quorumAmount
        else { return nil }
        return early
    }

    var canContinue: Bool {
        switch step {
        case .amount:
            return amount != nil && !amountExceedsAvailable
        case .recipient:
            return isRecipientValid
        case .duration:
            return durationWindows > 0
        case .details:
            return !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && !governanceToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .rules:
            return yesShare != nil && quorumValue != nil && proposerValue != nil && earlyValue != nil
        case .review, .sending, .success, .failed:
            return false
        }
    }

    var payment: DaoPayment? {
        proposal.flatMap { DaoPayment(summaryLine: $0.summaryLine) }
    }
}

// MARK: - Broadcast

extension DaoTxFlow {
    func submit(_ state: State) -> Effect<Action> {
        let sdk = sdkSynchronizer
        let daoName = state.dao?.name ?? ""
        let proposalId = state.proposal?.proposalBullaB58 ?? ""
        let amount = state.amount ?? ""
        let tokenArg = state.selectedToken?.tokenArg
        let recipient = state.recipient.trimmingCharacters(in: .whitespacesAndNewlines)
        let windows = UInt64(state.durationWindows)
        let kind = state.kind
        let create = (
            name: state.name.trimmingCharacters(in: .whitespacesAndNewlines),
            proposer: state.proposerValue ?? "",
            quorum: state.quorumValue ?? "",
            early: state.earlyValue ?? "",
            ratio: state.yesShare ?? 0,
            token: state.governanceToken.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        return .run { send in
            do {
                let id: String
                switch kind {
                case .propose:
                    id = try await sdk.daoProposeTransfer(daoName, windows, amount, tokenArg, recipient)
                case .fund:
                    id = try await sdk.daoFund(daoName, amount, tokenArg)
                case let .vote(yes):
                    id = try await sdk.daoVote(proposalId, yes)
                case .exec:
                    id = try await sdk.daoExec(proposalId)
                case .create:
                    id = try await sdk.daoCreate(
                        create.name, create.proposer, create.quorum, create.early, create.ratio, create.token
                    )
                }
                await send(.finished(.success(id)))
            } catch {
                await send(.finished(.failure(Action.Failure(message: DaoTxFlow.message(for: error)))))
            }
        }
    }

    private func broadcast(_ state: inout State) -> Effect<Action> {
        state.step = .sending
        state.errorMessage = nil
        return submit(state)
    }

    /// "12.50000000" → "12.5".
    static func trimmed(_ decimal: String) -> String {
        guard decimal.contains(".") else { return decimal }
        var text = decimal
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }

    static func message(for error: Error) -> String {
        if let darkfi = error as? DarkfiError { return darkfi.message }
        return error.localizedDescription
    }
}
