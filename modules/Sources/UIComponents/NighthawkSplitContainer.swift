//
//  NighthawkSplitContainer.swift
//
//  Compact width keeps a single column. The companion pane opens at
//  [NighthawkLayout.companionWidth], after the rail has already appeared.
//

import SwiftUI

private struct NighthawkUsesCompanionPaneKey: EnvironmentKey {
    static let defaultValue = false
}

private struct NighthawkWindowWidthKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

private struct NighthawkContainerSafeAreaAppliedKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True when [NighthawkSplitContainer] is showing the secondary pane.
    public var nighthawkUsesCompanionPane: Bool {
        get { self[NighthawkUsesCompanionPaneKey.self] }
        set { self[NighthawkUsesCompanionPaneKey.self] = newValue }
    }

    /// Full window width, including a leading nav rail. `0` means unknown.
    public var nighthawkWindowWidth: CGFloat {
        get { self[NighthawkWindowWidthKey.self] }
        set { self[NighthawkWindowWidthKey.self] = newValue }
    }

    /// True when a parent already padded the window safe area, including iPhone Duo's
    /// trailing status chrome. Nested screens then skip a second inset.
    public var nighthawkContainerSafeAreaApplied: Bool {
        get { self[NighthawkContainerSafeAreaAppliedKey.self] }
        set { self[NighthawkContainerSafeAreaAppliedKey.self] = newValue }
    }
}

public struct NighthawkSplitContainer<Primary: View, Secondary: View>: View {
    private let primary: Primary
    private let secondary: Secondary
    @Environment(\.nighthawkWindowWidth) private var windowWidth

    public init(
        @ViewBuilder primary: () -> Primary,
        @ViewBuilder secondary: () -> Secondary
    ) {
        self.primary = primary()
        self.secondary = secondary()
    }

    public var body: some View {
        GeometryReader { proxy in
            // Prefer the full window, rail included, so the companion uses the
            // same width as the navigation gate.
            let available = windowWidth > 0 ? windowWidth : proxy.size.width
            let wide = NighthawkLayout.showsCompanionPane(windowWidth: available)
            Group {
                if wide {
                    HStack(spacing: 0) {
                        primary
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        Rectangle()
                            .fill(Color(red: 0x3D / 255, green: 0x4C / 255, blue: 0x5C / 255))
                            .frame(width: 1)
                        secondary
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    primary
                        .frame(width: proxy.size.width, height: proxy.size.height)
                }
            }
            .environment(\.nighthawkUsesCompanionPane, wide)
        }
    }
}
