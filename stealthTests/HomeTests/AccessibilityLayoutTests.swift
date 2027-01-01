//
//  AccessibilityLayoutTests.swift
//  stealthTests
//
//  Dynamic Type, duplicate sync copy, tab-bar RTL, channel-bar RTL, and wallet hit targets.
//

import ComposableArchitecture
import Generated
import SwiftUI
import UIComponents
import UIKit
import WalletStorage
import XCTest
@testable import Home

@MainActor
final class AccessibilityLayoutTests: XCTestCase {
    override func invokeTest() {
        withDependencies {
            HomeTestSupport.configureDependencies(&$0)
        } operation: {
            super.invokeTest()
        }
    }

    func testEmptyChannelSyncIndicator_HidesRepeatedStatusWhileDagSyncs() {
        XCTAssertFalse(
            ChatSyncIndicator.showsEmptyListStatus(messagesAreEmpty: true, dagSyncing: true)
        )
        XCTAssertTrue(
            ChatSyncIndicator.showsEmptyListStatus(messagesAreEmpty: true, dagSyncing: false)
        )
        XCTAssertFalse(
            ChatSyncIndicator.showsEmptyListStatus(messagesAreEmpty: false, dagSyncing: true)
        )
    }

    func testEmptyChannel_ShowsOneSyncingCaption() {
        var chat = Chat.State()
        chat.connectionState = .waitingForDagSync
        chat.embeddedNodeStatus = .syncingDag
        chat.dagSyncProgress = DarkircPhaseLabels.pollStatus(phase: "syncing_dag", elapsedSeconds: 42)
        chat.messages = []
        chat.channelMessages = [:]

        let store = Store(initialState: chat) { Chat() }
        let host = HomeViewTestHarness.host(
            ChatView(store: store, isTabSelected: true, isCovered: false)
                .environment(\.nighthawkWindowWidth, 393)
        )

        let captions = uniqueNodes(in: host.view) { node in
            node.label.localizedCaseInsensitiveContains("Syncing messages")
        }
        XCTAssertEqual(
            captions.count,
            1,
            "Empty channels must show one syncing caption, found: \(captions.map(\.label))"
        )
        XCTAssertTrue(
            captions.contains { $0.label.contains("42") },
            "The remaining caption should keep elapsed seconds, found: \(captions.map(\.label))"
        )

        guard let caption = captions.first else { return }
        let frame = caption.frame(in: host.view)
        XCTAssertGreaterThan(frame.height, 12, "Syncing caption collapsed, frame: \(frame)")
        XCTAssertTrue(
            isFullyVisible(frame, in: host.view),
            "Syncing caption is clipped, frame: \(frame)"
        )
        XCTAssertLessThanOrEqual(
            frame.maxY,
            host.view.bounds.maxY - 8,
            "Syncing caption sits against the composer, frame: \(frame)"
        )
    }

    func testChatHeaderPills_StaySingleLineAtAccessibilityExtraLarge() {
        assertHeaderPillsStaySingleLine(width: 393, height: 852)
    }

    func testChatHeaderPills_StaySingleLineAtCompactAccessibilityExtraLarge() {
        assertHeaderPillsStaySingleLine(width: 320, height: 568)
    }

    func testChatHeader_ShowsDirectTabFullyAtPhoneWidth() {
        assertChatHeaderShowsBothTabs(width: 393, height: 852)
    }

    func testChatHeader_ShowsDirectTabFullyAtCompactWidth() {
        assertChatHeaderShowsBothTabs(width: 320, height: 568)
    }

    func testChatHeader_ClearsStatusBarSafeArea() {
        var chat = Chat.State()
        chat.connectionState = .connectedDirect
        let store = Store(initialState: chat) { Chat() }
        let topInset: CGFloat = 59
        let trailingInset: CGFloat = 56
        let host = HomeViewTestHarness.host(
            ChatView(store: store, isTabSelected: true, isCovered: false)
                .environment(\.nighthawkWindowWidth, 393),
            size: CGSize(width: 393, height: 852),
            safeAreaInsets: UIEdgeInsets(top: topInset, left: 0, bottom: 34, right: trailingInset)
        )

        assertChatChromeClearsSafeArea(
            in: host.view,
            topInset: topInset,
            trailingInset: trailingInset
        )
    }

