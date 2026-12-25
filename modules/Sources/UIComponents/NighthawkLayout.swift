//
//  NighthawkLayout.swift
//
//  Window-width breakpoints for the rail, companion pane, and chat columns.
//

import CoreGraphics

public enum NighthawkLayout {
    /// Phone, Slide Over, and a narrow Split View. Bottom tabs, one column.
    public static let compactWidth: CGFloat = 600

    /// iPad Mini and 11-inch portrait. Leading rail, still one content column.
    /// A 50/50 companion here would leave columns narrower than a phone.
    public static let companionWidth: CGFloat = 840

    /// 13-inch landscape, and 11-inch landscape. Chat can show the room list
    /// beside the open thread.
    public static let expansiveWidth: CGFloat = 1100

    /// Width at or above this uses the leading nav rail.
    /// Kept so existing call sites match the compact gate.
    public static let expandedWidth: CGFloat = compactWidth

    /// Space above the rail and the brand heading of a tab. It once cleared the NIGHTHAWK
    /// wordmark of a wallpaper, and the layout keeps it.
    public static let wallpaperWordmarkClearance: CGFloat = 88

    /// Top padding of the chat header in the plain themes. It comes from the wordmark of
    /// a wallpaper that Cyberpunk had: 1920x896, from the top-left over the whole window,
    /// with the bottom edge of the wordmark at about 92 pixels.
    public static func chatWordmarkClearance(windowSize: CGSize, safeAreaTop: CGFloat) -> CGFloat {
        guard windowSize.width > 0, windowSize.height > 0 else { return 8 }
        let scale = max(windowSize.width / 1920, windowSize.height / 896)
        return max(8, 92 * scale - safeAreaTop)
    }

    /// Leading rail width.
    public static let navigationRailWidth: CGFloat = 80

    /// Readable column for seed backup and other long forms on iPad.
    public static let readableColumnWidth: CGFloat = 640

    public static func showsNavigationRail(windowWidth: CGFloat) -> Bool {
        windowWidth >= compactWidth
    }

    public static func showsCompanionPane(windowWidth: CGFloat) -> Bool {
        windowWidth >= companionWidth
    }

    public static func showsSideBySideChat(windowWidth: CGFloat) -> Bool {
        windowWidth >= expansiveWidth
    }
}
