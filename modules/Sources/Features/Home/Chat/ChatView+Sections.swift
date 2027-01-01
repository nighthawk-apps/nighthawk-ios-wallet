//
//  ChatView+Sections.swift
//  Home
//
//  Connected channels, DM contacts, message list, compose bar, and pay sheet for ChatView.
//

import AVFoundation
import ComposableArchitecture
import CoreImage
import DarkfiCore
import Generated
import Models
import SubsonicClient
import SwiftUI
import UIComponents
import UIKit
import WalletStorage

// MARK: - Connected State & Channels
extension ChatView {
    var connectedView: some View {
        let sideBySide = NighthawkLayout.showsSideBySideChat(windowWidth: windowWidth)
        return VStack(spacing: 0) {
            switch store.selectedTab {
            case .channels:
                if sideBySide {
                    HStack(spacing: 0) {
                        channelColumn
                            .frame(width: 280)
                        Rectangle()
                            .fill(Asset.Colors.Nighthawk.steelBorder.color)
                            .frame(width: 1)
                            .drawnRule(axis: .vertical)
                        channelThread
                    }
                } else {
                    channelThread
                }
            case .direct:
                if sideBySide {
                    HStack(spacing: 0) {
                        dmContactsList
                            .frame(width: 320)
                        Rectangle()
                            .fill(Asset.Colors.Nighthawk.steelBorder.color)
                            .frame(width: 1)
                            .drawnRule(axis: .vertical)
                        if store.selectedDmContact != nil {
                            VStack(spacing: 0) {
                                dmConversationHeader
                                messagesList
                                composeBar
                            }
                        } else {
                            Text(L10n.Nighthawk.Chat.noDmContactsTitle)
                                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 16))
                                .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                } else if store.selectedDmContact != nil {
                    VStack(spacing: 0) {
                        dmConversationHeader
                        messagesList
                        composeBar
                    }
                } else {
                    dmContactsList
                }
            }
        }
    }

    var channelColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(store.channels) { channel in
                    channelPill(channel)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .onTapGesture {
                            store.send(.channelSelected(channel))
                        }
                }
            }
            .padding(12)
        }
        .background(barColor(Asset.Colors.Nighthawk.navy.color.opacity(0.8)))
        .accessibilityIdentifier("nighthawk.chat.channelColumn")
    }

    var channelThread: some View {
        VStack(spacing: 0) {
            if !NighthawkLayout.showsSideBySideChat(windowWidth: windowWidth) {
                channelBar
            }
            Text(L10n.Nighthawk.Chat.publicPlaintextBadge)
                .font(.custom(FontFamily.PulpDisplay.regular.name, size: 11))
                .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color.opacity(0.8))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.bottom, 4)
            messagesList
            composeBar
        }
    }

    var channelBar: some View {
        // A SwiftUI horizontal ScrollView ignores the safe column and lays its
        // UIScrollView out at the full window width, under iPhone Duo's trailing
        // status chrome. Host the pills in a UIScrollView that keeps the width
        // SwiftUI proposes, which is already the safe column.
        ClippedHorizontalScrollView {
            HStack(spacing: 12) {
                ForEach(store.channels) { channel in
                    channelPill(channel)
                        .fixedSize(horizontal: true, vertical: false)
                        .onTapGesture {
                            store.send(.channelSelected(channel))
                        }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .frame(height: channelBarHeight)
        .frame(maxWidth: .infinity)
        .background { barColor(Asset.Colors.Nighthawk.navy.color.opacity(0.8)).accessibilityHidden(true) }
        .clipped()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("nighthawk.chat.channelBar")
    }

    /// Channel pills grow with Dynamic Type. Keep the bar tall enough for the
    /// padded pill instead of clipping the names at accessibility sizes.
    private var channelBarHeight: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? 96 : 60
    }

    func channelPill(_ channel: Chat.State.Channel) -> some View {
        let isSelected = store.selectedChannel == channel
        return HStack(spacing: 4) {
            Text(channel.name)
                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 14))
                .foregroundColor(isSelected ? chatSelectionOnPink : Asset.Colors.Nighthawk.parmaviolet.color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .truncationMode(.tail)
                .accessibilityIdentifier("nighthawk.chat.channel.\(channel.id)")

            if channel.unreadCount > 0 {
                Text("\(channel.unreadCount)")
                    .font(.custom(FontFamily.PulpDisplay.bold.name, size: 11))
                    .foregroundColor(StealthTheme.Colors.onPrimary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .nighthawkPill(fill: chatSelectionPinkBright)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(minHeight: 36)
        .modify {
            if let sketch {
                $0.drawnChoice(sketch, isPicked: isSelected)
            } else {
                $0.background(
                    RoundedRectangle(cornerRadius: 20)
                        .fill(isSelected ? chatSelectionPink : Color.clear)
                        .overlay(
                            RoundedRectangle(cornerRadius: 20)
                                .stroke(
                                    isSelected ? chatSelectionPinkBright.opacity(0.55) : Asset.Colors.Nighthawk.parmaviolet.color.opacity(0.3),
                                    lineWidth: 1
                                )
                        )
                )
            }
        }
    }
}

/// Horizontal scroller whose UIKit view keeps the width SwiftUI proposes.
/// SwiftUI's own horizontal `ScrollView` expands to the window and ignores the
/// safe column, which parks channel pills under the Duo status chrome.
private struct ClippedHorizontalScrollView<Content: View>: UIViewRepresentable {
    var content: Content
    @Environment(\.layoutDirection) private var layoutDirection

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> UIScrollView {
        let scrollView = ChannelBarScrollView()
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.alwaysBounceHorizontal = true
        scrollView.clipsToBounds = true
        scrollView.backgroundColor = .clear
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.setContentHuggingPriority(.defaultLow, for: .horizontal)
        scrollView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        applyLayoutDirection(to: scrollView, host: nil)

        let host = UIHostingController(rootView: AnyView(hostedContent))
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        host.safeAreaRegions = []
        host.sizingOptions = .intrinsicContentSize
        applyLayoutDirection(to: scrollView, host: host)
        scrollView.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            host.view.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor),
        ])
        context.coordinator.host = host
        return scrollView
    }

    func updateUIView(_ scrollView: UIScrollView, context: Context) {
        context.coordinator.host?.rootView = AnyView(hostedContent)
        scrollView.clipsToBounds = true
        applyLayoutDirection(to: scrollView, host: context.coordinator.host)
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView: UIScrollView,
        context: Context
    ) -> CGSize? {
        let width = proposal.width ?? uiView.bounds.width
        let height = proposal.height ?? uiView.bounds.height
        guard width > 0, height > 0 else { return nil }
        return CGSize(width: width, height: height)
    }

    /// Nested hosting controllers do not inherit the parent SwiftUI direction.
    private var hostedContent: some View {
        content.environment(\.layoutDirection, layoutDirection)
    }

    /// UIKit scroll views start at the physical left edge. In RTL that is the
    /// trailing end, so pin semantic direction and rest at the leading edge.
    private func applyLayoutDirection(
        to scrollView: UIScrollView,
        host: UIHostingController<AnyView>?
    ) {
        let isRTL = layoutDirection == .rightToLeft
        let attribute: UISemanticContentAttribute = isRTL ? .forceRightToLeft : .forceLeftToRight
        scrollView.semanticContentAttribute = attribute
        host?.view.semanticContentAttribute = attribute
        (scrollView as? ChannelBarScrollView)?.applyLayoutDirection(isRTL: isRTL)
    }

    final class Coordinator {
        var host: UIHostingController<AnyView>?
    }
}

