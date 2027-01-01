//
//  ChatView.swift
//  stealth
//
//  DarkFi IRC chat view.
//  Displays channels, messages, and a compose bar.
//

import AVFoundation
import Combine
import ComposableArchitecture
import DarkfiCore
import Generated
import Models
import SubsonicClient
import SwiftUI
import UIComponents
import UIKit

struct ChatView: View {
    @Bindable var store: StoreOf<Chat>
    /// The chat tab is the open one. The view stays mounted under the other tabs.
    let isTabSelected: Bool
    /// A sheet from the home screen is over the chat.
    let isCovered: Bool
    @Environment(\.scenePhase) var scenePhase
    @State var showPeers = false
    @State var clearnetURL: String?
    @State var showPaySheet = false
    @State var confirmsPublicRequest = false
    @State var payAmount = ""
    @State var payMemo = ""
    @State var payAddress = ""
    @State var showContactInfo = false
    @State var confirmsShareClueKey = false
    @State var confirmsDeleteThread = false
    @State var permissionAlertMessage: String?
    @State var isPageVisible = false
    @State var listScroll = ChatListScroll()
    @ObservedObject var themes = NighthawkThemeController.shared
    @CurrentSketch var sketch
    @ObservedObject var mesh = NighthawkMeshController.shared
    @Environment(\.nighthawkWindowWidth) var windowWidth
    @Environment(\.dynamicTypeSize) var dynamicTypeSize

    var body: some View {
        VStack(spacing: 0) {
            inboxBar
                .padding(.top, chatWordmarkClearance)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("nighthawk.chat.inboxBar")
            callStatusBanner
            if store.callPhase == .active && store.callVideo {
                callVideoStrip
            }
            if let notice = store.fudNotice {
                Text(notice)
                    .font(.custom(FontFamily.PulpDisplay.regular.name, size: 13))
                    .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Asset.Colors.Nighthawk.navy.color)
                    .onTapGesture { store.send(.dismissFudNotice) }
            }
            if let feedback = store.walletFrameFeedback {
                Text(feedback)
                    .font(.custom(FontFamily.PulpDisplay.regular.name, size: 13))
                    .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Asset.Colors.Nighthawk.navy.color)
                    .onTapGesture { store.send(.dismissWalletFrameFeedback) }
            }

