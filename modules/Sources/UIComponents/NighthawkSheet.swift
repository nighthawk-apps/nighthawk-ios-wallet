//
//  NighthawkSheet.swift
//
//  iPhone keeps a large sheet. iPad uses a form sheet so send, receive,
//  and address flows stay a readable column instead of stretching edge to edge.
//

import SwiftUI

public extension View {
    @ViewBuilder
    func nighthawkFormSheet() -> some View {
        if #available(iOS 18.0, *) {
            self
                .presentationSizing(.form)
                .presentationDragIndicator(.visible)
        } else {
            self.presentationDragIndicator(.visible)
        }
    }

    /// Centers long onboarding forms on iPad without changing the phone layout.
    func nighthawkReadableColumn() -> some View {
        modifier(NighthawkReadableColumn())
    }
}

private struct NighthawkReadableColumn: ViewModifier {
    @Environment(\.nighthawkWindowWidth) private var windowWidth
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    func body(content: Content) -> some View {
        let wide = horizontalSizeClass == .regular || windowWidth >= NighthawkLayout.compactWidth
        content
            .frame(maxWidth: wide ? NighthawkLayout.readableColumnWidth : .infinity)
            .frame(maxWidth: .infinity)
    }
}
