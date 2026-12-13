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

        public var actionInProgress = false
        public var actionResult: ActionResult?
        public var roleExport: String?

        @Presents public var flow: DaoTxFlow.State?

        public init() {}

        func phase(of proposal: ProposalBrief) -> DaoProposalPhase {
            DaoProposalPhase(proposal, tip: chainTip)
        }

        func openProposalCount(for dao: DaoBrief) -> Int {
            allProposals.filter { $0.daoBullaB58 == dao.bullaB58 && phase(of: $0).isVoting }.count
        }
    }
}