            if store.connectionState == .disconnected || store.connectionState == .error,
               store.messages.isEmpty && store.channelMessages.isEmpty {
                disconnectedView
            } else {
                offlineBar
                connectedView
            }
        }
        .alert(L10n.Nighthawk.Chat.clearnetAlertTitle, isPresented: Binding(
            get: { clearnetURL != nil },
            set: { if !$0 { clearnetURL = nil } }
        )) {
            Button(L10n.Nighthawk.Chat.clearnetOpenBrowser) {
                if let clearnetURL, let url = URL(string: clearnetURL) {
                    UIApplication.shared.open(url)
                }
                clearnetURL = nil
            }
            Button(L10n.Nighthawk.Chat.clearnetCopyLink) {
                if let clearnetURL {
                    UIPasteboard.general.setItems(
                        [[UIPasteboard.typeAutomatic: clearnetURL]],
                        options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(60)]
                    )
                }
                clearnetURL = nil
            }
            Button(L10n.General.cancel, role: .cancel) { clearnetURL = nil }
        } message: {
            Text(L10n.Nighthawk.Chat.clearnetAlertMessage)
        }
        .sheet(isPresented: $showPaySheet) {
            paySheet
        }
        .sheet(isPresented: $showContactInfo) {
            contactInfoSheet
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $store.scope(state: \.newDmConversation, action: \.newDmConversation)) { dmStore in
            NewDmConversationView(store: dmStore)
                .presentationDetents([.large])
        }
        .alert(L10n.Nighthawk.Chat.sharePubkeyTitle, isPresented: $store.showSharePubkeyWarning) {
            Button(L10n.Nighthawk.Chat.sharePubkeyCopy, action: { store.send(.sharePubkeyConfirmed) })
            Button(L10n.General.cancel, role: .cancel, action: { store.send(.sharePubkeyCancelled) })
        } message: {
            Text(L10n.Nighthawk.Chat.sharePubkeyMessage)
        }
        .alert(L10n.Nighthawk.Calls.permissionRequired, isPresented: Binding(
            get: { permissionAlertMessage != nil },
            set: { if !$0 { permissionAlertMessage = nil } }
        )) {
            Button(L10n.General.ok, role: .cancel) { permissionAlertMessage = nil }
        } message: {
            Text(permissionAlertMessage ?? "")
        }
        .onChange(of: store.callPhase) { _, next in
            switch next {
            case .incoming:
                NighthawkSounds.ring(video: store.callVideo)
            case .outgoing, .active, .ended, nil:
                NighthawkSounds.stopRing()
                if next != .outgoing {
                    ChatNotificationRouter.cancelCallAlert()
                }
            }
        }
        .onChange(of: store.callMediaLinked) { _, linked in
            if linked {
                NighthawkSounds.stopRing()
                ChatNotificationRouter.cancelCallAlert()
            }
        }
        .task(id: store.callPhase) {
            guard store.callPhase == .ended else { return }
            try? await Task.sleep(for: .milliseconds(1200))
            if !Task.isCancelled && store.callPhase == .ended {
                store.send(.dismissCallBannerTapped)
            }
        }
        // Chat starts right under the status bar, to leave the most room for messages.
        // Wallet, DEX, DAO and Settings keep the clearance.
        .onAppear {
            store.send(.onAppear)
            isPageVisible = true
        }
        .onDisappear { isPageVisible = false }
        .onChange(of: isPageVisible && isTabSelected) { reportThreadShown() }
        // Published on mesh link up/down; the current value arrives on subscribe.
        .onReceive(mesh.$peerCount) { store.send(.meshPeerCountChanged($0)) }
        .onReceive(Chat.restartNotifications(on: DispatchQueue.main)) { action in store.send(action) }
        .onChange(of: scenePhase) { _, newPhase in
            store.send(.scenePhaseChanged(newPhase))
            reportThreadShown()
        }
        .modifier(ChatContainerSafeAreaPadding())
        .applyNighthawkBackground()
    }
}

/// Keeps the chat column, including the channel bar, inside the safe width
/// when HomeView has not already applied the window safe area. iPhone Duo
/// parks 09:41 and the status icons on the trailing edge. GeometryReader on
/// this OS is already laid out in the safe area and still reports those
/// insets, so the column is framed to the reader size and clipped. A
/// horizontal ScrollView would otherwise ignore `safeAreaPadding` and draw
/// edge-to-edge.
private struct ChatContainerSafeAreaPadding: ViewModifier {
    @Environment(\.nighthawkContainerSafeAreaApplied) private var containerApplied

    func body(content: Content) -> some View {
        if containerApplied {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .clipped()
        } else {
            GeometryReader { proxy in
                content
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
                    .clipped()
            }
        }
    }
}

// MARK: - Connection status bar
extension ChatView {
    /// Theme-aware selection container & accent (magenta in Cyberpunk, slate in Stealth, neutral in Paper).
    var chatSelectionPink: Color { themes.theme.secondaryContainerColor }
    var chatSelectionPinkBright: Color { themes.theme.secondaryAccentColor }
    var chatSelectionOnPink: Color { themes.theme.onSecondaryContainerColor }

    /// The ground of a bar. In the two drawn themes the ground of the screen shows through.
    var chatBackdrop: Color {
        sketch == nil ? Asset.Colors.Nighthawk.darkNavy.color : .clear
    }

    func barColor(_ plain: Color) -> Color {
        sketch == nil ? plain : .clear
    }

