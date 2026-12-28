//
//  DaoTxFlowView.swift
//  Home
//
//  Screens for DaoTxFlow, built from the same parts as the send flow.
//

import ComposableArchitecture
import Generated
import Models
import Pasteboard
import SwiftUI
import UIComponents
import Utils

public struct DaoTxFlowView: View {
    @Bindable var store: StoreOf<DaoTxFlow>
    @Dependency(\.pasteboard) var pasteboard

    public init(store: StoreOf<DaoTxFlow>) {
        self.store = store
    }

    public var body: some View {
        Group {
            switch store.step {
            case .sending:
                sendingScreen
            case .success:
                successScreen
            case .failed:
                failedScreen
            default:
                inputScreen
            }
        }
        .onAppear { store.send(.onAppear) }
        .interactiveDismissDisabled(store.step == .sending)
        .applyNighthawkBackground()
    }
}

// MARK: - Input steps

private extension DaoTxFlowView {
    var isFirstStep: Bool {
        DaoTxFlow.State.steps(for: store.kind).first == store.step
    }

    var inputScreen: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    NighthawkHeading(title: stepTitle, subtitle: stepSubtitle, compact: true)
                        .frame(maxWidth: .infinity)
                    switch store.step {
                    case .amount: amountStep
                    case .recipient: recipientStep
                    case .duration: durationStep
                    case .details: detailsStep
                    case .rules: rulesStep
                    default: reviewStep
                    }
                }
                .padding(.horizontal, 25)
                .padding(.bottom, 24)
            }
            primaryButton
                .padding(.horizontal, 25)
                .padding(.bottom, 28)
        }
        .showNighthawkBackButton(type: isFirstStep ? .close : .back) {
            store.send(.backTapped)
        }
    }

    @ViewBuilder
    var primaryButton: some View {
        if store.step == .review {
            Button(confirmTitle) { store.send(.confirmTapped) }
                .buttonStyle(.nighthawkPrimary())
        } else {
            Button(L10n.Nighthawk.DaoHub.continue) { store.send(.continueTapped) }
                .buttonStyle(.nighthawkPrimary())
                .disabled(!store.canContinue)
        }
    }

    var amountStep: some View {
        VStack(spacing: 16) {
            if store.tokens.count > 1 {
                tokenMenu
            }
            NighthawkTransactionAmountTextField(
                text: $store.amountInput.animation(),
                tokenName: store.selectedToken?.label ?? store.selectedTokenLabel
            )
            .frame(maxWidth: .infinity)
            Text(amountHint)
                .caption(color: store.amountExceedsAvailable
                    ? StealthTheme.Colors.statusDanger
                    : Asset.Colors.Nighthawk.parmaviolet.color)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
        .padding(.top, 12)
    }

    var amountHint: String {
        let label = store.selectedToken?.label ?? store.selectedTokenLabel
        switch store.kind {
        case .fund:
            if store.amountExceedsAvailable { return L10n.Nighthawk.DaoHub.moreThanYouHave }
            guard let available = store.selectedToken?.available else { return L10n.Nighthawk.DaoHub.fundHint }
            return L10n.Nighthawk.DaoHub.youHave(available, label)
        default:
            guard let available = store.selectedToken?.available else {
                return L10n.Nighthawk.DaoHub.treasuryHoldsNone(label)
            }
            return L10n.Nighthawk.DaoHub.treasuryHolds(available, label)
        }
    }

    var tokenMenu: some View {
        Menu {
            ForEach(store.tokens) { token in
                Button {
                    store.send(.tokenSelected(token.label))
                } label: {
                    if token.label == store.selectedTokenLabel {
                        Label(token.label, systemImage: "checkmark")
                    } else {
                        Text(token.available.map { "\(token.label)  ·  \($0)" } ?? token.label)
                    }
                }
            }
        } label: {
            HStack(spacing: 8) {
                Text(L10n.Nighthawk.DaoHub.token)
                    .font(.custom(FontFamily.PulpDisplay.regular.name, size: 14))
                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                Text(store.selectedTokenLabel)
                    .font(.custom(FontFamily.PulpDisplay.bold.name, size: 14))
                    .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                Image(systemName: "chevron.down")
                    .font(.system(size: 12))
                    .foregroundColor(Asset.Colors.Nighthawk.peach.color)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .nighthawkBox(8, fill: Asset.Colors.Nighthawk.navy.color.opacity(0.5), drawnLine: Asset.Colors.Nighthawk.steelBorder.color)
        }
        .frame(maxWidth: .infinity)
    }

    var recipientStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            NighthawkTextField(
                placeholder: L10n.Nighthawk.DaoHub.recipientPlaceholder,
                text: $store.recipient,
                isValid: recipientValidation
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            Button(L10n.Nighthawk.DaoHub.paste) { store.send(.pasteRecipientTapped) }
                .buttonStyle(.nighthawkSecondary(width: 160))
            Text(L10n.Nighthawk.DaoHub.recipientHint)
                .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
        }
        .padding(.top, 12)
    }

    var recipientValidation: NighthawkTextFieldValidationState {
        let typed = store.recipient.trimmingCharacters(in: .whitespacesAndNewlines)
        if typed.isEmpty || store.isRecipientValid { return .valid }
        return .invalid(error: L10n.Nighthawk.DaoHub.recipientInvalid)
    }

    var durationStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(DaoVotingClock.presets, id: \.self) { windows in
                choiceRow(
                    title: DaoVotingClock.durationText(windows: windows),
                    detail: DaoVotingClock.closesText(tip: store.chainTip, windows: windows),
                    selected: store.durationWindows == windows
                ) {
                    store.send(.durationSelected(windows))
                }
            }
            Stepper(
                value: Binding(
                    get: { store.durationWindows },
                    set: { store.send(.durationSelected($0)) }
                ),
                in: 1...540
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.Nighthawk.DaoHub.customDuration(DaoVotingClock.durationText(windows: store.durationWindows)))
                        .paragraph(color: Asset.Colors.Nighthawk.textHeader.color)
                    if let closes = DaoVotingClock.closesText(tip: store.chainTip, windows: store.durationWindows) {
                        Text(closes)
                            .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                    }
                }
            }
            .padding(.top, 4)
            Text(L10n.Nighthawk.DaoHub.durationHint)
                .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
        }
        .padding(.top, 8)
    }

    var detailsStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            fieldLabel(L10n.Nighthawk.DaoHub.name)
            NighthawkTextField(placeholder: L10n.Nighthawk.DaoHub.namePlaceholder, text: $store.name)
            fieldLabel(L10n.Nighthawk.DaoHub.governanceToken)
            if !store.knownTokens.isEmpty {
                ForEach(store.knownTokens) { token in
                    choiceRow(
                        title: token.label,
                        selected: store.governanceToken == token.tokenArg
                    ) {
                        store.send(.knownTokenSelected(token.tokenArg ?? ""))
                    }
                }
            }
            NighthawkTextField(placeholder: L10n.Nighthawk.DaoHub.tokenIdPlaceholder, text: $store.governanceToken)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Text(L10n.Nighthawk.DaoHub.governanceTokenHint)
                .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
        }
        .padding(.top, 8)
    }

    var rulesStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            ruleField(
                L10n.Nighthawk.DaoHub.yesShare,
                hint: L10n.Nighthawk.DaoHub.yesShareHint,
                text: $store.yesSharePercent
            )
            ruleField(
                L10n.Nighthawk.DaoHub.votesNeeded,
                hint: L10n.Nighthawk.DaoHub.votesNeededHint,
                text: $store.quorum
            )
            ruleField(
                L10n.Nighthawk.DaoHub.proposerMinimum,
                hint: L10n.Nighthawk.DaoHub.proposerMinimumHint,
                text: $store.proposerMinimum
            )
            ruleField(
                L10n.Nighthawk.DaoHub.earlyQuorum,
                hint: L10n.Nighthawk.DaoHub.earlyQuorumHint,
                text: $store.earlyQuorum
            )
        }
        .padding(.top, 8)
    }

    func ruleField(_ title: String, hint: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            fieldLabel(title)
            NighthawkTextField(placeholder: title, text: text)
                .keyboardType(.decimalPad)
            Text(hint)
                .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
        }
    }

    func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(.custom(FontFamily.PulpDisplay.medium.name, size: 14))
            .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
    }

    func choiceRow(title: String, detail: String? = nil, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .paragraph(color: Asset.Colors.Nighthawk.textHeader.color)
                    if let detail {
                        Text(detail)
                            .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                    }
                }
                Spacer()
                DrawnOrPlain { _ in
                    RadioMark(isPicked: selected)
                } plain: {
                    Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                        .foregroundColor(selected ? Asset.Colors.Nighthawk.peach.color : Asset.Colors.Nighthawk.textMuted.color)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .nighthawkBox(8, line: selected ? Asset.Colors.Nighthawk.peach.color : Asset.Colors.Nighthawk.steelBorder.color)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Review

private extension DaoTxFlowView {
    var reviewStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(reviewHeadline)
                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 28))
                .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            TransactionDetailsTable(lineItems: reviewLines)
            ForEach(reviewNotes, id: \.self) { note in
                Text(note)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
            }
        }
    }

    var amountLabel: String {
        "\(store.amount ?? store.amountInput) \(store.selectedToken?.label ?? store.selectedTokenLabel)"
    }

    var paymentTitle: String {
        store.proposal?.title(tokens: store.tokenNames) ?? L10n.Nighthawk.DaoHub.onePayment
    }

    var reviewHeadline: String {
        switch store.kind {
        case .propose, .fund: return amountLabel
        case let .vote(yes): return yes ? L10n.Nighthawk.DaoHub.voteYes : L10n.Nighthawk.DaoHub.voteNo
        case .exec: return paymentTitle
        case .create: return store.name.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    var daoName: String { store.dao?.name ?? "" }

    var feeLine: TransactionLineItem {
        TransactionLineItem(name: L10n.Nighthawk.DaoHub.networkFee, value: L10n.Nighthawk.DaoHub.networkFeeValue)
    }

    /// Creating a DAO returns its name; the mint transaction id is not exposed.
    var resultLabel: String {
        switch store.kind {
        case .propose: return L10n.Nighthawk.DaoHub.proposalId
        case .create: return L10n.Nighthawk.DaoHub.resultDao
        case .fund, .vote, .exec: return L10n.Nighthawk.DaoHub.transaction
        }
    }

    var reviewLines: [TransactionLineItem] {
        switch store.kind {
        case .propose:
            var lines = [
                TransactionLineItem(name: L10n.Nighthawk.DaoHub.dao, value: daoName),
                TransactionLineItem(name: L10n.Nighthawk.DaoHub.payTo, value: store.recipient),
                TransactionLineItem(
                    name: L10n.Nighthawk.DaoHub.votingTime,
                    value: [
                        DaoVotingClock.durationText(windows: store.durationWindows),
                        DaoVotingClock.closesText(tip: store.chainTip, windows: store.durationWindows)
                    ]
                    .compactMap { $0 }
                    .joined(separator: " · ")
                )
            ]
            if let dao = store.dao {
                lines.append(TransactionLineItem(name: L10n.Nighthawk.DaoHub.passesWhen, value: dao.rulesSummary))
            }
            return lines + [feeLine]
        case .fund:
            return [
                TransactionLineItem(name: L10n.Nighthawk.DaoHub.to, value: L10n.Nighthawk.DaoHub.treasuryOf(daoName)),
                feeLine
            ]
        case .vote:
            var lines = [
                TransactionLineItem(name: L10n.Nighthawk.DaoHub.proposal, value: paymentTitle)
            ]
            if let payment = store.payment {
                lines.append(TransactionLineItem(name: L10n.Nighthawk.DaoHub.payTo, value: payment.recipientShort))
            }
            lines.append(TransactionLineItem(name: L10n.Nighthawk.DaoHub.dao, value: daoName))
            if let phase = store.phase {
                lines.append(TransactionLineItem(name: L10n.Nighthawk.DaoHub.voting, value: phase.detail))
            }
            if let dao = store.dao {
                lines.append(TransactionLineItem(
                    name: L10n.Nighthawk.DaoHub.voteWeightTitle,
                    value: L10n.Nighthawk.DaoHub.voteWeightValue(store.tokenNames.label(dao.govTokenId))
                ))
            }
            return lines + [feeLine]
        case .exec:
            var lines: [TransactionLineItem] = []
            if let payment = store.payment {
                lines.append(TransactionLineItem(name: L10n.Nighthawk.DaoHub.payTo, value: payment.recipientShort))
            }
            lines.append(TransactionLineItem(name: L10n.Nighthawk.DaoHub.from, value: L10n.Nighthawk.DaoHub.treasuryOf(daoName)))
            if let phase = store.phase {
                lines.append(TransactionLineItem(name: L10n.Nighthawk.DaoHub.voting, value: phase.detail))
            }
            return lines + [feeLine]
        case .create:
            return [
                TransactionLineItem(
                    name: L10n.Nighthawk.DaoHub.governanceToken,
                    value: store.tokenNames.label(store.governanceToken)
                ),
                TransactionLineItem(name: L10n.Nighthawk.DaoHub.yesShare, value: "\(store.yesSharePercent)%"),
                TransactionLineItem(name: L10n.Nighthawk.DaoHub.votesNeeded, value: store.quorumValue ?? ""),
                TransactionLineItem(name: L10n.Nighthawk.DaoHub.proposerMinimum, value: store.proposerValue ?? ""),
                TransactionLineItem(name: L10n.Nighthawk.DaoHub.earlyQuorum, value: store.earlyValue ?? ""),
                feeLine
            ]
        }
    }

    var reviewNotes: [String] {
        switch store.kind {
        case .propose:
            return [L10n.Nighthawk.DaoHub.proposeNote]
        case .fund:
            return [L10n.Nighthawk.DaoHub.fundNote]
        case .vote:
            return [L10n.Nighthawk.DaoHub.voteNote]
        case .exec:
            return [store.phase?.isVoting == true ? L10n.Nighthawk.DaoHub.execEarlyNote : L10n.Nighthawk.DaoHub.execNote]
        case .create:
            return [L10n.Nighthawk.DaoHub.createNote]
        }
    }
}

// MARK: - Sending and result

private extension DaoTxFlowView {
    var sendingScreen: some View {
        VStack(spacing: 24) {
            NighthawkHeading(title: sendingTitle)
                .padding(.top, 40)
            DrawnOrPlain { sketch in
                PaymentArt(sketch, phase: .sending)
                    .frame(maxWidth: 420)
                    .padding(.horizontal, 20)
            } plain: {
                LottieAnimation(isPlaying: true, filename: "lottie_sending", animationType: .circularLoop)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .padding(.horizontal, 20)
            }
            Text(L10n.Nighthawk.DaoHub.provingHint)
                .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    var successScreen: some View {
        VStack(spacing: 20) {
            NighthawkHeading(title: successTitle)
                .padding(.top, 40)
            DrawnOrPlain { sketch in
                PaymentArt(sketch, phase: .sent)
                    .frame(width: 240)
            } plain: {
                LottieAnimation(isPlaying: true, filename: "lottie_send_success", animationType: .playOnce)
                    .frame(width: 200, height: 200)
            }
            Text(successBody)
                .paragraph(color: Asset.Colors.Nighthawk.textHeader.color)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            if let id = store.resultId, !id.isEmpty {
                VStack(spacing: 8) {
                    Text(resultLabel)
                        .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                    Text(id)
                        .font(.custom(FontFamily.IbmPlexMono.regular.name, size: 12))
                        .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .multilineTextAlignment(.center)
                    Button(L10n.Nighthawk.DaoHub.copy) { pasteboard.setString(id.redacted) }
                        .buttonStyle(.nighthawkLink())
                }
                .padding(.horizontal, 32)
            }
            Spacer()
            Button(L10n.Nighthawk.DaoHub.done) { store.send(.doneTapped) }
                .buttonStyle(.nighthawkPrimary())
                .padding(.bottom, 28)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    var failedScreen: some View {
        VStack(spacing: 20) {
            NighthawkHeading(title: L10n.Nighthawk.DaoHub.failedTitle)
                .padding(.top, 40)
            DrawnOrPlain { sketch in
                PaymentArt(sketch, phase: .failed)
                    .frame(width: 240)
            } plain: {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 44))
                    .foregroundColor(StealthTheme.Colors.statusDanger)
            }
            Text(store.errorMessage ?? "")
                .paragraph(color: Asset.Colors.Nighthawk.textHeader.color)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            if !store.mayStillLand {
                Text(L10n.Nighthawk.DaoHub.failedHint)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
            Spacer()
            VStack(spacing: 16) {
                if !store.mayStillLand {
                    Button(L10n.Nighthawk.DaoHub.tryAgain) { store.send(.retryTapped) }
                        .buttonStyle(.nighthawkPrimary())
                }
                Button(L10n.Nighthawk.DaoHub.close) { store.send(.doneTapped) }
                    .buttonStyle(.nighthawkSecondary())
            }
            .padding(.bottom, 28)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Copy

private extension DaoTxFlowView {
    var flowTitle: String {
        switch store.kind {
        case .propose: return L10n.Nighthawk.DaoHub.proposePayment
        case .fund: return L10n.Nighthawk.DaoHub.addFunds
        case let .vote(yes): return yes ? L10n.Nighthawk.DaoHub.voteYes : L10n.Nighthawk.DaoHub.voteNo
        case .exec: return L10n.Nighthawk.DaoHub.payOut
        case .create: return L10n.Nighthawk.DaoHub.startDao
        }
    }

    var stepTitle: String {
        switch store.step {
        case .amount: return store.kind == .fund ? L10n.Nighthawk.DaoHub.howMuchToAdd : L10n.Nighthawk.DaoHub.howMuchToPay
        case .recipient: return L10n.Nighthawk.DaoHub.whoGetsPaid
        case .duration: return L10n.Nighthawk.DaoHub.howLongToVote
        case .details: return L10n.Nighthawk.DaoHub.nameAndToken
        case .rules: return L10n.Nighthawk.DaoHub.votingRules
        default: return L10n.Nighthawk.DaoHub.review
        }
    }

    var stepSubtitle: String {
        switch store.kind {
        case .create: return flowTitle
        default: return daoName.isEmpty ? flowTitle : "\(flowTitle) · \(daoName)"
        }
    }

    var confirmTitle: String {
        switch store.kind {
        case .propose: return L10n.Nighthawk.DaoHub.confirmPropose
        case .fund: return L10n.Nighthawk.DaoHub.addFunds
        case let .vote(yes): return yes ? L10n.Nighthawk.DaoHub.voteYes : L10n.Nighthawk.DaoHub.voteNo
        case .exec: return L10n.Nighthawk.DaoHub.payOut
        case .create: return L10n.Nighthawk.DaoHub.createDao
        }
    }

    var sendingTitle: String {
        switch store.kind {
        case .propose: return L10n.Nighthawk.DaoHub.sendingPropose
        case .fund: return L10n.Nighthawk.DaoHub.sendingFund
        case .vote: return L10n.Nighthawk.DaoHub.sendingVote
        case .exec: return L10n.Nighthawk.DaoHub.sendingExec
        case .create: return L10n.Nighthawk.DaoHub.sendingCreate
        }
    }

    var successTitle: String {
        switch store.kind {
        case .propose: return L10n.Nighthawk.DaoHub.successPropose
        case .fund: return L10n.Nighthawk.DaoHub.successFund
        case .vote: return L10n.Nighthawk.DaoHub.successVote
        case .exec: return L10n.Nighthawk.DaoHub.successExec
        case .create: return L10n.Nighthawk.DaoHub.successCreate
        }
    }

    var successBody: String {
        switch store.kind {
        case .propose: return L10n.Nighthawk.DaoHub.successProposeBody
        case .fund: return L10n.Nighthawk.DaoHub.successFundBody
        case .vote: return L10n.Nighthawk.DaoHub.successVoteBody
        case .exec: return L10n.Nighthawk.DaoHub.successExecBody
        case .create: return L10n.Nighthawk.DaoHub.successCreateBody
        }
    }
}