    func testHomeView_DuoChromeClearsInboxAndChannelBars() {
        var state = HomeTestSupport.makeState(selectedTab: .chat)
        state.chat.connectionState = .connectedDirect
        let store = Store(initialState: state) {
            Home()
        } withDependencies: {
            HomeTestSupport.configureDependencies(&$0)
        }
        let topInset: CGFloat = 24
        let trailingInset: CGFloat = 64
        let host = HomeViewTestHarness.host(
            HomeView(store: store)
                .environment(\.dynamicTypeSize, .accessibility3)
                .environment(\.sizeCategory, .accessibilityExtraLarge),
            size: CGSize(width: 590, height: 820),
            safeAreaInsets: UIEdgeInsets(top: topInset, left: 0, bottom: 28, right: trailingInset)
        )

        assertChatChromeClearsSafeArea(
            in: host.view,
            topInset: topInset,
            trailingInset: trailingInset
        )
        assertDrawnTextUntruncated("Channels", in: host.view)
        assertDrawnTextUntruncated("Direct", in: host.view)
        assertDrawnTextUntruncated(L10n.Nighthawk.HomeScreen.settings, in: host.view)
        assertDrawnTextUntruncated(L10n.Nighthawk.HomeScreen.wallet, in: host.view)
        assertDrawnTabTitle(L10n.Nighthawk.HomeScreen.settings, tab: "settings", in: host.view)
        assertDrawnTabTitle(L10n.Nighthawk.HomeScreen.wallet, tab: "wallet", in: host.view)
        assertDrawnTabTitle(L10n.Nighthawk.HomeScreen.chat, tab: "chat", in: host.view)
    }

    func testChannelColumn_LongNameStaysInsideSidePane() {
        var chat = Chat.State()
        chat.connectionState = .connectedDirect
        let longName = "#abcdefghijklmnopqrstuvwxyz0123456789"
        chat.channels.append(Chat.State.Channel(name: longName))
        let store = Store(initialState: chat) { Chat() }
        let host = HomeViewTestHarness.host(
            ChatView(store: store, isTabSelected: true, isCovered: false)
                .environment(\.nighthawkWindowWidth, 1100),
            size: CGSize(width: 1100, height: 800)
        )

        guard let node = HomeViewTestHarness.firstNode(in: host.view, label: longName)
                ?? HomeViewTestHarness.firstNode(
                    in: host.view,
                    identifier: "nighthawk.chat.channel.\(longName)"
                )
        else {
            XCTFail("Side column is missing the joined long channel name")
            return
        }

        let frame = node.frame(in: host.view)
        XCTAssertGreaterThan(frame.width, 40, "Long channel name collapsed in the side column")
        XCTAssertLessThanOrEqual(
            frame.maxX,
            280,
            "Long channel name overflowed the 280-pt side column, frame: \(frame)"
        )
        XCTAssertGreaterThanOrEqual(frame.minX, 0)
        XCTAssertEqual(node.label, longName)
    }

    func testChannelBar_StartsAtLeadingEdgeInRightToLeft() {
        assertChannelBarStartingOffset(layoutDirection: .rightToLeft)
    }

    func testChannelBar_StartsAtLeadingEdgeInLeftToRight() {
        assertChannelBarStartingOffset(layoutDirection: .leftToRight)
    }

    func testChannelBar_RTLScrollToTrailingEndDoesNotSnapBack() {
        var chat = Chat.State()
        chat.connectionState = .connectedDirect
        for index in 1...8 {
            chat.channels.append(Chat.State.Channel(name: "#overflow-channel-\(index)"))
        }
        let store = Store(initialState: chat) { Chat() }
        let host = HomeViewTestHarness.host(
            ChatView(store: store, isTabSelected: true, isCovered: false)
                .environment(\.nighthawkWindowWidth, 393)
                .environment(\.layoutDirection, .rightToLeft),
            size: CGSize(width: 393, height: 852)
        )

        guard let scrollView = channelBarScrollView(in: host.view) else {
            XCTFail("Missing the channel bar UIScrollView")
            return
        }
        host.view.layoutIfNeeded()
        scrollView.layoutIfNeeded()

        let overflow = scrollView.contentSize.width - scrollView.bounds.width
        XCTAssertGreaterThan(
            overflow,
            8,
            "Channel bar needs overflow to test RTL trailing scroll, content: \(scrollView.contentSize), bounds: \(scrollView.bounds)"
        )
        XCTAssertEqual(
            scrollView.contentOffset.x,
            overflow,
            accuracy: 1.5,
            "RTL channel bar should open at the leading edge before the trailing scroll"
        )

        scrollView.contentOffset = CGPoint(x: 0, y: scrollView.contentOffset.y)
        scrollView.setNeedsLayout()
        scrollView.layoutIfNeeded()
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()

        XCTAssertEqual(
            scrollView.contentOffset.x,
            0,
            accuracy: 0.5,
            "RTL channel bar snapped back after scrolling to the trailing end, offset: \(scrollView.contentOffset.x)"
        )
    }

