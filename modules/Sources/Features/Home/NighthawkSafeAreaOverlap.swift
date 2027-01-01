//
//  NighthawkSafeAreaOverlap.swift
//  Home
//
//  Remaining overlap between a laid-out reader and the window safe area.
//

import SwiftUI
import UIKit

enum NighthawkSafeAreaOverlap {
    /// Insets still needed so `proxy` stays out of the status chrome.
    /// A reader that is already inside the safe area returns zeros, even when
    /// it still reports the window insets. iPhone Duo keeps 09:41 on the
    /// trailing edge, so the trailing side uses the window inset as well.
    static func remaining(_ proxy: GeometryProxy) -> EdgeInsets {
        let reported = proxy.safeAreaInsets
        guard let window = UIApplication.shared.connectedScenes
            .compactMap({ ($0 as? UIWindowScene)?.keyWindow })
            .first
        else {
            return EdgeInsets(
                top: reported.top,
                leading: reported.leading,
                bottom: 0,
                trailing: reported.trailing
            )
        }

        let frame = proxy.frame(in: .global)
        let safeTop = max(window.safeAreaInsets.top, reported.top)
        let safeLeading = max(window.safeAreaInsets.left, reported.leading)
        let safeTrailing = max(window.safeAreaInsets.right, reported.trailing)
        return EdgeInsets(
            top: max(0, safeTop - frame.minY),
            leading: max(0, safeLeading - frame.minX),
            bottom: 0,
            trailing: max(0, frame.maxX - (window.bounds.maxX - safeTrailing))
        )
    }
}
