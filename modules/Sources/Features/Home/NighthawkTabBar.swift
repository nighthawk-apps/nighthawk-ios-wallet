//
//  NighthawkTabBar.swift
//  stealth
//
//  Created by Matthew Watt on 5/5/23.
//

import Generated
import SwiftUI
import UIComponents

private enum Constants {
    static let barHeight: CGFloat = 54
}

enum NighthawkTabPlacement {
    /// Phone / folded width — icons along the bottom.
    case bottomBar
    /// Wide window — icons in a leading rail.
    case leadingRail
}

struct NighthawkTabBar: View {
    let selectedTab: Home.State.Tab
    let onSelect: (Home.State.Tab) -> Void
    let disableSend: Bool
    var placement: NighthawkTabPlacement = .bottomBar
    @CurrentSketch private var sketch

    init(
        selectedTab: Home.State.Tab,
        onSelect: @escaping (Home.State.Tab) -> Void,
        disableSend: Bool,
        placement: NighthawkTabPlacement = .bottomBar
    ) {
        self.selectedTab = selectedTab
        self.onSelect = onSelect
        self.disableSend = disableSend
        self.placement = placement
        UITabBar.appearance().isHidden = true
    }

    var body: some View {
        Group {
            switch placement {
            case .bottomBar:
                bottomBar
            case .leadingRail:
                leadingRail
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("nighthawk.home.tabbar")
    }

    private var bottomBar: some View {
        HStack(spacing: 0) {
            tabButtons
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: Constants.barHeight)
        .background { chromeBackground.ignoresSafeArea(edges: [.bottom, .horizontal]) }
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }

    private var leadingRail: some View {
        // Pad outside the chrome, so the ground of the screen shows above it.
        VStack(spacing: 4) {
            tabButtons
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background { chromeBackground }
        .padding(.top, NighthawkLayout.wallpaperWordmarkClearance)
    }

    @ViewBuilder
    private var tabButtons: some View {
        tabButton(
            title: L10n.Nighthawk.HomeScreen.chat,
            image: hasDrawnIcons
                ? Asset.Assets.Icons.Sketch.chat.image
                : Image(systemName: "bubble.left.and.bubble.right"),
            tab: .chat
        )
        tabButton(
            title: L10n.Nighthawk.HomeScreen.wallet,
            image: Asset.Assets.Icons.Nighthawk.wallet.image,
            tab: .wallet
        )
        tabButton(
            title: L10n.Nighthawk.HomeScreen.dex,
            image: Asset.Assets.Icons.Nighthawk.transfer.image,
            tab: .dex
        )
        tabButton(
            title: L10n.Nighthawk.DaoHub.title,
            // SF Symbol "person.3" — DAO Hub metaphor (open Apple SF Symbols).
            image: hasDrawnIcons ? Asset.Assets.Icons.Sketch.dao.image : Image(systemName: "person.3"),
            tab: .daoHub
        )
        tabButton(
            title: L10n.Nighthawk.HomeScreen.settings,
            image: Asset.Assets.Icons.Nighthawk.settings.image,
            tab: .settings
        )
    }

    private var hasDrawnIcons: Bool { sketch?.isPlain == false }

    @ViewBuilder
    private var chromeBackground: some View {
        if sketch == nil {
            Asset.Colors.Nighthawk.navy.color
        } else {
            // The same ground as the screen, with one line between them. Pages scroll under the bottom
            // bar, so it is solid. Nothing goes under the rail, so the street shows through it.
            (placement == .bottomBar ? StealthTheme.Colors.backgroundStart : Color.clear)
                .overlay(alignment: placement == .bottomBar ? .top : .trailing) {
                    Color.clear
                        .frame(
                            width: placement == .leadingRail ? 1 : nil,
                            height: placement == .bottomBar ? 1 : nil
                        )
                        .drawnRule(axis: placement == .bottomBar ? .horizontal : .vertical)
                }
        }
    }

    private func tabButton(
        title: String,
        image: Image,
        tab: Home.State.Tab,
        isDisabled: Bool = false
    ) -> some View {
        TabBarItem(
            title: title,
            image: image,
            isSelected: selectedTab == tab,
            placement: placement
        )
        .frame(maxWidth: .infinity)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(title)
        .opacity(isDisabled ? 0.3 : 1.0)
        .onTapGesture {
            guard !isDisabled else { return }
            onSelect(tab)
        }
        .accessibilityIdentifier("nighthawk.home.tab.\(tab)")
        .accessibilityAddTraits(selectedTab == tab ? .isSelected : [])
    }
}

private struct TabBarItem: View {
    let title: String
    let image: Image
    let isSelected: Bool
    let placement: NighthawkTabPlacement
    private let unselectedColor = Asset.Colors.Nighthawk.textHeader.color

    var body: some View {
        VStack {
            image
                .resizable()
                .renderingMode(.template)
                .scaledToFit()
                .foregroundColor(
                    isSelected
                        ? Asset.Colors.Nighthawk.peach.color
                        : unselectedColor
                )
                .frame(width: 24, height: 24)
            Text(title)
                .font(.custom(
                    FontFamily.DejaVuSansMono.regular.name,
                    size: 12,
                    relativeTo: .caption2
                ))
                .foregroundColor(
                    isSelected
                        ? Asset.Colors.Nighthawk.peach.color
                        : unselectedColor
                )
                .lineLimit(1)
                .minimumScaleFactor(0.35)
                .allowsTightening(true)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("nighthawk.home.tabLabel.\(title)")
        }
        .padding(.horizontal, 3)
        .padding(.top, placement == .bottomBar ? 8 : 10)
        .padding(.bottom, placement == .bottomBar ? 4 : 8)
        // Fill the rail cell before drawing the marker. Overlaying the
        // content stack pins the line to the icon, so a short label (DEX)
        // sits further right than a wide one (Settings).
        .frame(maxWidth: .infinity)
        .clipped()
        .overlay(alignment: placement == .bottomBar ? .top : .leading) {
            DrawnOrPlain { sketch in
                // A short, thick stroke in the middle of the edge.
                if isSelected {
                    SketchMark(sketch, axis: placement == .bottomBar ? .horizontal : .vertical)
                        .padding(placement == .bottomBar ? .horizontal : .vertical, 14)
                }
            } plain: {
                Rectangle()
                    .fill(
                        isSelected
                            ? Asset.Colors.Nighthawk.peach.color
                            : .clear
                    )
            }
                .frame(
                    width: placement == .leadingRail ? 4 : nil,
                    height: placement == .bottomBar ? 4 : nil
                )
                .frame(
                    maxWidth: placement == .bottomBar ? .infinity : nil,
                    maxHeight: placement == .leadingRail ? .infinity : nil
                )
                .allowsHitTesting(false)
        }
    }
}

extension NighthawkTabBar {
    static var height: CGFloat { Constants.barHeight }
}
