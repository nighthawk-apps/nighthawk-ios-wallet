//
//  HomeView.swift
//  stealth
//
//  Created by Matthew Watt on 5/5/23.
//

import Addresses
import AlertToast
import ComposableArchitecture
import Generated
import Models
import Receive
import SendFlow
import SwiftUI
import UIComponents
import UIKit

public struct HomeView: View {
    @Bindable var store: StoreOf<Home>
    @Environment(\.scenePhase) private var scenePhase
    @State private var isKeyboardShown = false

    public var body: some View {
        GeometryReader { proxy in
            // Wide windows use the leading rail. A narrow window keeps the bottom tabs.
            let useRail = NighthawkLayout.showsNavigationRail(windowWidth: proxy.size.width)
            let safeArea = homeSafeAreaInsets(proxy)
            Group {
                if useRail {
                    HStack(spacing: 0) {
                        NighthawkTabBar(
                            selectedTab: store.selectedTab,
                            onSelect: { store.send(.tabSelected($0)) },
                            disableSend: store.synchronizerFailed,
                            placement: .leadingRail
                        )
                        .frame(width: NighthawkLayout.navigationRailWidth)
                        .frame(maxHeight: .infinity)

                        tabContent
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                            .clipped()
                    }
                } else {
                    tabContent
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .clipped()
                        .safeAreaInset(edge: .bottom, spacing: 0) {
                            // The keyboard covers the tabs; their space would stay empty above it.
                            if !isKeyboardShown {
                                NighthawkTabBar(
                                    selectedTab: store.selectedTab,
                                    onSelect: { store.send(.tabSelected($0)) },
                                    disableSend: store.synchronizerFailed,
                                    placement: .bottomBar
                                )
                                .ignoresSafeArea(.keyboard, edges: .bottom)
                            }
                        }
                }
            }
            // GeometryReader can propose the full window, including iPhone Duo's
            // trailing status chrome. Pad from the resolved insets. Clip the tab
            // content so a horizontal channel ScrollView cannot draw under 09:41
            // or the status icons. Leave the bottom tab bar outside that clip so
            // its chrome can fill the home-indicator safe area.
            .padding(.top, safeArea.top)
            .padding(.leading, safeArea.leading)
            .padding(.trailing, safeArea.trailing)
            .environment(\.nighthawkWindowWidth, proxy.size.width)
            .environment(\.nighthawkContainerSafeAreaApplied, true)
        }
        .environment(\.nighthawkSuppressNestedBackground, true)
        .background {
            NighthawkScreenBackdrop(store.selectedTab == .wallet ? .faintStreet : .bare)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
        .onAppear {
            store.send(.onAppear)
            openPendingChatThread()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                openPendingChatThread()
                if store.selectedTab == .wallet {
                    store.send(.wallet(.refreshPreferences))
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            isKeyboardShown = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            isKeyboardShown = false
        }
        .onReceive(NotificationCenter.default.publisher(for: ChatNotificationRouter.pendingContactCardNotification)) { _ in
            openPendingChatThread()
        }
        .onReceive(NotificationCenter.default.publisher(for: ChatNotificationRouter.pendingCallActionNotification)) { _ in
            handlePendingCallAction()
        }
        .toast(
            unwrapping: $store.toast,
            case: \.expectingFunds,
            alert: {
                AlertToast.nighthawkBanner(
                    type: .regular,
                    title: L10n.Nighthawk.HomeScreen.expectingFunds(
                        store.walletInfo.expectingAmount.decimalString(),
                        store.tokenName
                    )
                )
            }
        )
        .alert(
            $store.scope(
                state: \.alert,
                action: \.alert
            )
        )
        .sheet(
            item: $store.scope(
                state: \.destination?.addresses,
                action: \.destination.addresses
            )
        ) { store in
            AddressesView(store: store)
                .nighthawkFormSheet()
        }
        .sheet(
            item: $store.scope(
                state: \.transfer.destination?.send,
                action: \.transfer.destination.send
            )
        ) { store in
            SendFlowView(store: store)
                .nighthawkFormSheet()
        }
        .sheet(
            item: $store.scope(
                state: \.transfer.destination?.receive,
                action: \.transfer.destination.receive
            )
        ) { store in
            ReceiveView(store: store)
                .interactiveDismissDisabled(store.isGenerating)
                .nighthawkFormSheet()
        }
        .sheet(
            item: $store.scope(
                state: \.transfer.destination?.request,
                action: \.transfer.destination.request
            )
        ) { store in
            RequestMoneyView(store: store)
                .nighthawkFormSheet()
        }
    }

    public init(store: StoreOf<Home>) {
        self.store = store
    }

    /// Pad only the part of the reader that still sits under the status chrome.
    /// GeometryReader on this OS is often already laid out inside the safe area
    /// and still reports those insets, so applying them again shrinks the column
    /// twice. iPhone Duo reports a zero top inset while 09:41 sits on the
    /// trailing edge, so the trailing overlap is measured from the window too.
    private func homeSafeAreaInsets(_ proxy: GeometryProxy) -> EdgeInsets {
        NighthawkSafeAreaOverlap.remaining(proxy)
    }

    private func openPendingChatThread() {
        handlePendingCallAction()
        if let card = ChatNotificationRouter.takePendingContactCard() {
            store.send(.tabSelected(.chat))
            store.send(.chat(.openContactCard(card)))
            return
        }
        guard let thread = ChatNotificationRouter.takePending() else { return }
        store.send(.tabSelected(.chat))
        store.send(.chat(.openNotifiedThread(thread)))
    }

    func handlePendingCallAction() {
        guard let pending = ChatNotificationRouter.takePendingCallAction() else { return }
        let action = ChatNotificationRouter.resolvedPendingCallAction(pending.action)
        switch action {
        case .answer:
            store.send(.tabSelected(.chat))
            if let peer = pending.peer, !peer.isEmpty {
                store.send(.chat(.openNotifiedThread(peer)))
            } else {
                store.send(.chat(.openCallThreadTapped))
            }
            // Queues until the offer is absorbed when the app was cold/suspended.
            store.send(.chat(.answerCallFromNotification(peer: pending.peer)))
        case .decline:
            store.send(.chat(.declineCallTapped))
            store.send(.chat(.dismissCallBannerTapped))
        case .open:
            store.send(.tabSelected(.chat))
            if let peer = pending.peer, !peer.isEmpty {
                store.send(.chat(.openNotifiedThread(peer)))
            } else {
                store.send(.chat(.openCallThreadTapped))
            }
        }
    }
}

// MARK: - Tab content
private extension HomeView {
    @ViewBuilder
    var tabContent: some View {
        ZStack {
            // Keep ChatView mounted across tab switches so scroll/UI state and
            // connection lifecycle do not churn on every tab change.
            ChatView(
                store: store.scope(
                    state: \.chat,
                    action: \.chat
                ),
                isTabSelected: store.selectedTab == .chat,
                isCovered: store.destination != nil || store.transfer.destination != nil
            )
            .opacity(store.selectedTab == .chat ? 1 : 0)
            .allowsHitTesting(store.selectedTab == .chat)
            .accessibilityHidden(store.selectedTab != .chat)

            switch store.selectedTab {
            case .chat:
                EmptyView()

            case .wallet:
                WalletView(
                    store: store.scope(
                        state: \.wallet,
                        action: \.wallet
                    )
                )
                .overlay(alignment: .top) {
                    if store.walletInfo.synchronizerStatusSnapshot.syncStatus.isSyncing {
                        IndeterminateProgress()
                            .allowsHitTesting(false)
                    }
                }

            case .dex:
                DexComingSoonView()

            case .daoHub:
                DaoHubView(
                    store: store.scope(
                        state: \.daoHub,
                        action: \.daoHub
                    )
                )

            case .settings:
                NighthawkSettingsView(
                    store: store.scope(
                        state: \.settings,
                        action: \.settings
                    )
                )
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if store.selectedTab != .chat,
               let phase = store.chat.callPhase,
               let peer = store.chat.callPeer,
               !peer.isEmpty {
                offChatCallBanner(phase: phase, peer: peer)
            }
        }
    }

    @ViewBuilder
    func offChatCallBanner(phase: Chat.State.CallPhase, peer: String) -> some View {
        let statusLabel: String = {
            switch phase {
            case .incoming:
                return store.chat.callVideo ? L10n.Nighthawk.Calls.incomingVideo : L10n.Nighthawk.Calls.incomingAudio
            case .outgoing:
                return store.chat.callPeerRinging ? L10n.Nighthawk.Calls.ringing : L10n.Nighthawk.Calls.calling
            case .active:
                return L10n.Nighthawk.Calls.inCall
            case .ended:
                return L10n.Nighthawk.Calls.ended
            }
        }()
        HStack(spacing: 10) {
            Image(systemName: store.chat.callVideo ? "video.fill" : "phone.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(StealthTheme.Colors.primary)
            VStack(alignment: .leading, spacing: 2) {
                Text(peer)
                    .font(.custom(FontFamily.PulpDisplay.bold.name, size: 13))
                    .foregroundColor(StealthTheme.Colors.textHeader)
                    .lineLimit(1)
                Text(statusLabel)
                    .font(.custom(FontFamily.PulpDisplay.medium.name, size: 11))
                    .foregroundColor(StealthTheme.Colors.primary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            switch phase {
            case .incoming:
                Button(L10n.Nighthawk.Calls.answer) {
                    store.send(.tabSelected(.chat))
                    store.send(.chat(.openCallThreadTapped))
                    store.send(.chat(.answerCallTapped))
                }
                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 12))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .nighthawkPill(fill: StealthTheme.Colors.primary)
                .foregroundColor(StealthTheme.Colors.onPrimary)

                Button(L10n.Nighthawk.Calls.decline) {
                    store.send(.chat(.declineCallTapped))
                    store.send(.chat(.dismissCallBannerTapped))
                }
                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 12))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .nighthawkPill(line: StealthTheme.Colors.statusDanger.opacity(0.65))
                .foregroundColor(StealthTheme.Colors.statusDanger)

            case .outgoing, .active:
                Button(L10n.Nighthawk.Calls.end) {
                    store.send(.chat(.endCallTapped))
                    store.send(.chat(.dismissCallBannerTapped))
                }
                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 12))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .nighthawkPill(fill: StealthTheme.Colors.statusDanger)
                .foregroundColor(StealthTheme.Colors.onDanger)

            case .ended:
                Button(L10n.Nighthawk.Calls.dismiss) {
                    store.send(.chat(.dismissCallBannerTapped))
                }
                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 12))
                .foregroundColor(StealthTheme.Colors.primary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(StealthTheme.Colors.surfaceVariant)
        .overlay(
            Rectangle()
                .fill(StealthTheme.Colors.border)
                .frame(height: 1)
                .drawnRule(),
            alignment: .bottom
        )
        .contentShape(Rectangle())
        .onTapGesture {
            store.send(.tabSelected(.chat))
            store.send(.chat(.openCallThreadTapped))
        }
    }
}
