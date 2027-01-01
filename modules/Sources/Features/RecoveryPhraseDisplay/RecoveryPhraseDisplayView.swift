//
//  NHRecoveryPhraseDisplayView.swift
//  stealth
//
//  Created by Matthew Watt on 3/24/23.
//

import ComposableArchitecture
import ExportSeed
import Generated
import Models
import PDFKit
import SwiftUI
import UIComponents

public struct RecoveryPhraseDisplayView: View {
    @Bindable var store: StoreOf<RecoveryPhraseDisplay>
    @State private var isCaptured = false

    public init(store: StoreOf<RecoveryPhraseDisplay>) {
        self.store = store
    }

    public var body: some View {
        ZStack {
            VStack(spacing: 0) {
                ScrollView(showsIndicators: true) {
                    VStack(spacing: 0) {
                        let groups = store.phrase.toGroups(groupSizeOverride: 3)

                        instructions

                        if isCaptured {
                            // When screen is being captured/recorded, hide the seed
                            Text(L10n.Nighthawk.RecoveryPhraseDisplay.screenCaptured)
                                .caption(color: Asset.Colors.Nighthawk.peach.color)
                                .multilineTextAlignment(.center)
                                .padding(.top, 25)
                                .padding(.horizontal, 16)
                        } else if store.phraseIsMissing {
                            Text(L10n.Nighthawk.RecoveryPhraseDisplay.notReadable)
                                .caption(color: StealthTheme.Colors.statusDanger)
                                .multilineTextAlignment(.center)
                                .padding(.top, 25)
                                .padding(.horizontal, 16)
                        } else {
                            SeedView(groups: groups, birthday: store.birthday)
                                .padding(.top, 25)
                        }

                        if store.flow == .onboarding, !store.verificationWords.isEmpty {
                            backupQuizSection
                                .padding(.top, 20)
                        }
                    }
                }
                .padding(.horizontal, 25)
                .padding(.top, 22)

                confirmationBar
                    .padding(.horizontal, 25)
                    .padding(.top, 12)
                    .padding(.bottom, 16)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .nighthawkReadableColumn()
        .onAppear {
            isCaptured = UIScreen.main.isCaptured
            store.send(.onAppear)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIScreen.capturedDidChangeNotification)) { _ in
            isCaptured = UIScreen.main.isCaptured
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.userDidTakeScreenshotNotification)) { _ in
            // Screenshot already taken — we can't prevent it, but we can
            // hide the seed going forward so repeated screenshots fail.
            isCaptured = true
            // Re-show after a short delay so the user can continue
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                isCaptured = UIScreen.main.isCaptured
            }
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .overlay {
            if store.isFinishingBackup {
                ZStack {
                    Color.black.opacity(0.55)
                        .ignoresSafeArea()
                    VStack(spacing: 14) {
                        ProgressView()
                            .tint(Asset.Colors.Nighthawk.peach.color)
                        Text(L10n.Nighthawk.RecoveryPhraseDisplay.openingWallet)
                            .caption(color: Asset.Colors.Nighthawk.textHeader.color)
                        Text(L10n.Nighthawk.RecoveryPhraseDisplay.firstLaunchSlow)
                            .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                    }
                    .padding(24)
                }
            }
        }
        .applyNighthawkBackground()
        .nighthawkAlert(
            item: $store.scope(
                state: \.destination?.exportSeedAlert,
                action: \.destination.exportSeedAlert
            )
        ) { store in
            ExportSeedView(store: store)
        }
    }
}

// MARK: - Subviews
private extension RecoveryPhraseDisplayView {
    @ViewBuilder
    var instructions: some View {
        Text(L10n.Nighthawk.RecoveryPhraseDisplay.title)
            .paragraphMedium(color: Asset.Colors.Nighthawk.parmaviolet.color)
            .frame(maxWidth: .infinity, alignment: .leading)

        Text(L10n.Nighthawk.RecoveryPhraseDisplay.instructions1)
            .caption(color: Asset.Colors.Nighthawk.textHeader.color)
            .lineSpacing(6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 11)

        Text(L10n.Nighthawk.RecoveryPhraseDisplay.instructions2)
            .caption(color: Asset.Colors.Nighthawk.textHeader.color)
            .lineSpacing(6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 11)
    }

