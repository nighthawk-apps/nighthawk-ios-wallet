//
//  DaoHubView.swift
//  stealth
//
//  DAO hub. DAOs → one DAO (treasury, proposals) → one proposal.
//  Every transaction opens DaoTxFlowView, which reviews before broadcasting.
//

import ComposableArchitecture
import Generated
import Pasteboard
import SDKSynchronizer
import SwiftUI
import UIComponents

public struct DaoHubView: View {
    @Bindable var store: StoreOf<DaoHub>
    let showsEmbeddedHeader: Bool
    @Dependency(\.pasteboard) var pasteboard
    @State private var showImport = false
    @State private var showIssue = false
    @State private var showAbout = false
    @State private var showShare = false
    @State var showProposalDetails = false
    @State private var mintTarget: MintAuthorityBrief?
    @State private var freezeTarget: MintAuthorityBrief?

    public init(store: StoreOf<DaoHub>, showsEmbeddedHeader: Bool = true) {
        self.store = store
        self.showsEmbeddedHeader = showsEmbeddedHeader
    }

    public var body: some View {
        Group {
            switch store.screen {
            case .hub:
                hubScreen
            case .daoDetail:
                daoScreen
            case .proposalDetail:
                proposalScreen
            }
        }
        .refreshable {
            await store.send(.pulledToRefresh).finish()
        }
        .onAppear { store.send(.onAppear) }
        .onDisappear { store.send(.onDisappear) }
        .sheet(item: $store.scope(state: \.flow, action: \.flow)) { flowStore in
            DaoTxFlowView(store: flowStore)
                .nighthawkFormSheet()
        }
        .sheet(isPresented: Binding(
            get: { store.roleExport != nil },
            set: { if !$0 { store.send(.clearRoleExport) } }
        )) {
            RoleQrSheet(payload: store.roleExport ?? "") { store.send(.clearRoleExport) }
        }
        .applyNighthawkBackground()
    }
}

// MARK: - Hub

private extension DaoHubView {
    var importedDaos: [DaoBrief] { store.daos.filter { !$0.isUnimported } }
    var unimportedDaos: [DaoBrief] { store.daos.filter(\.isUnimported) }

    var hubScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if showsEmbeddedHeader {
                    Text(L10n.Nighthawk.DaoHub.title.uppercased())
                        .font(.custom(FontFamily.PulpDisplay.medium.name, size: 28))
                        .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                        .padding(.top, NighthawkLayout.wallpaperWordmarkClearance)
                }
                Text(L10n.Nighthawk.DaoHub.hubIntro)
                    .paragraph(color: Asset.Colors.Nighthawk.parmaviolet.color)

                buttonRow {
                    rowButton(L10n.Nighthawk.DaoHub.startDao) { store.send(.createTapped) }
                        .buttonStyle(.nighthawkPrimary())
                    rowButton(L10n.Nighthawk.DaoHub.importDao) { showImport = true }
                        .buttonStyle(.nighthawkSecondary())
                }
                .disabled(store.actionInProgress)

                if store.isLoading {
                    loadingView
                } else if let error = store.errorMessage {
                    messageView(error)
                } else {
                    needsYouCard
                    if importedDaos.isEmpty {
                        emptyCard
                    }
                    ForEach(importedDaos) { dao in
                        Button { store.send(.daoSelected(dao.name)) } label: { daoCard(dao) }
                            .buttonStyle(.plain)
                    }
                    if !unimportedDaos.isEmpty {
                        seenOnChainSection
                    }
                }

