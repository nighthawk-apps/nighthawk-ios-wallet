//
//  DaoHub.swift
//  stealth
//
//  DAO hub: DAOs → one DAO (treasury, proposals) → one proposal.
//  Every on-chain DAO action runs through DaoTxFlow, which reviews before it
//  broadcasts. Data comes from the Rust core via the SDK synchronizer.
//

import ComposableArchitecture
import Foundation
import Generated
import SDKSynchronizer
import Utils

@Reducer
public struct DaoHub {
    public enum ActionResult: Equatable {
        case success(String)
        case error(String)
    }

    public enum Refresh: Equatable {
        case hub
        case authorities
    }

    public enum Action: Equatable {
        case onAppear
        case onDisappear
        case chainAdvanced(Int64)
        case loadHub
        case hubLoaded([DaoBrief])
        case overviewLoaded([ProposalBrief], [MintAuthorityBrief], [TokenBalanceInfo])
        case daoSelected(String)
        case daoLoaded(DaoBrief?, [ProposalBrief])
        case treasuryLoaded(String)
        case proposalSelected(String)
        case waitingProposalSelected(ProposalBrief)
        case proposalLoaded(ProposalFull?)
        case backTapped
        case errorOccurred(String)

        // Transactions, each through DaoTxFlow
        case createTapped
        case proposeTapped
        case fundTapped
        case voteTapped(yes: Bool)
        case payOutTapped
        case flow(PresentationAction<DaoTxFlow.Action>)

        // Import, tokens, sharing
        case submitImport(String, String)
        case submitIssue(String, String, String)
        /// A new token waits for its first issue; nil once it was issued.
        case tokenCreated(UnissuedToken?)
        case submitMint(String, String, String)
        case submitFreeze(String)
        case actionFinished(ActionResult, Refresh?)
        case exportRole(String)
        case roleExported(String)
        case clearRoleExport
        case clearActionResult
    }

    private enum CancelID: Hashable {
        case daoLoad
        case treasury
        case proposalLoad
        case chain
    }

    @Dependency(\.mainQueue) var mainQueue
    @Dependency(\.sdkSynchronizer) var sdkSynchronizer

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .onAppear:
                return .merge(loadHub(&state), observeChain())

            case .onDisappear:
                return .cancel(id: CancelID.chain)

            case let .chainAdvanced(height):
                guard height > 0, height != state.chainTip else { return .none }
                state.chainTip = height
                return refreshOpenScreen(state)

            case .loadHub:
                return loadHub(&state)

            case let .hubLoaded(daos):
                state.isLoading = false
                state.daos = daos
                return loadOverview()

            case let .overviewLoaded(proposals, authorities, balances):
                state.allProposals = proposals
                state.mintAuthorities = authorities
                state.tokenNames = DaoTokenNames(balances: balances, authorities: authorities)
                return .none

            case let .daoSelected(name):
                state.isLoading = true
                state.errorMessage = nil
                state.screen = .daoDetail(name)
                state.proposals = []
                state.treasury = nil
                state.chainTip = currentTip()
                let dao = state.daos.first(where: { $0.name == name })
                return loadDao(name, brief: dao)

            case let .daoLoaded(dao, proposals):
                state.isLoading = false
                state.selectedDao = dao
                state.proposals = proposals
                guard let dao else {
                    state.errorMessage = L10n.Nighthawk.DaoHub.daoNotFound
                    return .none
                }
                return loadTreasury(dao.name)

            case let .treasuryLoaded(text):
                state.treasury = DaoTreasury(text: text)
                return .none

            case let .proposalSelected(bulla):
                state.proposalCameFromHub = false
                return openProposal(bulla, &state)

            case let .waitingProposalSelected(proposal):
                state.proposalCameFromHub = true
                state.selectedDao = state.daos.first { $0.bullaB58 == proposal.daoBullaB58 }
                return openProposal(proposal.proposalBullaB58, &state)

            case let .proposalLoaded(detail):
                state.isLoading = false
                state.proposalDetail = detail
                if detail == nil {
                    state.errorMessage = L10n.Nighthawk.DaoHub.proposalNotFound
                }
                return .none

            case .backTapped:
                state.errorMessage = nil
                switch state.screen {
                case .proposalDetail:
                    if let dao = state.selectedDao, !state.proposalCameFromHub {
                        state.screen = .daoDetail(dao.name)
                    } else {
                        state.screen = .hub
                        state.selectedDao = nil
                    }
                case .daoDetail:
                    state.screen = .hub
                    state.selectedDao = nil
                case .hub:
                    break
                }
                return .none