/// Hosts the channel pills and, in RTL, opens on the leading (rightmost) edge.
private final class ChannelBarScrollView: UIScrollView {
    private var startsAtLeadingRTLEdge = false
    private var lastAppliedMaxOffset: CGFloat = 0
    private var didApplyLTRStartingOffset = false
    private var didApplyRTLStartingOffset = false

    func applyLayoutDirection(isRTL: Bool) {
        if startsAtLeadingRTLEdge != isRTL {
            startsAtLeadingRTLEdge = isRTL
            lastAppliedMaxOffset = 0
            didApplyLTRStartingOffset = false
            didApplyRTLStartingOffset = false
            if !isRTL {
                contentOffset = CGPoint(x: 0, y: contentOffset.y)
            }
        }
        applyStartingOffsetIfNeeded()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        applyStartingOffsetIfNeeded()
    }

    private func applyStartingOffsetIfNeeded() {
        guard bounds.width > 1, contentSize.width > 1 else { return }
        let maxOffsetX = max(0, contentSize.width - bounds.width)
        if startsAtLeadingRTLEdge {
            // Wait until the pills overflow so a later RTL layout can still
            // open on the leading edge after channels arrive. Keep the start
            // pinned while content size settles, unless the user has scrolled.
            guard maxOffsetX > 0.5 else { return }
            if !didApplyRTLStartingOffset {
                contentOffset = CGPoint(x: maxOffsetX, y: contentOffset.y)
                lastAppliedMaxOffset = maxOffsetX
                didApplyRTLStartingOffset = true
                return
            }
            // Physical left (offset 0) is the RTL trailing end. Re-pin only
            // while the user is still resting at the leading start.
            let stillAtLeadingStart = abs(contentOffset.x - lastAppliedMaxOffset) < 1.5
            guard stillAtLeadingStart else { return }
            if abs(contentOffset.x - maxOffsetX) > 0.5 {
                contentOffset = CGPoint(x: maxOffsetX, y: contentOffset.y)
            }
            lastAppliedMaxOffset = maxOffsetX
        } else if !didApplyLTRStartingOffset {
            if abs(contentOffset.x) > 0.5 {
                contentOffset = CGPoint(x: 0, y: contentOffset.y)
            }
            didApplyLTRStartingOffset = true
        }
    }
}