                tokensSection
                resultBanner
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .sheet(isPresented: $showImport) {
            ImportGroupSheet { name, toml in
                showImport = false
                store.send(.submitImport(name, toml))
            }
        }
        .sheet(isPresented: $showIssue) {
            IssueTokenSheet { alias, amount, recipient in
                showIssue = false
                store.send(.submitIssue(alias, amount, recipient))
            }
        }
        .sheet(item: $mintTarget) { auth in
            AmountRecipientSheet(
                title: L10n.Nighthawk.DaoHub.issueMore,
                tokenLabel: store.tokenNames.label(auth.tokenId)
            ) { amount, recipient in
                mintTarget = nil
                store.send(.submitMint(auth.tokenId, amount, recipient))
            }
        }
        .alert(
            L10n.Nighthawk.DaoHub.freezeTitle,
            isPresented: Binding(get: { freezeTarget != nil }, set: { if !$0 { freezeTarget = nil } }),
            presenting: freezeTarget
        ) { auth in
            Button(L10n.Nighthawk.DaoHub.freezeSupply, role: .destructive) {
                store.send(.submitFreeze(auth.tokenId))
                freezeTarget = nil
            }
            Button(L10n.General.cancel, role: .cancel) { freezeTarget = nil }
        } message: { auth in
            Text(L10n.Nighthawk.DaoHub.freezeMessage(store.tokenNames.label(auth.tokenId)))
        }
    }

    /// Votes and payouts that wait for this member, over all DAOs.
    @ViewBuilder
    var needsYouCard: some View {
        let items = store.state.waitingItems
        if !items.isEmpty {
            card(highlight: true) {
                VStack(alignment: .leading, spacing: 4) {
                    sectionTitle(L10n.Nighthawk.DaoHub.needsYou)
                    ForEach(items) { item in
                        Button { store.send(.waitingProposalSelected(item.proposal)) } label: { waitingRow(item) }
                            .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    func waitingRow(_ item: DaoHub.WaitingItem) -> some View {
        let step = item.step == .vote ? L10n.Nighthawk.DaoHub.needsVote : L10n.Nighthawk.DaoHub.needsPayout
        return HStack(spacing: 12) {
            StarSignView(bulla: item.dao.bullaB58, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(paymentTitle(item.proposal))
                    .font(.custom(FontFamily.PulpDisplay.medium.name, size: 16))
                    .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                Text("\(item.dao.name) · \(step)")
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
            }
            Spacer()
            Image(systemName: "chevron.forward")
                .foregroundColor(Asset.Colors.Nighthawk.peach.color)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }

    func daoCard(_ dao: DaoBrief) -> some View {
        let open = store.state.openProposalCount(for: dao)
        return card {
            HStack(alignment: .top, spacing: 14) {
                StarSignView(bulla: dao.bullaB58)
                VStack(alignment: .leading, spacing: 6) {
                    Text(dao.name)
                        .font(.custom(FontFamily.PulpDisplay.medium.name, size: 18))
                        .foregroundColor(Asset.Colors.Nighthawk.peach.color)
                    Text(dao.roleSummary)
                        .caption(color: Asset.Colors.Nighthawk.textHeader.color)
                    Text(dao.rulesSummary)
                        .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                    if open > 0 {
                        pill(L10n.Nighthawk.DaoHub.openVotes(open), color: Asset.Colors.Nighthawk.peach.color)
                    } else if dao.mintHeight == nil {
                        pill(L10n.Nighthawk.DaoHub.phasePending, color: Asset.Colors.Nighthawk.parmaviolet.color)
                    }
                }
                Spacer()
                Image(systemName: "chevron.forward")
                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
            }
        }
    }

    var emptyCard: some View {
        card {
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.Nighthawk.DaoHub.emptyTitle)
                    .font(.custom(FontFamily.PulpDisplay.medium.name, size: 16))
                    .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                Text(L10n.Nighthawk.DaoHub.emptyBody)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
            }
        }
    }

    var seenOnChainSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(L10n.Nighthawk.DaoHub.seenOnChain)
            Text(L10n.Nighthawk.DaoHub.seenOnChainHint)
                .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
            ForEach(unimportedDaos) { dao in
                Text(dao.bullaB58)
                    .font(.custom(FontFamily.IbmPlexMono.regular.name, size: 12))
                    .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
    }

    var tokensSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(L10n.Nighthawk.DaoHub.governanceTokens)
            Text(L10n.Nighthawk.DaoHub.governanceTokensHint)
                .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
            ForEach(store.mintAuthorities) { auth in
                card {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(store.tokenNames.label(auth.tokenId))
                                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 15))
                                .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                            Text(auth.frozen ? L10n.Nighthawk.DaoHub.supplyFrozenShort : L10n.Nighthawk.DaoHub.youCanIssue)
                                .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                        }
                        Spacer()
                        if !auth.frozen {
                            Menu {
                                Button(L10n.Nighthawk.DaoHub.issueMore) { mintTarget = auth }
                                Button(L10n.Nighthawk.DaoHub.freezeSupply, role: .destructive) { freezeTarget = auth }
                            } label: {
                                Image(systemName: "ellipsis.circle")
                                    .font(.system(size: 20))
                                    .foregroundColor(Asset.Colors.Nighthawk.peach.color)
                                    .frame(width: 44, height: 44)
                            }
                            .disabled(store.actionInProgress)
                        }
                    }
                }
            }
            Button(L10n.Nighthawk.DaoHub.createToken) { showIssue = true }
                .buttonStyle(.nighthawkSecondary(width: 220))
                .disabled(store.actionInProgress)
        }
        .padding(.top, 8)
    }
}