    func testHomeView_TabBarBackgroundFillsBottomSafeArea() {
        let state = HomeTestSupport.makeState(selectedTab: .wallet)
        let store = Store(initialState: state) {
            Home()
        } withDependencies: {
            HomeTestSupport.configureDependencies(&$0)
        }
        let bottomInset: CGFloat = 34
        let host = HomeViewTestHarness.host(
            HomeView(store: store),
            size: CGSize(width: 393, height: 852),
            safeAreaInsets: UIEdgeInsets(top: 59, left: 0, bottom: bottomInset, right: 0)
        )

        let safeBottom = host.view.safeAreaInsets.bottom
        XCTAssertGreaterThan(
            safeBottom,
            0,
            "Home host needs a bottom safe area to cover the home indicator"
        )

        guard let tabButton = tabNode(
            in: host.view,
            title: L10n.Nighthawk.HomeScreen.chat,
            tab: "chat"
        ) else {
            XCTFail("Home is missing the Chat tab")
            return
        }

        let tabButtonFrame = tabButton.frame(in: host.view)
        XCTAssertGreaterThan(tabButtonFrame.height, 20, "Chat tab collapsed, frame: \(tabButtonFrame)")
        XCTAssertLessThanOrEqual(
            tabButtonFrame.maxY,
            host.view.bounds.maxY - safeBottom + 2,
            "Tab buttons should sit above the home indicator, frame: \(tabButtonFrame)"
        )

        let tabBar = HomeViewTestHarness.firstNode(in: host.view, identifier: "nighthawk.home.tabbar")
        let tabFrame = tabBar?.frame(in: host.view) ?? tabButtonFrame
        XCTAssertGreaterThan(tabFrame.height, 40, "Tab bar collapsed, frame: \(tabFrame)")

        if let tabBarView = host.view.findSubview(accessibilityIdentifier: "nighthawk.home.tabbar")
            ?? (tabBar?.object as? UIView)
            ?? (tabButton.object as? UIView) {
            XCTAssertFalse(
                clippingAncestorCutsBottom(of: tabBarView, in: host.view),
                "A clipping ancestor cuts the tab bar chrome off above the home indicator"
            )
        }

        let chromePoint = CGPoint(x: 6, y: min(tabFrame.maxY - 2, host.view.bounds.maxY - safeBottom - 2))
        let indicatorPoint = CGPoint(x: 6, y: host.view.bounds.maxY - max(safeBottom / 2, 8))
        guard let chrome = pixelColor(in: host.view, at: chromePoint),
              let indicator = pixelColor(in: host.view, at: indicatorPoint)
        else {
            XCTFail("Could not sample the tab bar chrome or the home-indicator strip")
            return
        }

        XCTAssertGreaterThan(
            indicator.alpha,
            0.2,
            "Home-indicator strip is empty, so the tab bar background did not extend"
        )
        XCTAssertLessThan(
            colorDistance(chrome, indicator),
            0.18,
            "Tab bar background stopped above the home indicator, chrome: \(chrome), indicator: \(indicator)"
        )
        XCTAssertGreaterThan(
            colorDistance(indicator, (0, 0, 0, 1)),
            0.08,
            "Home-indicator strip is the host fill, so the tab bar background was clipped"
        )
    }

    func testTabBar_FollowsRightToLeftLayout() {
        let host = HomeViewTestHarness.host(
            NighthawkTabBar(
                selectedTab: .chat,
                onSelect: { _ in },
                disableSend: false
            )
            .environment(\.layoutDirection, .rightToLeft),
            size: CGSize(width: 393, height: 54)
        )

        guard let chat = tabNode(in: host.view, title: L10n.Nighthawk.HomeScreen.chat, tab: "chat"),
              let settings = tabNode(
                in: host.view,
                title: L10n.Nighthawk.HomeScreen.settings,
                tab: "settings"
              )
        else {
            XCTFail("Tab bar is missing Chat or Settings")
            return
        }

        let chatFrame = chat.frame(in: host.view)
        let settingsFrame = settings.frame(in: host.view)
        XCTAssertGreaterThan(
            chatFrame.midX,
            settingsFrame.midX,
            "RTL tab order should put Chat on the trailing side"
        )
    }

