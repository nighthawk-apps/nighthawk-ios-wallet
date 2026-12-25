//
//  WelcomeView.swift
//  stealth
//
//  Created by Matthew Watt on 9/11/23.
//

import ComposableArchitecture
import Generated
import ImportWarning
import SwiftUI
import UIComponents

public struct WelcomeView: View {
    @Bindable var store: StoreOf<Welcome>
    @State private var currentPage: Int? = 0
    @CurrentSketch private var sketch

    public init(store: StoreOf<Welcome>) {
        self.store = store
    }

    public var body: some View {
        Group {
            if sketch == nil {
                plainContent
            } else {
                drawnContent
            }
        }
        .applyNighthawkBackground(.street)
        .nighthawkAlert(
            item: $store.scope(
                state: \.destination?.importSeedWarningAlert,
                action: \.destination.importSeedWarningAlert
            )
        ) { store in
            ImportWarningView(store: store)
        }
    }
}

private extension WelcomeView {
    /// A sheet low on the screen, so that the street shows above it.
    var drawnContent: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)

            VStack(spacing: 16) {
                onboardingCarousel

                terms

                actions(isCreating: store.isCreatingWallet) {
                    store.send(.createNewWalletTapped)
                } onRestore: {
                    store.send(.importExistingWalletTapped)
                }
            }
            .padding(.top, 20)
            .padding(.bottom, 24)
            .frame(maxWidth: 560)
            .nighthawkBox(
                12,
                fill: StealthTheme.Colors.backgroundStart,
                line: StealthTheme.Colors.border
            )
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    var plainContent: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                Spacer(minLength: 0)

                // Onboarding carousel
                onboardingCarousel

                Spacer(minLength: 0)

                // Reserve space so carousel gestures do not overlap the controls.
                Color.clear
                    .frame(height: Self.bottomControlsHeight)
                    .accessibilityHidden(true)
            }

            VStack(spacing: 0) {
                terms
                    .padding(.bottom, 16)

                actions(isCreating: store.isCreatingWallet) {
                    store.send(.createNewWalletTapped)
                } onRestore: {
                    store.send(.importExistingWalletTapped)
                }
            }
            .padding(.bottom, 64)
            .zIndex(1)
        }
    }
}

// MARK: - Onboarding Carousel
private extension WelcomeView {
    /// Approximate height of terms + action buttons so the carousel stays above them.
    static let bottomControlsHeight: CGFloat = 220

    struct OnboardingPage: Identifiable {
        let id: Int
        let icon: String // SF Symbol
        let title: String
        let description: String
    }

    static var onboardingPages: [OnboardingPage] {
        [
            OnboardingPage(
                id: 0,
                icon: "shield.lefthalf.filled",
                title: L10n.Nighthawk.Welcome.Carousel.title1,
                description: L10n.Nighthawk.Welcome.Carousel.body1
            ),
            OnboardingPage(
                id: 1,
                icon: "network",
                title: L10n.Nighthawk.Welcome.Carousel.title2,
                description: L10n.Nighthawk.Welcome.Carousel.body2
            ),
            OnboardingPage(
                id: 2,
                icon: "bubble.left.and.bubble.right.fill",
                title: L10n.Nighthawk.Welcome.Carousel.title3,
                description: L10n.Nighthawk.Welcome.Carousel.body3
            )
        ]
    }

    var onboardingCarousel: some View {
        VStack(spacing: 24) {
            // Page-style TabView installs a full-screen UIPageViewController gesture
            // layer that steals taps from the welcome buttons below it on device.
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 0) {
                    ForEach(Self.onboardingPages) { page in
                        carouselPage(page)
                            .containerRelativeFrame(.horizontal)
                            .id(page.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $currentPage)
            .frame(height: sketch == nil ? 240 : 190)
            .clipped()
            .contentShape(Rectangle())

            // Page indicators
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { index in
                    DrawnOrPlain { _ in
                        PageDot(isOpen: currentPage == index)
                    } plain: {
                        Circle()
                            .fill(
                                currentPage == index
                                    ? Asset.Colors.Nighthawk.peach.color
                                    : Asset.Colors.Nighthawk.textMuted.color
                            )
                            .frame(
                                width: currentPage == index ? 10 : 7,
                                height: currentPage == index ? 10 : 7
                            )
                            .animation(.easeInOut(duration: 0.2), value: currentPage)
                    }
                }
            }
        }
        .padding(.horizontal, 24)
    }

    func carouselPage(_ page: OnboardingPage) -> some View {
        VStack(spacing: 16) {
            // In the two drawn themes the street above takes the place of the icon.
            if sketch == nil {
                carouselIcon(page)
            }

            Text(page.title)
                .subtitle()
                .multilineTextAlignment(.center)

            Text(page.description)
                .paragraph()
                .lineSpacing(6)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
        }
    }

    func carouselIcon(_ page: OnboardingPage) -> some View {
        Image(systemName: page.icon)
            .font(.system(size: 48, weight: .light))
            .foregroundStyle(
                LinearGradient(
                    colors: [
                        Asset.Colors.Nighthawk.peach.color,
                        Asset.Colors.Nighthawk.peach.color.opacity(0.6)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(width: 72, height: 72)
            .background(
                Circle()
                    .fill(Asset.Colors.Nighthawk.textHeader.color.opacity(0.06))
                    .frame(width: 88, height: 88)
            )
            .padding(.bottom, 8)
    }
}

// MARK: - Subviews
private extension WelcomeView {
    var terms: some View {
        Text(L10n.Nighthawk.Welcome.terms1)
            .caption()
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
            .accessibilityIdentifier("nighthawk.welcome.terms")
    }

    func actions(
        isCreating: Bool,
        onCreate: @escaping () -> Void,
        onRestore: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 16) {
            Button(action: onCreate) {
                if isCreating {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text(L10n.Nighthawk.Sync.Message.unprepared)
                    }
                } else {
                    Text(L10n.Nighthawk.Welcome.create)
                }
            }
            .buttonStyle(.nighthawkPrimary(width: 210))
            .accessibilityIdentifier("nighthawk.welcome.create")

            Button(L10n.Nighthawk.Welcome.restore, action: onRestore)
                .buttonStyle(.nighthawkSecondary(width: 210))
                .accessibilityIdentifier("nighthawk.welcome.restore")
        }
        .disabled(isCreating)
    }
}