    var privacyRouteLabel: String {
        switch store.connectionState {
        case .connectedViaNym: return L10n.Nighthawk.Chat.routeNym
        case .connectedViaTor: return L10n.Nighthawk.Chat.routeTor
        case .connectedDirect: return L10n.Nighthawk.Chat.routeDirect
        case .connecting, .startingDaemon, .waitingForDagSync: return L10n.Nighthawk.Chat.routeBootstrapping
        case .degraded: return L10n.Nighthawk.Chat.routeDegraded
        case .disconnected, .error: return L10n.Nighthawk.Chat.routeOffline
        }
    }

    var inboxBar: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                // Accessibility sizes give Channels and Direct the full header
                // width. Sharing a row with the four 44-pt actions truncates them.
                VStack(alignment: .leading, spacing: 8) {
                    inboxTabPills
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        inboxChromeActions
                    }
                }
            } else {
                HStack(spacing: 8) {
                    inboxTabPills
                    inboxChromeActions
                }
            }
        }
        .padding(.leading, sketch == nil ? 0 : 12)
        .padding(.trailing, 4)
        .background { barColor(Asset.Colors.Nighthawk.navy.color.opacity(0.55)).accessibilityHidden(true) }
        .sheet(isPresented: $showPeers) {
            connectionInfoSheet
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    private var inboxTabPills: some View {
        HStack(spacing: 8) {
            ForEach(Chat.State.ChatTab.allCases, id: \.self) { tab in
                Button(action: { store.send(.tabSelected(tab)) }) {
                    Text(tab.rawValue)
                        .font(.custom(
                            FontFamily.PulpDisplay.medium.name,
                            size: 14,
                            relativeTo: .subheadline
                        ))
                        .foregroundColor(store.selectedTab == tab ? chatSelectionOnPink : Asset.Colors.Nighthawk.parmaviolet.color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .allowsTightening(true)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 8)
                        .modify {
                            if let sketch {
                                $0
                                    .frame(minHeight: 36)
                                    .drawnChoice(sketch, isPicked: store.selectedTab == tab)
                                    .frame(minHeight: 48)
                            } else {
                                $0
                                    .frame(minHeight: 44)
                                    .padding(.vertical, 8)
                                    .background(store.selectedTab == tab ? chatSelectionPink : Color.clear)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(tab.rawValue)
                .accessibilityIdentifier("nighthawk.chat.tab.\(tab.rawValue)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var inboxChromeActions: some View {
        // Equal-pitch trailing actions.
        HStack(spacing: 0) {
            // "+" opens a small menu: share your public key, or start a DM.
            Menu {
                Button(action: { store.send(.sharePubkeyTapped) }) {
                    Label(L10n.Nighthawk.Chat.menuPublicKey, systemImage: "key.fill")
                }
                Button(action: { store.send(.newDmTapped) }) {
                    Label(L10n.Nighthawk.Chat.newDm, systemImage: "plus.bubble")
                }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(chatSelectionPinkBright)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(L10n.Nighthawk.Chat.newDm)
            chatChromeIconButton(
                systemName: "doc.text",
                label: L10n.Nighthawk.Chat.request
            ) {
                store.send(.requestMoneyTapped)
            }
            chatChromeIconButton(
                systemName: "info.circle",
                label: L10n.Nighthawk.Chat.peers
            ) {
                showPeers = true
            }
            chatChromeIconButton(
                systemName: "gearshape",
                label: L10n.Nighthawk.Chat.settings
            ) {
                store.send(.settingsTapped)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func chatChromeIconButton(
        systemName: String,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(chatSelectionPinkBright)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }

    var connectionInfoSheet: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.Nighthawk.Chat.activePrivacyRoute)
                    .font(.custom(FontFamily.PulpDisplay.medium.name, size: 16))
                    .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                Text(privacyRouteLabel)
                    .font(.custom(FontFamily.DejaVuSansMono.regular.name, size: 13))
                    .foregroundColor(Asset.Colors.Nighthawk.peach.color)
                connectionStatusBody
                Text(L10n.Nighthawk.SettingsTab.Advanced.Mesh.title)
                    .font(.custom(FontFamily.PulpDisplay.medium.name, size: 16))
                    .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                    .padding(.top, 8)
                Text(mesh.statusLine)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                    .lineLimit(4)
                Text(
                    store.chainTip > 0
                        ? L10n.Nighthawk.Chat.lightwalletdHeight(store.chainTip)
                        : L10n.Nighthawk.Chat.lightwalletdHeightUnavailable
                )
                    .font(.custom(FontFamily.PulpDisplay.regular.name, size: 13))
                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                if let lwdMessage = store.lightStatusMessage, !lwdMessage.isEmpty {
                    let isStale = lwdMessage.lowercased().contains("not reached darkfid")
                        || lwdMessage.lowercased().contains("stale")
                        || lwdMessage.lowercased().contains("unreachable")
                    Text(lwdMessage)
                        .font(.custom(FontFamily.PulpDisplay.regular.name, size: 12))
                        .foregroundColor(
                            isStale
                                ? StealthTheme.Colors.statusWarning
                                : Asset.Colors.Nighthawk.parmaviolet.color
                        )
                }
                if let snap = transportSnapshotSummary {
                    Text(L10n.Nighthawk.Chat.transportSummary(snap))
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                }
                Text(
                    store.selectedTab == .direct
                        ? L10n.Nighthawk.Chat.directE2eBadge
                        : L10n.Nighthawk.Chat.publicPlaintextBadge
                )
                    .font(.custom(FontFamily.PulpDisplay.regular.name, size: 13))
                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                Text(L10n.Nighthawk.Chat.outboundPeers)
                    .font(.custom(FontFamily.PulpDisplay.medium.name, size: 16))
                    .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                    .padding(.top, 8)
                ForEach(peerSlots, id: \.index) { slot in
                    HStack(spacing: 8) {
                        StatusDot(
                            color: slot.connected
                                ? StealthTheme.Colors.statusSuccess
                                : Asset.Colors.Nighthawk.parmaviolet.color.opacity(0.5),
                            size: 8
                        )
                        Text("\(slot.index)")
                            .font(.custom(FontFamily.PulpDisplay.regular.name, size: 12))
                            .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                        Text(slot.label)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(slot.connected ? Asset.Colors.Nighthawk.peach.color : Asset.Colors.Nighthawk.parmaviolet.color)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(chatBackdrop)
        .drawnGround()
    }

    var connectionStatusBody: some View {
        VStack(alignment: .leading, spacing: 6) {
            if store.embeddedNodeStatus != .notUsed {
                HStack(spacing: 8) {
                    statusDot(for: store.embeddedNodeStatus)
                    Text(L10n.Nighthawk.Chat.nodeStatus(store.embeddedNodeStatus.label))
                        .font(.custom(FontFamily.PulpDisplay.regular.name, size: 12))
                        .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            HStack(spacing: 8) {
                connectionDot
                Text(L10n.Nighthawk.Chat.ircStatus(store.connectionState.label))
                    .font(.custom(FontFamily.PulpDisplay.regular.name, size: 12))
                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 8)

                Text(store.nickname)
                    .font(.custom(FontFamily.PulpDisplay.bold.name, size: 12))
                    .foregroundColor(Asset.Colors.Nighthawk.peach.color)
                    .lineLimit(1)

                if !store.isNodeOff, store.connectionState == .error || store.connectionState == .disconnected {
                    Button(action: { store.send(.retryTapped) }) {
                        Text(L10n.Nighthawk.Chat.retry)
                            .font(.custom(FontFamily.PulpDisplay.medium.name, size: 12))
                            .foregroundColor(Asset.Colors.Nighthawk.peach.color)
                    }
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                }
            }

            Text("\(store.privacyNetwork.chatLabel) · \(store.connectionState.label)")
                .font(.custom(FontFamily.PulpDisplay.regular.name, size: 11))
                .foregroundColor(Asset.Colors.Nighthawk.textMuted.color)
                .lineLimit(1)
                .truncationMode(.tail)

            // Non-error hints (e.g. "Chat is offline. Wait for it to connect, then call.") show too, muted.
            if !dagStreamActive,
               let detail = store.diagnosticDetail?.trimmingCharacters(in: .whitespacesAndNewlines),
               !detail.isEmpty {
                Text(detail)
                    .font(.custom(FontFamily.PulpDisplay.regular.name, size: 11))
                    .foregroundColor(
                        store.connectionState == .error
                            ? StealthTheme.Colors.statusDanger
                            : Asset.Colors.Nighthawk.textMuted.color
                    )
                    .lineLimit(2)
                    .truncationMode(.tail)
            }
        }
    }

    private struct OutboundSlotPayload: Decodable {
        let slot: Int
        let url: String?
        let state: String
    }

    private struct TransportSnapshotPayload: Decodable {
        let kind: String
        let phase: String
        let mesh: Bool
        let sessionDirect: Bool
        let socksPort: UInt16?
    }

    var transportSnapshotSummary: String? {
        let raw = transportSnapshotJson()
        guard let data = raw.data(using: .utf8),
              let snap = try? JSONDecoder().decode(TransportSnapshotPayload.self, from: data) else {
            return nil
        }
        return Self.localizedTransportSnapshotSummary(
            kind: snap.kind,
            phase: snap.phase,
            socksPort: snap.socksPort,
            sessionDirect: snap.sessionDirect,
            mesh: snap.mesh
        )
    }

    static func localizedTransportSnapshotSummary(
        kind: String,
        phase: String,
        socksPort: UInt16?,
        sessionDirect: Bool,
        mesh: Bool
    ) -> String {
        let port = socksPort.map { " · :\($0)" } ?? ""
        let direct = sessionDirect ? " · \(L10n.Nighthawk.Chat.transportSessionDirect)" : ""
        let meshLabel = mesh ? " · \(L10n.Nighthawk.Chat.transportMesh)" : ""
        return "\(kind) (\(phase))\(port)\(direct)\(meshLabel)"
    }

    struct PeerSlot {
        let index: Int
        let label: String
        let connected: Bool
    }

    var peerSlots: [PeerSlot] {
        let raw = darkircOutboundSlots()
        if let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([OutboundSlotPayload].self, from: data),
           !decoded.isEmpty {
            return decoded.map { item in
                let label = item.url.map { "\(item.state) · \($0)" } ?? item.state
                return PeerSlot(index: item.slot, label: label, connected: item.state == "connected")
            }
        }
        return (0..<3).map { PeerSlot(index: $0, label: "unavailable", connected: false) }
    }

    /// Same show/hide rule as the wallet wave: starting, Nym/Tor handshake, peers,
    /// DAG catch-up. Hidden once connected or on a hard error (error text stays).
    var dagStreamActive: Bool {
        if store.connectionState == .error { return false }
        switch store.embeddedNodeStatus {
        case .failed:
            return false
        default:
            break
        }
        switch store.connectionState {
        case .startingDaemon, .connecting, .waitingForDagSync:
            return true
        default:
            break
        }
        switch store.embeddedNodeStatus {
        case .starting, .waitingForPeers, .syncingDag:
            return true
        default:
            return false
        }
    }

    var connectionDot: some View {
        StatusDot(color: connectionColor, size: 8)
    }

    var connectionColor: Color {
        switch store.connectionState {
        case .connectedDirect, .connectedViaTor, .connectedViaNym: return StealthTheme.Colors.statusSuccess
        case .connecting, .startingDaemon, .waitingForDagSync, .degraded: return StealthTheme.Colors.statusWarning
        case .disconnected, .error: return StealthTheme.Colors.statusDanger
        }
    }

    func statusDot(for status: Chat.State.EmbeddedNodeStatus) -> some View {
        StatusDot(color: embeddedNodeColor(for: status), size: 8)
    }

    func embeddedNodeColor(for status: Chat.State.EmbeddedNodeStatus) -> Color {
        switch status {
        case .ready: return StealthTheme.Colors.statusSuccess
        case .starting, .waitingForPeers, .syncingDag: return StealthTheme.Colors.statusWarning
        case .notUsed: return Asset.Colors.Nighthawk.parmaviolet.color
        case .failed: return StealthTheme.Colors.statusDanger
        }
    }
}

// MARK: - Disconnected State
extension ChatView {
    /// With messages on screen nothing else says that chat is off and new ones only wait.
    @ViewBuilder
    var offlineBar: some View {
        if store.connectionState == .disconnected || store.connectionState == .error {
            HStack(spacing: 8) {
                Text(store.connectionState.label)
                    .font(.custom(FontFamily.PulpDisplay.regular.name, size: 13))
                    .foregroundColor(StealthTheme.Colors.textMuted)
                Spacer()
                Button(store.isNodeOff ? L10n.Nighthawk.SettingsTab.ChatSettings.useEmbeddedTitle : L10n.Nighthawk.Chat.connect) {
                    store.send(store.isNodeOff ? .settingsTapped : .connectTapped)
                }
                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 13))
                .foregroundColor(StealthTheme.Colors.primary)
                .frame(minHeight: 44)
            }
            .padding(.horizontal, 16)
            .background(StealthTheme.Colors.surfaceVariant)
        }
    }

    var disconnectedView: some View {
        VStack(spacing: 24) {
            Spacer()

            if let sketch, !sketch.isPlain {
                EmptyChatArt(sketch)
                    .frame(maxWidth: 300)
                    .padding(.horizontal, 40)
            } else {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [
                                Asset.Colors.Nighthawk.peach.color,
                                Asset.Colors.Nighthawk.parmaviolet.color
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .padding(.bottom, 8)
            }

            Text(L10n.Nighthawk.Chat.title)
                .font(.custom(FontFamily.PulpDisplay.bold.name, size: 28))
                .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)

            Text(L10n.Nighthawk.Chat.subtitle)
                .multilineTextAlignment(.center)
                .font(.custom(FontFamily.PulpDisplay.regular.name, size: 14))
                .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                .padding(.horizontal, 40)

            Button(action: { store.send(store.isNodeOff ? .settingsTapped : .connectTapped) }) {
                Text(store.isNodeOff ? L10n.Nighthawk.SettingsTab.ChatSettings.useEmbeddedTitle : L10n.Nighthawk.Chat.connect)
                    .font(.custom(FontFamily.PulpDisplay.medium.name, size: 16))
            }
            .buttonStyle(.nighthawkPrimary(width: 200))

            if store.connectionState == .error || store.connectionState == .degraded {
                Text(L10n.Nighthawk.Chat.networkHint)
                    .font(.custom(FontFamily.PulpDisplay.regular.name, size: 12))
                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
            if let detail = store.diagnosticDetail, !detail.isEmpty {
                Text(detail)
                    .font(.custom(FontFamily.PulpDisplay.regular.name, size: 11))
                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            Spacer()
        }
    }
}

extension ChatView {
    /// The space above Channels / Direct. It comes from the wordmark of a wallpaper that Cyberpunk
    /// had, and the plain themes keep it.
    var chatWordmarkClearance: CGFloat {
        guard sketch == nil else { return 8 }
        #if canImport(UIKit)
        let window = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }
            .first
        guard let window else { return 8 }
        return NighthawkLayout.chatWordmarkClearance(
            windowSize: window.bounds.size,
            safeAreaTop: window.safeAreaInsets.top
        )
        #else
        return 8
        #endif
    }
}

extension Chat {
    /// Restart requests from Settings and network changes, delivered on the given scheduler.
    static func restartNotifications<S: Scheduler>(on scheduler: S) -> AnyPublisher<Action, Never> {
        NotificationCenter.default.publisher(for: DarkircDaemonManager.restartRequested)
            .receive(on: scheduler)
            .compactMap { notification -> Action? in
                guard let generation = notification.userInfo?[DarkircDaemonManager.stopGenerationKey] as? NSNumber else {
                    return nil
                }
                return Action.restartNotification(generation.uint64Value)
            }
            .eraseToAnyPublisher()
    }
}