    func testTabBar_SettingsStaysReadableAtAccessibilityExtraLarge() {
        let host = HomeViewTestHarness.host(
            NighthawkTabBar(
                selectedTab: .settings,
                onSelect: { _ in },
                disableSend: false
            )
            .environment(\.dynamicTypeSize, .accessibility3)
            .environment(\.sizeCategory, .accessibilityExtraLarge),
            size: CGSize(width: 393, height: 120)
        )

        guard let settings = tabNode(
            in: host.view,
            title: L10n.Nighthawk.HomeScreen.settings,
            tab: "settings"
        ) else {
            XCTFail("Tab bar is missing Settings")
            return
        }

        XCTAssertEqual(
            settings.label,
            L10n.Nighthawk.HomeScreen.settings,
            "Settings tab label was truncated, found: \(settings.label)"
        )
        XCTAssertFalse(
            settings.label.contains("…") || settings.label.contains("..."),
            "Settings tab label was truncated, found: \(settings.label)"
        )

        let frame = settings.frame(in: host.view)
        XCTAssertGreaterThan(frame.width, 44, "Settings tab collapsed, frame: \(frame)")
        XCTAssertGreaterThan(frame.height, 20, "Settings tab collapsed, frame: \(frame)")
        XCTAssertTrue(
            isFullyVisible(frame, in: host.view),
            "Settings tab is clipped at accessibility-extra-large, frame: \(frame)"
        )
        XCTAssertLessThanOrEqual(frame.maxX, host.view.bounds.maxX + 0.5)
        XCTAssertGreaterThanOrEqual(frame.minX, host.view.bounds.minX - 0.5)

        assertDrawnTextUntruncated(L10n.Nighthawk.HomeScreen.settings, in: host.view)
        assertDrawnTextUntruncated(L10n.Nighthawk.HomeScreen.wallet, in: host.view)
        assertDrawnTextUntruncated(L10n.Nighthawk.HomeScreen.chat, in: host.view)
        assertDrawnTabTitle(L10n.Nighthawk.HomeScreen.settings, tab: "settings", in: host.view)
        assertDrawnTabTitle(L10n.Nighthawk.HomeScreen.wallet, tab: "wallet", in: host.view)
        assertDrawnTabTitle(L10n.Nighthawk.HomeScreen.chat, tab: "chat", in: host.view)
    }

    func testWalletReorgDismiss_HasLocalizedLabelAndMinimumHitTarget() {
        withDependencies {
            HomeTestSupport.configureDependencies(&$0)
        } operation: {
            let walletState = Wallet.State()
            walletState.$walletInfo.withLock { info in
                info.synchronizerState.fallbackReason = "Reorg"
                info.synchronizerState.fallbackUserMessage = "Chain reorganized; balances will refresh."
            }
            defer {
                walletState.$walletInfo.withLock { $0 = Home.State.WalletInfo() }
            }

            let store = Store(initialState: walletState) { Wallet() }
            let host = HomeViewTestHarness.host(WalletView(store: store))

            guard let dismiss = HomeViewTestHarness.controlNode(
                in: host.view,
                label: L10n.General.close,
                identifier: "nighthawk.wallet.reorgDismiss"
            ) else {
                XCTFail("Reorg dismiss control needs a localized Close label")
                return
            }

            XCTAssertEqual(
                dismiss.label,
                L10n.General.close,
                "Reorg dismiss control needs a localized Close label, found: \(dismiss.label)"
            )
            let frame = dismiss.frame(in: host.view)
            XCTAssertGreaterThanOrEqual(frame.width, 44)
            XCTAssertGreaterThanOrEqual(frame.height, 44)
        }
    }

    func testWalletMoneyChips_GrowWithDynamicType() {
        let store = Store(initialState: Wallet.State()) { Wallet() }
        let defaultHost = HomeViewTestHarness.host(
            WalletView(store: store)
                .environment(\.dynamicTypeSize, .large)
                .environment(\.sizeCategory, .large)
        )
        guard let defaultChip = HomeViewTestHarness.firstNode(
            in: defaultHost.view,
            label: L10n.Nighthawk.WalletTab.actionRequest
        ) else {
            XCTFail("Wallet is missing the Request chip")
            return
        }
        let defaultHeight = defaultChip.frame(in: defaultHost.view).height

        let xxlHost = HomeViewTestHarness.host(
            WalletView(store: store)
                .environment(\.dynamicTypeSize, .accessibility3)
                .environment(\.sizeCategory, .accessibilityExtraLarge)
        )
        guard let xxlChip = HomeViewTestHarness.firstNode(
            in: xxlHost.view,
            label: L10n.Nighthawk.WalletTab.actionRequest
        ) else {
            XCTFail("Wallet is missing the Request chip at accessibility-extra-large")
            return
        }
        let xxlFrame = xxlChip.frame(in: xxlHost.view)
        XCTAssertGreaterThan(
            xxlFrame.height,
            defaultHeight + 1,
            "Request chip ignored Dynamic Type, default: \(defaultHeight), XXL: \(xxlFrame.height)"
        )
        XCTAssertEqual(xxlChip.label, L10n.Nighthawk.WalletTab.actionRequest)
        XCTAssertTrue(
            isFullyVisible(xxlFrame, in: xxlHost.view),
            "Request chip is clipped at accessibility-extra-large, frame: \(xxlFrame)"
        )
    }

