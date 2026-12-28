//
//  SplashView.swift
//
//
//  Created by Matthew Watt on 9/11/23.
//

import ComposableArchitecture
import DarkfiCore
import Generated
import Models
import SwiftUI
import UIComponents

public struct SplashView: View {
    @Bindable var store: StoreOf<Splash>

    @Environment(\.scenePhase) var scenePhase
    @CurrentSketch private var sketch

    public var body: some View {
        VStack {
            Spacer(minLength: NighthawkLayout.wallpaperWordmarkClearance)

            if store.requiresPinEntry {
                pinUnlockCard
                    .padding(.horizontal, 24)
            } else if store.hasAttemptedAuthentication && !store.authenticated {
                Button(
                    L10n.Nighthawk.Splash.retry,
                    action: { store.send(.retryTapped) }
                )
                .buttonStyle(.nighthawkPrimary())
                .padding(.top, 8)
            }

            if store.waitingForNym {
                NymSplashProgressView(
                    startedAt: store.nymStartedAt ?? Date(),
                    failed: store.nymFailed,
                    allowContinueWithoutNym: !store.disableDirectConnection,
                    onRetry: { store.send(.retryNym) },
                    onContinue: { store.send(.continueWithoutNym) }
                )
                .modify {
                    if sketch == nil {
                        $0
                    } else {
                        // A ground of its own, because the street runs behind it.
                        $0
                            .padding(16)
                            .nighthawkBox(
                                12,
                                fill: StealthTheme.Colors.backgroundStart,
                                line: StealthTheme.Colors.border
                            )
                    }
                }
                .padding(.top, 16)
                .padding(.horizontal, 24)
            }

            // Centered, except over the street: there the content sits low, so that the drawing shows.
            if sketch == nil {
                Spacer(minLength: NighthawkLayout.wallpaperWordmarkClearance)
            } else {
                Color.clear.frame(height: 32)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: scenePhase) {
            store.send(.scenePhaseChanged(scenePhase))
        }
        .onAppear {
            store.send(.onAppear)
        }
        .onDisappear {
            store.send(.onDisappear)
        }
        .applyNighthawkBackground(.street)
        .alert(
            $store.scope(
                state: \.alert,
                action: \.alert
            )
        )
    }

    private var pinUnlockCard: some View {
        VStack(spacing: 14) {
            Text(L10n.Nighthawk.Splash.enterAppPin)
                .subtitleMedium(color: Asset.Colors.Nighthawk.textHeader.color)

            HStack(spacing: 12) {
                ForEach(0..<SecurityPinStore.pinLength, id: \.self) { idx in
                    PinDot(isFilled: idx < store.pinInput.count)
                }
            }

            SecureField(
                L10n.Nighthawk.Splash.sixDigitPin,
                text: Binding(
                    get: { store.pinInput },
                    set: { store.send(.pinInputChanged($0)) }
                )
            )
            .keyboardType(.numberPad)
            .textContentType(.oneTimeCode)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .nighthawkBox(
                8,
                fill: Asset.Colors.Nighthawk.navy.color,
                line: Asset.Colors.Nighthawk.steelBorder.color
            )
            .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)

            if let error = store.pinError {
                Text(error)
                    .caption(color: StealthTheme.Colors.statusDanger)
            }

            Button(L10n.Nighthawk.Splash.unlock) {
                store.send(.submitPinTapped)
            }
            .buttonStyle(.nighthawkPrimary())
            .disabled(store.pinInput.count != SecurityPinStore.pinLength)
        }
        .padding(20)
        .nighthawkBox(
            12,
            fill: sketch == nil
                ? Asset.Colors.Nighthawk.navy.color.opacity(0.8)
                : StealthTheme.Colors.backgroundStart,
            line: Asset.Colors.Nighthawk.steelBorder.color
        )
        .frame(maxWidth: sketch == nil ? .infinity : 480)
    }

    public init(store: StoreOf<Splash>) {
        self.store = store
    }
}

private struct NymSplashProgressView: View {
    let startedAt: Date
    let failed: Bool
    let allowContinueWithoutNym: Bool
    let onRetry: () -> Void
    let onContinue: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            if failed {
                Text(L10n.Nighthawk.Splash.nymFailed)
                    .paragraph(color: StealthTheme.Colors.statusDanger)
                    .multilineTextAlignment(.center)
                Button(L10n.Nighthawk.Splash.retry, action: onRetry)
                    .buttonStyle(.nighthawkPrimary())
                continueWithoutNym
            } else {
                TimelineView(.periodic(from: startedAt, by: 0.5)) { context in
                    connecting(elapsed: context.date.timeIntervalSince(startedAt))
                }
            }
        }
    }

    private func connecting(elapsed: TimeInterval) -> some View {
        VStack(spacing: 12) {
            NighthawkProgressBar(value: NymSplashEstimate.fraction(elapsed: elapsed, ready: false))
            Text(L10n.Nighthawk.Splash.nymConnecting(Int(elapsed)))
                .paragraph(color: Asset.Colors.Nighthawk.textHeader.color)
                .multilineTextAlignment(.center)
            if elapsed >= 20 {
                Text(L10n.Nighthawk.Splash.nymStatus(DarkfiFfiSafe.nymStatus()))
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                    .multilineTextAlignment(.center)
                Text(L10n.Nighthawk.Splash.nymSlow)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                    .multilineTextAlignment(.center)
                continueWithoutNym
            }
        }
    }

    @ViewBuilder
    private var continueWithoutNym: some View {
        if allowContinueWithoutNym {
            Button(L10n.Nighthawk.Splash.continueWithoutNym, action: onContinue)
                .buttonStyle(.nighthawkSecondary())
            Text(L10n.Nighthawk.Splash.nymSessionHint)
                .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                .multilineTextAlignment(.center)
        }
    }
}

private enum NymSplashEstimate {
    static func fraction(elapsed: TimeInterval, ready: Bool) -> Double {
        if ready { return 1 }
        return 0.95 * (1 - exp(-max(elapsed, 0) / 8))
    }
}