            case let .errorOccurred(message):
                state.isLoading = false
                state.errorMessage = message
                return .none

            case .createTapped:
                state.flow = DaoTxFlow.State(kind: .create, tokenNames: state.tokenNames)
                return .none

            case .proposeTapped:
                guard let dao = state.selectedDao, dao.canPropose else { return .none }
                state.flow = DaoTxFlow.State(
                    kind: .propose,
                    dao: dao,
                    tokenNames: state.tokenNames,
                    treasury: state.treasury ?? DaoTreasury(),
                    chainTip: state.chainTip
                )
                return .none

            case .fundTapped:
                guard let dao = state.selectedDao else { return .none }
                state.flow = DaoTxFlow.State(kind: .fund, dao: dao, tokenNames: state.tokenNames)
                return .none

            case let .voteTapped(yes):
                guard let proposal = state.proposalDetail?.brief, state.selectedDao?.canVote == true else {
                    return .none
                }
                state.flow = DaoTxFlow.State(
                    kind: .vote(yes: yes),
                    dao: state.selectedDao,
                    proposal: proposal,
                    phase: state.phase(of: proposal),
                    tokenNames: state.tokenNames
                )
                return .none

            case .payOutTapped:
                guard let proposal = state.proposalDetail?.brief, state.selectedDao?.canExec == true else {
                    return .none
                }
                state.flow = DaoTxFlow.State(
                    kind: .exec,
                    dao: state.selectedDao,
                    proposal: proposal,
                    phase: state.phase(of: proposal),
                    tokenNames: state.tokenNames
                )
                return .none

            case .flow(.presented(.delegate(.completed))):
                return refreshAfterTransaction(state)

            case .flow:
                return .none

            case let .submitImport(name, toml):
                let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                let trimmedToml = toml.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !state.actionInProgress, !trimmedName.isEmpty, !trimmedToml.isEmpty else { return .none }
                return runAction(&state, refresh: .hub, success: L10n.Nighthawk.DaoHub.imported) { sdk in
                    _ = try await sdk.daoImport(trimmedName, trimmedToml)
                }

            case let .submitIssue(alias, amount, recipient):
                guard !state.actionInProgress, let amountValue = DaoDecimalInput.normalizedPositive(amount) else {
                    return .none
                }
                let aliasValue = alias.trimmingCharacters(in: .whitespacesAndNewlines)
                let recipientValue = recipient.trimmingCharacters(in: .whitespacesAndNewlines)
                return issueNewToken(&state, alias: aliasValue, amount: amountValue, recipient: recipientValue)

            case let .tokenCreated(token):
                state.unissuedToken = token
                return .none

            case let .submitMint(tokenId, amount, recipient):
                guard !state.actionInProgress, let amountValue = DaoDecimalInput.normalizedPositive(amount) else {
                    return .none
                }
                let recipientValue = recipient.trimmingCharacters(in: .whitespacesAndNewlines)
                return runAction(&state, refresh: .authorities, success: L10n.Nighthawk.DaoHub.tokenIssued) { sdk in
                    _ = try await sdk.tokenMint(tokenId, amountValue, recipientValue)
                }

            case let .submitFreeze(tokenId):
                guard !state.actionInProgress else { return .none }
                return runAction(&state, refresh: .authorities, success: L10n.Nighthawk.DaoHub.supplyFrozen) { sdk in
                    _ = try await sdk.tokenFreeze(tokenId)
                }

            case let .actionFinished(result, refresh):
                state.actionInProgress = false
                state.actionResult = result
                guard case .success = result, let refresh else { return .none }
                switch refresh {
                case .hub: return .send(.loadHub)
                case .authorities: return loadOverview()
                }

            case let .exportRole(role):
                guard let dao = state.selectedDao else { return .none }
                let sdk = sdkSynchronizer
                let name = dao.name
                return .run { send in
                    do {
                        await send(.roleExported(try await sdk.daoExportRole(name, role)))
                    } catch {
                        await send(.actionFinished(.error(error.localizedDescription), nil))
                    }
                }

            case let .roleExported(payload):
                state.roleExport = payload
                return .none

            case .clearRoleExport:
                state.roleExport = nil
                return .none

            case .clearActionResult:
                state.actionResult = nil
                return .none
            }
        }
        .ifLet(\.$flow, action: \.flow) {
            DaoTxFlow()
        }
    }
}