    var backupQuizSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.Nighthawk.RecoveryPhraseDisplay.quizTitle)
                .paragraphMedium(color: Asset.Colors.Nighthawk.peach.color)

            Text(L10n.Nighthawk.RecoveryPhraseDisplay.quizSubtitle)
                .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)

            ForEach(Array(store.verificationWords.enumerated()), id: \.element.id) { slot, word in
                HStack(spacing: 10) {
                    Text("#\(word.index)")
                        .font(.custom(FontFamily.IbmPlexMono.regular.name, size: 14))
                        .foregroundColor(Asset.Colors.Nighthawk.peach.color)
                        .frame(width: 34, alignment: .leading)

                    NighthawkTextField(
                        placeholder: L10n.Nighthawk.RecoveryPhraseDisplay.wordPlaceholder(word.index),
                        text: Binding(
                            get: { store.verificationWords[slot].enteredWord },
                            set: { store.send(.verificationWordChanged(index: word.index, value: $0)) }
                        ),
                        isValid: validationState(for: word)
                    )
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                    Image(systemName: word.isMatched ? "checkmark.circle.fill" : "circle")
                        .foregroundColor(
                            word.isMatched
                                ? StealthTheme.Colors.statusSuccess
                                : Asset.Colors.Nighthawk.textMuted.color
                        )
                        .frame(width: 22)
                }
            }
        }
        .padding(14)
        .nighthawkBox(
            10,
            style: .continuous,
            fill: Asset.Colors.Nighthawk.navy.color.opacity(0.65),
            line: store.isQuizPassed
                ? StealthTheme.Colors.statusSuccess.opacity(0.6)
                : Asset.Colors.Nighthawk.steelBorder.color
        )
    }

    func validationState(for word: RecoveryPhraseDisplay.VerificationWord) -> NighthawkTextFieldValidationState {
        let trimmed = word.enteredWord.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || word.isMatched {
            return .valid
        }
        return .invalid(error: L10n.Nighthawk.RecoveryPhraseDisplay.wordMismatch(word.index))
    }

    @ViewBuilder
    var backupContinueHint: some View {
        if !store.isConfirmSeedPhraseWrittenChecked {
            Text(L10n.Nighthawk.RecoveryPhraseDisplay.confirmSavedHint)
                .caption(color: Asset.Colors.Nighthawk.peach.color)
                .multilineTextAlignment(.center)
        } else if !store.verificationWords.isEmpty && !store.isQuizPassed {
            Text(L10n.Nighthawk.RecoveryPhraseDisplay.quizSubtitle)
                .caption(color: Asset.Colors.Nighthawk.peach.color)
                .multilineTextAlignment(.center)
        }
    }

    func confirmPhrase(isChecked: Binding<Bool>) -> some View {
        CheckBox(isChecked: isChecked) {
            Text(L10n.Nighthawk.RecoveryPhraseDisplay.confirmPhraseWrittenDownCheckBox)
                .caption()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("nighthawk.recoveryPhrase.confirmSaved")
    }

    @ViewBuilder
    var confirmationBar: some View {
        VStack(spacing: 12) {
            if store.flow == .onboarding {
                confirmPhrase(isChecked: $store.isConfirmSeedPhraseWrittenChecked)
            }
            actions
        }
        .frame(maxWidth: .infinity)
    }

    @MainActor
    var actions: some View {
        Group {
            if store.flow == .settings {
                Button(L10n.Nighthawk.RecoveryPhraseDisplay.exportAsPdf) {
                    store.send(.exportAsPdfPressed, animation: .easeInOut)
                }
                .buttonStyle(.nighthawkPrimary(width: 218))
                .accessibilityIdentifier("nighthawk.recoveryPhrase.exportPdf")
            } else {
                if !store.canContinueOnboarding && !store.isFinishingBackup {
                    backupContinueHint
                        .padding(.bottom, 8)
                }
                Button(L10n.Nighthawk.RecoveryPhraseDisplay.continue) {
                    store.send(.continuePressed)
                }
                .buttonStyle(.nighthawkPrimary(width: 152))
                .disabled(!store.canContinueOnboarding || store.isFinishingBackup)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("nighthawk.recoveryPhrase.continue")
            }
        }
        .frame(maxWidth: .infinity)
    }
}
