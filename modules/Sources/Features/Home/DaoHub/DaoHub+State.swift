//
//  DaoHub+State.swift
//  Home
//
//  DAO hub screen state, kept outside the reducer body so the type stays small.
//

import ComposableArchitecture
import Foundation
import SDKSynchronizer

extension DaoHub {
    @ObservableState
    public struct State: Equatable {
        public enum Screen: Equatable {
            case hub
            case daoDetail(String)
            case proposalDetail(String)
        }

        public var screen: Screen = .hub
        public var isLoading = false
        public var errorMessage: String?

        public var daos: [DaoBrief] = []
        var allProposals: [ProposalBrief] = []
        var mintAuthorities: [MintAuthorityBrief] = []
        var tokenNames = DaoTokenNames()
        /// Wallet chain tip, for voting deadlines. Nil until known.
        var chainTip: Int64?

        public var selectedDao: DaoBrief?
        public var proposals: [ProposalBrief] = []
        /// Nil while the treasury loads.
        var treasury: DaoTreasury?

        public var proposalDetail: ProposalFull?
        /// The proposal was opened from the hub, so Back returns there.
        var proposalCameFromHub = false
        /// A token that was created while its first issue failed. Trying again
        /// under the same name uses it instead of making a second one.
        var unissuedToken: UnissuedToken?

        public var actionInProgress = false
        public var actionResult: ActionResult?
        public var roleExport: String?

        @Presents public var flow: DaoTxFlow.State?

        public init() {}

        func phase(of proposal: ProposalBrief) -> DaoProposalPhase {
            DaoProposalPhase(proposal, tip: chainTip)
        }

        /// Some proposal can still get votes, a block or a payout.
        var hasLiveProposals: Bool {
            allProposals.contains { !$0.isExecuted && DaoStanding(phase(of: $0), $0.tally) != .failed }
        }

        /// Votes and payouts that wait for this member, over all DAOs.
        var waitingItems: [WaitingItem] {
            daos.flatMap { dao in
                allProposals.filter { $0.daoBullaB58 == dao.bullaB58 }.compactMap { proposal in
                    DaoNextStep(dao, proposal, phase(of: proposal)).map {
                        WaitingItem(dao: dao, proposal: proposal, step: $0)
                    }
                }
            }
        }

        func openProposalCount(for dao: DaoBrief) -> Int {
            allProposals.filter { $0.daoBullaB58 == dao.bullaB58 && phase(of: $0).isVoting }.count
        }
    }
    /// A proposal that waits for this member.
    struct WaitingItem: Equatable, Identifiable {
        var id: String { proposal.id }
        let dao: DaoBrief
        let proposal: ProposalBrief
        let step: DaoNextStep
    }

    public struct UnissuedToken: Equatable {
        let alias: String
        let tokenId: String
    }
}