extension DaoHub {
    func currentTip() -> Int64? {
        let height = Int64(sdkSynchronizer.latestState().latestBlockHeight)
        return height > 0 ? height : nil
    }

    func loadHub(_ state: inout State) -> Effect<Action> {
        guard sdkSynchronizer.isWalletPrepared() else {
            state.isLoading = false
            state.errorMessage = Self.walletNotReadyMessage(for: .unprepared)
            return .none
        }
        let syncStatus = sdkSynchronizer.latestState().syncStatus
        switch syncStatus {
        case .unprepared, .stopped:
            state.isLoading = false
            state.errorMessage = Self.walletNotReadyMessage(for: syncStatus)
            return .none
        case .syncing, .upToDate, .error:
            break
        }
        state.isLoading = true
        state.errorMessage = nil
        state.screen = .hub
        state.chainTip = currentTip()
        let sdk = sdkSynchronizer
        return .run { send in
            do {
                try await sdk.refreshNow()
                await send(.hubLoaded(try await sdk.listDaos()))
            } catch {
                await send(.errorOccurred(error.localizedDescription))
            }
        }
    }

    func loadOverview() -> Effect<Action> {
        let sdk = sdkSynchronizer
        return .run { send in
            let proposals = (try? await sdk.listProposals(nil)) ?? []
            let authorities = (try? await sdk.listMintAuthorities()) ?? []
            let balances = (try? await sdk.listTokenBalances()) ?? []
            await send(.overviewLoaded(proposals, authorities, balances))
        }
    }

    func loadDao(_ name: String, brief: DaoBrief?) -> Effect<Action> {
        let sdk = sdkSynchronizer
        return .run { send in
            do {
                await send(.daoLoaded(brief, try await sdk.listProposals(name)))
            } catch {
                await send(.errorOccurred(error.localizedDescription))
            }
        }
        .cancellable(id: CancelID.daoLoad, cancelInFlight: true)
    }

    func loadTreasury(_ name: String) -> Effect<Action> {
        let sdk = sdkSynchronizer
        return .run { send in
            let text = (try? await sdk.daoTreasury(name)) ?? L10n.Nighthawk.DaoHub.notScannedYet
            await send(.treasuryLoaded(text))
        }
        .cancellable(id: CancelID.treasury, cancelInFlight: true)
    }

    func openProposal(_ bulla: String, _ state: inout State) -> Effect<Action> {
        state.isLoading = true
        state.errorMessage = nil
        state.screen = .proposalDetail(bulla)
        state.chainTip = currentTip()
        return loadProposal(bulla)
    }

    func loadProposal(_ bulla: String) -> Effect<Action> {
        let sdk = sdkSynchronizer
        return .run { send in
            do {
                await send(.proposalLoaded(try await sdk.getProposal(bulla)))
            } catch {
                await send(.errorOccurred(error.localizedDescription))
            }
        }
        .cancellable(id: CancelID.proposalLoad, cancelInFlight: true)
    }

    /// Follows the chain tip while the hub is on screen. Spaced out so catching
    /// up a long sync does not reload on every block.
    func observeChain() -> Effect<Action> {
        .publisher {
            sdkSynchronizer.stateStream()
                .map { Int64($0.latestBlockHeight) }
                .removeDuplicates()
                .throttle(for: .seconds(2), scheduler: mainQueue, latest: true)
                .map(Action.chainAdvanced)
        }
        .cancellable(id: CancelID.chain, cancelInFlight: true)
    }

    /// A vote or pay-out confirms a block or more after its broadcast, and a vote
    /// closes when the chain crosses a window. Reload the screen on show as blocks
    /// arrive so its phase and actions follow the chain.
    func refreshOpenScreen(_ state: State) -> Effect<Action> {
        let sdk = sdkSynchronizer
        switch state.screen {
        case .hub:
            let live = state.daos.contains { $0.mintHeight == nil } || state.hasLiveProposals
            guard live else { return .none }
            return .run { send in
                if let daos = try? await sdk.listDaos() { await send(.hubLoaded(daos)) }
            }
        case let .daoDetail(name):
            guard let current = state.selectedDao else { return .none }
            return .run { send in
                let brief = (try? await sdk.listDaos())?.first { $0.name == name } ?? current
                if let proposals = try? await sdk.listProposals(name) {
                    await send(.daoLoaded(brief, proposals))
                }
            }
            .cancellable(id: CancelID.daoLoad, cancelInFlight: true)
        case let .proposalDetail(id):
            return .run { send in
                if let detail = try? await sdk.getProposal(id) { await send(.proposalLoaded(detail)) }
            }
            .cancellable(id: CancelID.proposalLoad, cancelInFlight: true)
        }
    }

