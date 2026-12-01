//
//  NighthawkLayout.swift
//
//  Shared fold / dual-pane breakpoints. Keep in lockstep with Android
//  `NighthawkExpandedWidth` (600.dp) and `wallpaper_wordmark_clearance` (48.dp).
//

import CoreGraphics

public enum NighthawkLayout {
    /// Width at or above this uses the leading nav rail and companion panes.
    public static let expandedWidth: CGFloat = 600

    /// Clears the wallpaper NIGHTHAWK wordmark under the status bar (fold rail).
    /// 88pt keeps the top sync bar and chat chips below the title, not through it.
    public static let wallpaperWordmarkClearance: CGFloat = 88

    /// Leading rail width — matches Android `NavigationRailWidth` (80.dp).
    public static let navigationRailWidth: CGFloat = 80
}