// MARK: - One DAO

private extension DaoHubView {
    var daoScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if showsEmbeddedHeader {
                    backHeader(title: store.selectedDao?.name ?? L10n.Nighthawk.DaoHub.title)
                        .padding(.top, NighthawkLayout.wallpaperWordmarkClearance)
                }
                if store.isLoading {
                    loadingView
                } else if let error = store.errorMessage {
                    messageView(error)
                } else if let dao = store.selectedDao {
                    HStack(spacing: 14) {
                        StarSignView(bulla: dao.bullaB58)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(dao.roleSummary)
                                .caption(color: Asset.Colors.Nighthawk.textHeader.color)
                            Text(dao.rulesSummary)
                                .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                        }
                    }
                    treasuryCard(dao)
                    proposalsSection(dao)
                    aboutSection(dao)
                    shareSection(dao)
                    resultBanner
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
    }

    func treasuryCard(_ dao: DaoBrief) -> some View {
        card {
            VStack(alignment: .leading, spacing: 12) {
                Text(L10n.Nighthawk.DaoHub.treasury)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                if let treasury = store.treasury {
                    ForEach(treasury.balances) { balance in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(balance.amount)
                                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 26))
                                .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                            Text(store.tokenNames.label(balance.token))
                                .font(.custom(FontFamily.PulpDisplay.regular.name, size: 16))
                                .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                        }
                    }
                    if let note = treasury.note {
                        Text(note)
                            .paragraph(color: Asset.Colors.Nighthawk.textHeader.color)
                    }
                } else {
                    ProgressView().tint(Asset.Colors.Nighthawk.peach.color)
                }
                buttonRow {
                    if dao.canPropose {
                        rowButton(L10n.Nighthawk.DaoHub.proposePayment) { store.send(.proposeTapped) }
                            .buttonStyle(.nighthawkPrimary())
                            .disabled(store.treasury == nil || dao.mintHeight == nil)
                    }
                    rowButton(L10n.Nighthawk.DaoHub.addFunds) { store.send(.fundTapped) }
                        .buttonStyle(.nighthawkSecondary())
                        .disabled(dao.mintHeight == nil)
                }
                if dao.mintHeight == nil {
                    Text(L10n.Nighthawk.DaoHub.daoPendingHint)
                        .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                }
            }
        }
    }

    func proposalsSection(_ dao: DaoBrief) -> some View {
        let groups = proposalGroups
        return VStack(alignment: .leading, spacing: 10) {
            sectionTitle(L10n.Nighthawk.DaoHub.proposals)
            if store.proposals.isEmpty {
                Text(dao.canPropose ? L10n.Nighthawk.DaoHub.noProposalsCanPropose : L10n.Nighthawk.DaoHub.noProposals)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
            }
            ForEach(groups, id: \.title) { group in
                Text(group.title.uppercased())
                    .font(.custom(FontFamily.PulpDisplay.medium.name, size: 12))
                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                    .padding(.top, 6)
                ForEach(group.items) { proposal in
                    Button { store.send(.proposalSelected(proposal.proposalBullaB58)) } label: {
                        proposalRow(proposal)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    var proposalGroups: [(title: String, items: [ProposalBrief])] {
        let order: [(title: String, matches: (DaoProposalPhase, DaoStanding) -> Bool)] = [
            (L10n.Nighthawk.DaoHub.groupVoting, { phase, _ in phase.isVoting }),
            (L10n.Nighthawk.DaoHub.groupEnded, { phase, standing in phase == .ended && standing != .failed }),
            (L10n.Nighthawk.DaoHub.groupPending, { phase, _ in phase == .pending }),
            (L10n.Nighthawk.DaoHub.groupPaid, { phase, _ in phase == .paid }),
            (L10n.Nighthawk.DaoHub.notPassed, { _, standing in standing == .failed })
        ]
        return order.compactMap { title, matches in
            let items = store.proposals.filter {
                let phase = store.state.phase(of: $0)
                return matches(phase, DaoStanding(phase, $0.tally))
            }
            return items.isEmpty ? nil : (title, items)
        }
    }

    func proposalRow(_ proposal: ProposalBrief) -> some View {
        let payment = DaoPayment(summaryLine: proposal.summaryLine)
        let phase = store.state.phase(of: proposal)
        let standing = DaoStanding(phase, proposal.tally)
        return card {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(paymentTitle(proposal))
                        .font(.custom(FontFamily.PulpDisplay.medium.name, size: 16))
                        .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                    if let payment {
                        Text(L10n.Nighthawk.DaoHub.toRecipient(payment.recipientShort))
                            .font(.custom(FontFamily.IbmPlexMono.regular.name, size: 12))
                            .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                    }
                    if standing != .none {
                        if let tally = proposal.tally { VoteBar(tally: tally).padding(.vertical, 2) }
                        Text([standing.text, proposal.tally?.ownVoteText].compactMap { $0 }.joined(separator: " · "))
                            .caption(color: Asset.Colors.Nighthawk.textHeader.color)
                    }
                    if !standing.isFinal {
                        Text(phase.detail)
                            .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                    }
                }
                Spacer()
                Image(systemName: "chevron.forward")
                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
            }
        }
    }

    func aboutSection(_ dao: DaoBrief) -> some View {
        DisclosureGroup(isExpanded: $showAbout) {
            VStack(alignment: .leading, spacing: 10) {
                infoLine(L10n.Nighthawk.DaoHub.passesWhen, dao.rulesSummary)
                infoLine(L10n.Nighthawk.DaoHub.proposerMinimum, L10n.Nighthawk.DaoHub.tokensAmount(dao.proposerLimitDisplay))
                copyLine(L10n.Nighthawk.DaoHub.governanceToken, dao.govTokenId)
                copyLine(L10n.Nighthawk.DaoHub.daoId, dao.bullaB58)
                if let height = dao.mintHeight {
                    infoLine(L10n.Nighthawk.DaoHub.onChainSince, L10n.Nighthawk.DaoHub.block(height))
                }
            }
            .padding(.top, 8)
        } label: {
            sectionTitle(L10n.Nighthawk.DaoHub.aboutDao)
        }
        .tint(Asset.Colors.Nighthawk.peach.color)
    }

    func shareSection(_ dao: DaoBrief) -> some View {
        DisclosureGroup(isExpanded: $showShare) {
            VStack(alignment: .leading, spacing: 12) {
                Text(L10n.Nighthawk.DaoHub.shareHint)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                shareRow(L10n.Nighthawk.DaoHub.shareProposer, L10n.Nighthawk.DaoHub.shareProposerHint, role: "proposer")
                shareRow(L10n.Nighthawk.DaoHub.shareVoter, L10n.Nighthawk.DaoHub.shareVoterHint, role: "voter")
                shareRow(L10n.Nighthawk.DaoHub.shareExecutor, L10n.Nighthawk.DaoHub.shareExecutorHint, role: "executor")
                shareRow(L10n.Nighthawk.DaoHub.shareAll, L10n.Nighthawk.DaoHub.shareAllHint, role: "all")
            }
            .padding(.top, 8)
        } label: {
            sectionTitle(L10n.Nighthawk.DaoHub.shareAccess)
        }
        .tint(Asset.Colors.Nighthawk.peach.color)
    }

    func shareRow(_ title: String, _ hint: String, role: String) -> some View {
        Button { store.send(.exportRole(role)) } label: {
            card {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title)
                            .font(.custom(FontFamily.PulpDisplay.medium.name, size: 15))
                            .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                        Text(hint)
                            .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                    }
                    Spacer()
                    Image(systemName: "qrcode")
                        .foregroundColor(Asset.Colors.Nighthawk.peach.color)
                }
            }
        }
        .buttonStyle(.plain)
    }
}