    /// Reload what a broadcast changed, without leaving the current screen.
    func refreshAfterTransaction(_ state: State) -> Effect<Action> {
        let sdk = sdkSynchronizer
        let daoName = state.selectedDao?.name
        let brief = state.selectedDao
        var proposalId: String?
        if case let .proposalDetail(id) = state.screen { proposalId = id }
        let reloadHub = state.screen == .hub
        return .run { [proposalId] send in
            try? await sdk.refreshNow()
            if reloadHub {
                if let daos = try? await sdk.listDaos() { await send(.hubLoaded(daos)) }
                return
            }
            if let daoName, let proposals = try? await sdk.listProposals(daoName) {
                await send(.daoLoaded(brief, proposals))
            }
            if let proposalId, let detail = try? await sdk.getProposal(proposalId) {
                await send(.proposalLoaded(detail))
            }
        }
    }

    func issueNewToken(_ state: inout State, alias: String, amount: String, recipient: String) -> Effect<Action> {
        state.actionInProgress = true
        state.actionResult = nil
        let sdk = sdkSynchronizer
        let waiting = state.unissuedToken.flatMap { $0.alias == alias ? $0.tokenId : nil }
        return .run { send in
            do {
                let tokenId: String
                if let waiting {
                    tokenId = waiting
                } else {
                    tokenId = try await sdk.tokenGenerate(alias.isEmpty ? nil : alias)
                    await send(.tokenCreated(UnissuedToken(alias: alias, tokenId: tokenId)))
                }
                _ = try await sdk.tokenMint(tokenId, amount, recipient)
                await send(.tokenCreated(nil))
                await send(.actionFinished(.success(L10n.Nighthawk.DaoHub.tokenIssued), .authorities))
            } catch {
                await send(.actionFinished(.error(error.localizedDescription), nil))
            }
        }
    }

    func runAction(
        _ state: inout State,
        refresh: Refresh,
        success: String,
        _ work: @escaping @Sendable (SDKSynchronizerClient) async throws -> Void
    ) -> Effect<Action> {
        state.actionInProgress = true
        state.actionResult = nil
        let sdk = sdkSynchronizer
        return .run { send in
            do {
                try await work(sdk)
                await send(.actionFinished(.success(success), refresh))
            } catch {
                await send(.actionFinished(.error(error.localizedDescription), nil))
            }
        }
    }

    static func walletNotReadyMessage(for status: DarkfiSyncStatus) -> String {
        switch status {
        case .unprepared:
            return L10n.Nighthawk.DaoHub.walletNotReady
        case .stopped:
            return L10n.Nighthawk.DaoHub.walletStopped
        case .syncing:
            return L10n.Nighthawk.DaoHub.walletSyncing
        case let .error(message):
            return L10n.Nighthawk.DaoHub.walletSyncFailed(message)
        case .upToDate:
            return ""
        }
    }
}

enum DaoDecimalInput {
    /// Positive finite amount. `.` and `,` are both decimal separators.
    /// Returns a dot-decimal string, or nil when the text is empty or not positive.
    static func normalizedPositive(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let normalized = normalizeSeparators(trimmed) else { return nil }
        guard let value = Double(normalized), value > 0, value.isFinite else { return nil }
        // The chain stores 8 decimals. More would not be sent as entered.
        let decimals = normalized.split(separator: ".").dropFirst().first?.count ?? 0
        return decimals <= 8 ? normalized : nil
    }

    private static func normalizeSeparators(_ trimmed: String) -> String? {
        var working = trimmed
        if working.contains(","), working.contains(".") {
            guard let lastComma = working.lastIndex(of: ","),
                  let lastDot = working.lastIndex(of: ".")
            else { return nil }
            if lastComma > lastDot {
                working = working.replacingOccurrences(of: ".", with: "")
                working = working.replacingOccurrences(of: ",", with: ".")
            } else {
                working = working.replacingOccurrences(of: ",", with: "")
            }
        } else if working.contains(",") {
            guard working.filter({ $0 == "," }).count == 1 else { return nil }
            working = working.replacingOccurrences(of: ",", with: ".")
        } else if working.filter({ $0 == "." }).count > 1 {
            return nil
        }

        let parts = working.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 1 || parts.count == 2 else { return nil }
        guard parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }) else { return nil }
        return working
    }
}
