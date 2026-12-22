//
//  DaoHubView+Proposal.swift
//  stealth
//
//  One DAO proposal: how the vote stands and what this member can do.
//

import ComposableArchitecture
import Generated
import SDKSynchronizer
import SwiftUI
import UIComponents

extension DaoHubView {
    var proposalScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if showsEmbeddedHeader {
                    backHeader(title: L10n.Nighthawk.DaoHub.proposal)
                        .padding(.top, NighthawkLayout.wallpaperWordmarkClearance)
                }
                if store.isLoading {
                    loadingView
                } else if let error = store.errorMessage {
                    messageView(error)
                } else if let detail = store.proposalDetail {
                    proposalBody(detail)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
    }

    func proposalHeading(_ detail: ProposalFull) -> some View {
        let proposal = detail.brief
        let recipient = DaoPayment(summaryLine: proposal.summaryLine).map {
            L10n.Nighthawk.DaoHub.toRecipient($0.recipientShort)
        }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                StarSignView(bulla: proposal.daoBullaB58)
                VStack(alignment: .leading, spacing: 4) {
                    Text(paymentTitle(proposal))
                        .font(.custom(FontFamily.PulpDisplay.medium.name, size: 26))
                        .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                    Text([proposal.daoName, recipient].compactMap { $0 }.joined(separator: " · "))
                        .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                }
            }
            if !detail.hasPlaintextData {
                Text(L10n.Nighthawk.DaoHub.noPaymentDetails)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
            }
        }
    }

    /// Where the proposal is on its way, and how the vote stands.
    func resultCard(_ proposal: ProposalBrief, _ phase: DaoProposalPhase) -> some View {
        let tally = proposal.tally
        let standing = DaoStanding(phase, tally)
        return card {
            VStack(alignment: .leading, spacing: 8) {
                ProposalPath(phase: phase, tally: tally)
                if standing != .none {
                    VoteDial(phase: phase, tally: tally, durationWindows: proposal.durationBlockwindows)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                Text(standing.isFinal ? standing.text : phase.title)
                    .font(.custom(FontFamily.PulpDisplay.medium.name, size: 18))
                    .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                if standing != .failed {
                    Text(standing == .passed ? L10n.Nighthawk.DaoHub.needsPayout : phase.detail)
                        .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                }
                if phase.isVoting {
                    Text(standing.text)
                        .caption(color: Asset.Colors.Nighthawk.textHeader.color)
                }
                if let tally, standing != .none { voteCounts(tally) }
                if let own = tally?.ownVoteText {
                    pill(own, color: Asset.Colors.Nighthawk.peach.color)
                }
            }
        }
    }

    func voteCounts(_ tally: ProposalTally) -> some View {
        HStack(alignment: .top, spacing: 12) {
            infoLine(L10n.Nighthawk.DaoHub.voteYesLabel, tally.yesDisplay)
                .frame(maxWidth: .infinity, alignment: .leading)
            infoLine(L10n.Nighthawk.DaoHub.voteNoLabel, tally.noDisplay)
                .frame(maxWidth: .infinity, alignment: .leading)
            infoLine(L10n.Nighthawk.DaoHub.votesNeeded, tally.quorumDisplay)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.top, 4)
    }

    /// Vote, pay out, or the reason why neither is offered.
    @ViewBuilder
    func proposalActions(_ dao: DaoBrief, _ detail: ProposalFull, _ phase: DaoProposalPhase) -> some View {
        let mayVote = dao.canVote && phase.isVoting && detail.brief.tally?.ownVote == nil
        if mayVote {
            VStack(alignment: .leading, spacing: 10) {
                buttonRow {
                    rowButton(L10n.Nighthawk.DaoHub.voteYes) { store.send(.voteTapped(yes: true)) }
                        .buttonStyle(.nighthawkPrimary())
                    rowButton(L10n.Nighthawk.DaoHub.voteNo) { store.send(.voteTapped(yes: false)) }
                        .buttonStyle(.nighthawkSecondary())
                }
                Text(L10n.Nighthawk.DaoHub.voteHint)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
            }
        }
        if dao.canPayOut(detail.brief, phase) {
            if phase == .ended {
                Button(L10n.Nighthawk.DaoHub.payOut) { store.send(.payOutTapped) }
                    .buttonStyle(.nighthawkPrimary(width: 220))
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Button(L10n.Nighthawk.DaoHub.payOutEarly) { store.send(.payOutTapped) }
                        .buttonStyle(.nighthawkSecondary(width: 220))
                    Text(L10n.Nighthawk.DaoHub.payOutEarlyHint)
                        .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                }
            }
        } else if dao.canExec && !detail.hasPlaintextData && phase != .paid {
            Text(L10n.Nighthawk.DaoHub.payOutNeedsDetails)
                .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
        } else if dao.canExec && phase.isVoting && !mayVote {
            Text(L10n.Nighthawk.DaoHub.payAfterPass)
                .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
        }
        if !dao.canVote && !dao.canExec && phase != .paid {
            Text(L10n.Nighthawk.DaoHub.followOnly)
                .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
        }
    }

    func proposalBody(_ detail: ProposalFull) -> some View {
        let proposal = detail.brief
        let phase = store.state.phase(of: proposal)
        return VStack(alignment: .leading, spacing: 20) {
            proposalHeading(detail)
            resultCard(proposal, phase)
            if let dao = store.selectedDao {
                proposalActions(dao, detail, phase)
            }

            DisclosureGroup(isExpanded: $showProposalDetails) {
                VStack(alignment: .leading, spacing: 10) {
                    copyLine(L10n.Nighthawk.DaoHub.proposalId, proposal.proposalBullaB58)
                    infoLine(
                        L10n.Nighthawk.DaoHub.votingTime,
                        DaoVotingClock.durationText(windows: proposal.durationBlockwindows)
                    )
                    if let height = proposal.mintHeight {
                        infoLine(L10n.Nighthawk.DaoHub.proposedAt, L10n.Nighthawk.DaoHub.block(height))
                    }
                    infoLine(L10n.Nighthawk.DaoHub.votingCloses, L10n.Nighthawk.DaoHub.block(DaoVotingClock.endHeight(proposal)))
                    if let height = proposal.execHeight {
                        infoLine(L10n.Nighthawk.DaoHub.paidAt, L10n.Nighthawk.DaoHub.block(height))
                    }
                    if let tx = detail.proposeTxHash {
                        copyLine(L10n.Nighthawk.DaoHub.proposeTx, tx)
                    }
                    if let tx = detail.execTxHash {
                        copyLine(L10n.Nighthawk.DaoHub.execTx, tx)
                    }
                }
                .padding(.top, 8)
            } label: {
                sectionTitle(L10n.Nighthawk.DaoHub.details)
            }
            .tint(Asset.Colors.Nighthawk.peach.color)
        }
    }
}