    func testChatSettingsCopyNhid_HasLocalizedLabelAndMinimumHitTarget() {
        let storage = ChatSecureStorage()
        let previous = storage.nhidDisplay
        storage.setNhidDisplay("nhid1layouttestcopy")
        defer { storage.setNhidDisplay(previous) }

        var state = ChatSettings.State()
        state.myNhid = "nhid1layouttestcopy"
        let store = Store(initialState: state) { ChatSettings() }
        let host = HomeViewTestHarness.host(
            ChatSettingsView(store: store),
            size: CGSize(width: 393, height: 1600)
        )

        guard let copy = HomeViewTestHarness.controlNode(
            in: host.view,
            label: L10n.Nighthawk.ContactCard.copyNighthawkId,
            identifier: "nighthawk.chatSettings.copyNhid"
        ) else {
            XCTFail("NHID copy control is missing")
            return
        }

        XCTAssertEqual(copy.label, L10n.Nighthawk.ContactCard.copyNighthawkId)
        let frame = copy.frame(in: host.view)
        XCTAssertGreaterThanOrEqual(frame.width, 44)
        XCTAssertGreaterThanOrEqual(frame.height, 44)
    }

    private func assertChannelBarStartingOffset(layoutDirection: LayoutDirection) {
        var chat = Chat.State()
        chat.connectionState = .connectedDirect
        for index in 1...8 {
            chat.channels.append(Chat.State.Channel(name: "#overflow-channel-\(index)"))
        }
        let store = Store(initialState: chat) { Chat() }
        let host = HomeViewTestHarness.host(
            ChatView(store: store, isTabSelected: true, isCovered: false)
                .environment(\.nighthawkWindowWidth, 393)
                .environment(\.layoutDirection, layoutDirection),
            size: CGSize(width: 393, height: 852)
        )

        guard let scrollView = channelBarScrollView(in: host.view) else {
            XCTFail("Missing the channel bar UIScrollView")
            return
        }
        host.view.layoutIfNeeded()
        scrollView.layoutIfNeeded()

        let overflow = scrollView.contentSize.width - scrollView.bounds.width
        XCTAssertGreaterThan(
            overflow,
            8,
            "Channel bar needs overflow to test the starting offset, content: \(scrollView.contentSize), bounds: \(scrollView.bounds)"
        )

        let expectedOffset = layoutDirection == .rightToLeft ? overflow : 0
        XCTAssertEqual(
            scrollView.contentOffset.x,
            expectedOffset,
            accuracy: 1.5,
            "Channel bar started at \(scrollView.contentOffset.x), expected \(expectedOffset) for \(layoutDirection)"
        )

        let expectedAttribute: UISemanticContentAttribute =
            layoutDirection == .rightToLeft ? .forceRightToLeft : .forceLeftToRight
        XCTAssertEqual(
            scrollView.semanticContentAttribute,
            expectedAttribute,
            "Channel bar semantic direction should follow the layout direction"
        )

        guard let firstChannel = HomeViewTestHarness.firstNode(
            in: host.view,
            identifier: "nighthawk.chat.channel.#nighthawk"
        ) ?? HomeViewTestHarness.firstNode(in: host.view, label: "#nighthawk")
        else {
            XCTFail("Channel bar is missing #nighthawk")
            return
        }
        let firstFrame = firstChannel.frame(in: host.view)
        let barMidX = scrollView.convert(scrollView.bounds, to: host.view).midX
        if layoutDirection == .rightToLeft {
            XCTAssertGreaterThan(
                firstFrame.midX,
                barMidX,
                "RTL channel bar should open with #nighthawk on the leading (right) edge, frame: \(firstFrame)"
            )
        } else {
            XCTAssertLessThan(
                firstFrame.midX,
                barMidX,
                "LTR channel bar should open with #nighthawk on the leading (left) edge, frame: \(firstFrame)"
            )
        }
        XCTAssertTrue(
            isFullyVisible(firstFrame, in: host.view),
            "#nighthawk is clipped at the channel-bar start, frame: \(firstFrame)"
        )
    }

    private func channelBarScrollView(in root: UIView) -> UIScrollView? {
        var scrolls: [UIScrollView] = []
        collectScrollViews(from: root, into: &scrolls)
        return scrolls
            .filter { scroll in
                let frame = scroll.convert(scroll.bounds, to: root)
                return frame.height >= 50 && frame.height <= 110 && frame.width > 100
            }
            .max { lhs, rhs in
                lhs.bounds.width < rhs.bounds.width
            }
    }

    private func collectScrollViews(from view: UIView, into collected: inout [UIScrollView]) {
        if let scroll = view as? UIScrollView {
            collected.append(scroll)
        }
        for subview in view.subviews {
            collectScrollViews(from: subview, into: &collected)
        }
    }

    private func clippingAncestorCutsBottom(of view: UIView, in root: UIView) -> Bool {
        var current: UIView? = view
        while let node = current {
            if node.clipsToBounds {
                let frame = node.convert(node.bounds, to: root)
                if frame.maxY < root.bounds.maxY - 1.5 {
                    return true
                }
            }
            if node === root { break }
            current = node.superview
        }
        return false
    }

