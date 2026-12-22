//
//  DaoHubView+Parts.swift
//  stealth
//
//  Cards, rows and banners shared by the DAO hub screens.
//

import ComposableArchitecture
import Generated
import SDKSynchronizer
import SwiftUI
import UIComponents

// MARK: - Shared parts

extension DaoHubView {
    func paymentTitle(_ proposal: ProposalBrief) -> String {
        DaoPayment(summaryLine: proposal.summaryLine)?.title(tokens: store.tokenNames) ?? L10n.Nighthawk.DaoHub.onePayment
    }

    /// Buttons side by side. They share the width, so they fit the narrowest iPhone.
    func buttonRow<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 12) { content() }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 380)
    }

    func rowButton(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    func card<Content: View>(highlight: Bool = false, @ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Asset.Colors.Nighthawk.navy.color.opacity(0.65))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        highlight ? Asset.Colors.Nighthawk.peach.color : Asset.Colors.Nighthawk.steelBorder.color,
                        lineWidth: 1
                    )
            )
    }

    func pill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.custom(FontFamily.PulpDisplay.medium.name, size: 12))
            .foregroundColor(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .overlay(Capsule().strokeBorder(color, lineWidth: 1))
    }

    func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.custom(FontFamily.PulpDisplay.bold.name, size: 18))
            .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
    }

    func infoLine(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
            Text(value)
                .font(.custom(FontFamily.IbmPlexMono.regular.name, size: 13))
                .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
        }
    }

    func copyLine(_ label: String, _ value: String) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                Text(value)
                    .font(.custom(FontFamily.IbmPlexMono.regular.name, size: 12))
                    .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Button {
                pasteboard.setString(value.redacted)
            } label: {
                Image(systemName: "doc.on.doc")
                    .foregroundColor(Asset.Colors.Nighthawk.peach.color)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(L10n.Nighthawk.DaoHub.copy)
        }
    }

    func backHeader(title: String) -> some View {
        HStack(spacing: 8) {
            Button { store.send(.backTapped) } label: {
                Asset.Assets.Icons.Nighthawk.chevronLeft.image
                    .resizable()
                    .renderingMode(.template)
                    .frame(width: 24, height: 24)
                    .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.General.back)
            Text(title)
                .font(.custom(FontFamily.PulpDisplay.bold.name, size: 24))
                .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                .lineLimit(1)
            Spacer()
        }
    }

    var loadingView: some View {
        HStack {
            Spacer()
            ProgressView()
                .tint(Asset.Colors.Nighthawk.peach.color)
                .frame(height: 120)
            Spacer()
        }
    }

    func messageView(_ text: String) -> some View {
        Text(text)
            .paragraph(color: Asset.Colors.Nighthawk.parmaviolet.color)
    }

    @ViewBuilder
    var resultBanner: some View {
        if store.actionInProgress {
            HStack(spacing: 10) {
                ProgressView().tint(Asset.Colors.Nighthawk.peach.color)
                Text(L10n.Nighthawk.DaoHub.working)
                    .caption(color: Asset.Colors.Nighthawk.textHeader.color)
            }
        } else if let result = store.actionResult {
            HStack(alignment: .top) {
                switch result {
                case let .success(message):
                    Image(systemName: "checkmark.circle.fill").foregroundColor(StealthTheme.Colors.statusSuccess)
                    Text(message).caption(color: Asset.Colors.Nighthawk.textHeader.color)
                case let .error(message):
                    Image(systemName: "xmark.circle.fill").foregroundColor(StealthTheme.Colors.statusDanger)
                    Text(message).caption(color: Asset.Colors.Nighthawk.textHeader.color)
                }
                Spacer()
                Button { store.send(.clearActionResult) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12))
                        .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(L10n.Nighthawk.DaoHub.close)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 8).fill(Asset.Colors.Nighthawk.navy.color))
        }
    }
}