    private func pixelColor(
        in root: UIView,
        at point: CGPoint
    ) -> (red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat)? {
        root.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(bounds: root.bounds, format: format)
        let image = renderer.image { _ in
            root.drawHierarchy(in: root.bounds, afterScreenUpdates: true)
        }
        guard let cgImage = image.cgImage else { return nil }
        let x = min(max(Int(point.x.rounded()), 0), cgImage.width - 1)
        let y = min(max(Int(point.y.rounded()), 0), cgImage.height - 1)
        guard let cropped = cgImage.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)) else {
            return nil
        }

        var pixel = [UInt8](repeating: 0, count: 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: &pixel,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        context.draw(cropped, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return (
            CGFloat(pixel[0]) / 255,
            CGFloat(pixel[1]) / 255,
            CGFloat(pixel[2]) / 255,
            CGFloat(pixel[3]) / 255
        )
    }

    private func colorDistance(
        _ lhs: (red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat),
        _ rhs: (red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat)
    ) -> CGFloat {
        let red = lhs.red - rhs.red
        let green = lhs.green - rhs.green
        let blue = lhs.blue - rhs.blue
        return sqrt(red * red + green * green + blue * blue)
    }

    private func assertHeaderPillsStaySingleLine(width: CGFloat, height: CGFloat) {
        var chat = Chat.State()
        chat.connectionState = .connectedDirect
        let store = Store(initialState: chat) { Chat() }

        let defaultHost = HomeViewTestHarness.host(
            ChatView(store: store, isTabSelected: true, isCovered: false)
                .environment(\.nighthawkWindowWidth, width),
            size: CGSize(width: width, height: height)
        )

        let xxlHost = HomeViewTestHarness.host(
            ChatView(store: store, isTabSelected: true, isCovered: false)
                .environment(\.nighthawkWindowWidth, width)
                .environment(\.dynamicTypeSize, .accessibility3)
                .environment(\.sizeCategory, .accessibilityExtraLarge),
            size: CGSize(width: width, height: height)
        )

        for title in ["Channels", "Direct"] {
            guard let defaultPill = headerPill(in: defaultHost.view, title: title) else {
                XCTFail("Missing header pill \(title)")
                continue
            }
            guard let xxlPill = headerPill(in: xxlHost.view, title: title) else {
                XCTFail("Missing header pill \(title)")
                continue
            }

            XCTAssertEqual(xxlPill.label, title, "\(title) must keep the full word")
            XCTAssertFalse(
                xxlPill.label.contains("\n"),
                "\(title) must not split mid-word"
            )
            assertDrawnTextUntruncated(title, in: xxlHost.view)

            let defaultFrame = defaultPill.frame(in: defaultHost.view)
            let xxlFrame = xxlPill.frame(in: xxlHost.view)
            XCTAssertGreaterThan(xxlFrame.height, 12, "\(title) collapsed at accessibility-extra-large")
            XCTAssertLessThanOrEqual(
                xxlFrame.height,
                max(defaultFrame.height * 1.8, 72),
                "\(title) wrapped or grew past one line at accessibility-extra-large, default: \(defaultFrame), XXL: \(xxlFrame)"
            )
            XCTAssertTrue(
                isFullyVisible(xxlFrame, in: xxlHost.view),
                "\(title) is clipped at accessibility-extra-large, frame: \(xxlFrame)"
            )
        }
    }

    private func assertChatHeaderShowsBothTabs(width: CGFloat, height: CGFloat) {
        var chat = Chat.State()
        chat.connectionState = .connectedDirect
        let store = Store(initialState: chat) { Chat() }
        let host = HomeViewTestHarness.host(
            ChatView(store: store, isTabSelected: true, isCovered: false)
                .environment(\.nighthawkWindowWidth, width),
            size: CGSize(width: width, height: height)
        )

        guard let channels = headerPill(in: host.view, title: "Channels"),
              let direct = headerPill(in: host.view, title: "Direct"),
              let plus = HomeViewTestHarness.firstNode(
                in: host.view,
                label: L10n.Nighthawk.Chat.newDm
              )
        else {
            XCTFail("Chat header is missing Channels, Direct, or the add control")
            return
        }

        let channelsFrame = channels.frame(in: host.view)
        let directFrame = direct.frame(in: host.view)
        let plusFrame = plus.frame(in: host.view)

        XCTAssertGreaterThan(channelsFrame.width, 30, "Channels was squeezed in the header")
        XCTAssertGreaterThan(directFrame.width, 24, "Direct was squeezed in the header")
        XCTAssertGreaterThanOrEqual(directFrame.minX, channelsFrame.maxX - 1)
        XCTAssertLessThanOrEqual(
            directFrame.maxX,
            plusFrame.minX + 1,
            "Direct must sit fully left of the trailing header icons, frame: \(directFrame)"
        )
        XCTAssertLessThanOrEqual(directFrame.maxX, host.view.bounds.maxX)
        XCTAssertGreaterThanOrEqual(directFrame.minX, host.view.bounds.minX)
        XCTAssertTrue(
            isFullyVisible(directFrame, in: host.view),
            "Direct is clipped in the header, frame: \(directFrame)"
        )
        XCTAssertTrue(
            isFullyVisible(channelsFrame, in: host.view),
            "Channels is clipped in the header, frame: \(channelsFrame)"
        )
        XCTAssertEqual(channels.label, "Channels")
        XCTAssertEqual(direct.label, "Direct")
        XCTAssertFalse(channels.label.contains("\n"), "Channels must not split mid-word")
        XCTAssertFalse(direct.label.contains("\n"), "Direct must not split mid-word")
        assertDrawnTextUntruncated("Channels", in: host.view)
        assertDrawnTextUntruncated("Direct", in: host.view)
        XCTAssertLessThanOrEqual(
            channelsFrame.height,
            72,
            "Channels wrapped in the header, frame: \(channelsFrame)"
        )
        XCTAssertLessThanOrEqual(
            directFrame.height,
            72,
            "Direct wrapped in the header, frame: \(directFrame)"
        )
    }

    private func assertChatChromeClearsSafeArea(
        in root: UIView,
        topInset: CGFloat,
        trailingInset: CGFloat
    ) {
        guard let inboxBar = widestNode(
            in: root,
            identifier: "nighthawk.chat.inboxBar"
        ) else {
            XCTFail("Missing chat inbox bar")
            return
        }
        let inboxFrame = inboxBar.frame(in: root)
        XCTAssertGreaterThanOrEqual(
            inboxFrame.minX,
            -1,
            "Inbox bar is shifted off the leading edge, frame: \(inboxFrame)"
        )
        XCTAssertGreaterThan(
            inboxFrame.width,
            80,
            "Inbox bar collapsed, frame: \(inboxFrame)"
        )
        XCTAssertGreaterThanOrEqual(
            inboxFrame.minY,
            topInset,
            "Inbox bar sits under the status-bar inset, frame: \(inboxFrame)"
        )
        XCTAssertLessThanOrEqual(
            inboxFrame.maxX,
            root.bounds.maxX - trailingInset + 1,
            "Inbox bar runs into the trailing status chrome, frame: \(inboxFrame)"
        )

        guard let channels = headerPill(in: root, title: "Channels") else {
            XCTFail("Missing header pill Channels")
            return
        }
        let channelsFrame = channels.frame(in: root)
        XCTAssertGreaterThanOrEqual(
            channelsFrame.minY,
            topInset,
            "Channels sits under the status-bar inset, frame: \(channelsFrame)"
        )

        guard let channelBar = widestNode(
            in: root,
            identifier: "nighthawk.chat.channelBar"
        ) else {
            XCTFail("Missing chat channel bar")
            return
        }
        let barFrame = channelBar.frame(in: root)
        XCTAssertGreaterThanOrEqual(
            barFrame.minX,
            -1,
            "Channel bar is shifted off the leading edge, frame: \(barFrame)"
        )
        XCTAssertGreaterThan(
            barFrame.width,
            80,
            "Channel bar collapsed, frame: \(barFrame)"
        )
        XCTAssertGreaterThanOrEqual(
            barFrame.minY,
            channelsFrame.maxY - 1,
            "Channel bar overlaps the header, header: \(channelsFrame), bar: \(barFrame)"
        )
        XCTAssertGreaterThanOrEqual(
            barFrame.minY,
            topInset,
            "Channel bar sits under the status-bar inset, frame: \(barFrame)"
        )
        XCTAssertLessThanOrEqual(
            barFrame.maxX,
            root.bounds.maxX - trailingInset + 1,
            "Channel bar runs into the trailing status chrome, frame: \(barFrame)"
        )
    }

    /// Accessibility labels stay complete after SwiftUI draws `Set...`. Read the
    /// rendered pixels, and any UILabel text, so a truncated glyph run fails.
    private func assertDrawnTextUntruncated(
        _ expected: String,
        in root: UIView,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let labels = HomeViewTestHarness.drawnLabels(in: root)
        let labelText = labels.compactMap { label -> String? in
            let text = label.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return text.isEmpty ? nil : text
        }
        let recognized = HomeViewTestHarness.recognizedText(in: root)
        let drawn = labelText + recognized

        XCTAssertFalse(
            drawn.isEmpty,
            "Hosted view exposed no drawn text to inspect for \(expected)",
            file: file,
            line: line
        )

        let truncated = drawn.filter { isTruncatedDrawing(of: expected, drawn: $0) }
        XCTAssertTrue(
            truncated.isEmpty,
            "\(expected) was drawn truncated as \(truncated)",
            file: file,
            line: line
        )

        if let match = labels.first(where: { $0.text == expected }) {
            XCTAssertEqual(match.text, expected, file: file, line: line)
            if match.adjustsFontSizeToFitWidth {
                XCTAssertGreaterThan(
                    match.bounds.width,
                    8,
                    "\(expected) scaled into a collapsed label, bounds: \(match.bounds)",
                    file: file,
                    line: line
                )
                return
            }

            let needed = match.sizeThatFits(
                CGSize(width: CGFloat.greatestFiniteMagnitude, height: max(match.bounds.height, 1))
            ).width
            XCTAssertGreaterThanOrEqual(
                match.bounds.width + 1,
                needed,
                "\(expected) does not fit in its drawn bounds \(match.bounds), needs \(needed) pt",
                file: file,
                line: line
            )
            return
        }

        let sawFullWord = recognized.contains { line in
            drawnLine(line, containsFullWord: expected)
        }
        XCTAssertTrue(
            sawFullWord,
            "Drawn text \(expected) missing, saw: \(drawn)",
            file: file,
            line: line
        )
    }

    /// Read the glyphs inside one tab cell. A full-screen OCR pass can merge
    /// neighboring labels, and the accessibility label stays complete after
    /// the drawing truncates.
    private func assertDrawnTabTitle(
        _ expected: String,
        tab: String,
        in root: UIView,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        guard let node = tabNode(in: root, title: expected, tab: tab) else {
            XCTFail("Missing tab \(expected)", file: file, line: line)
            return
        }
        let recognized = HomeViewTestHarness.recognizedText(
            in: root,
            crop: node.frame(in: root).insetBy(dx: -2, dy: -2)
        )
        let truncated = recognized.filter { isTruncatedDrawing(of: expected, drawn: $0) }
        XCTAssertTrue(
            truncated.isEmpty,
            "\(expected) tab was drawn truncated as \(truncated)",
            file: file,
            line: line
        )
        XCTAssertTrue(
            recognized.contains { drawnLine($0, containsFullWord: expected) },
            "Drawn tab text \(expected) missing, saw: \(recognized)",
            file: file,
            line: line
        )
    }

    private func drawnLine(_ line: String, containsFullWord expected: String) -> Bool {
        if line.compare(expected, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame {
            return true
        }
        return line.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains { token in
            String(token).compare(expected, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }
    }

    private func isTruncatedDrawing(of expected: String, drawn: String) -> Bool {
        let stripped = drawn
            .replacingOccurrences(of: "…", with: "")
            .replacingOccurrences(of: "...", with: "")
        guard drawn.contains("…") || drawn.contains("...") else { return false }
        return expected.hasPrefix(stripped) && drawn != expected
    }

    /// The bar identifier can also land on a child pill. The bar is the widest match.
    private func widestNode(in root: UIView, identifier: String) -> HostedAccessibilityNode? {
        HomeViewTestHarness.nodes(in: root)
            .filter { $0.identifier == identifier }
            .max { lhs, rhs in
                let left = lhs.frame(in: root)
                let right = rhs.frame(in: root)
                return left.width * left.height < right.width * right.height
            }
    }

    private func headerPill(in root: UIView, title: String) -> HostedAccessibilityNode? {
        HomeViewTestHarness.firstNode(in: root, identifier: "nighthawk.chat.tab.\(title)")
            ?? HomeViewTestHarness.firstNode(in: root, label: title)
    }

    private func tabNode(in root: UIView, title: String, tab: String) -> HostedAccessibilityNode? {
        HomeViewTestHarness.firstNode(in: root, identifier: "nighthawk.home.tab.\(tab)")
            ?? HomeViewTestHarness.firstNode(in: root, label: title)
    }

    private func uniqueNodes(
        in root: UIView,
        matching predicate: (HostedAccessibilityNode) -> Bool
    ) -> [HostedAccessibilityNode] {
        var kept: [(node: HostedAccessibilityNode, frame: CGRect)] = []
        for node in HomeViewTestHarness.nodes(in: root) where predicate(node) {
            let frame = node.frame(in: root)
            guard frame.width > 0, frame.height > 0 else { continue }
            if kept.contains(where: { existing in
                existing.node.label == node.label
                    && (existing.frame.equalTo(frame)
                        || existing.frame.contains(frame)
                        || frame.contains(existing.frame))
            }) {
                continue
            }
            kept.append((node, frame))
        }
        return kept.map(\.node)
    }

    private func isFullyVisible(_ frame: CGRect, in root: UIView) -> Bool {
        guard frame.width > 0, frame.height > 0 else { return false }
        let visible = frame.intersection(root.bounds)
        return abs(visible.width - frame.width) < 1 && abs(visible.height - frame.height) < 1
    }
}
