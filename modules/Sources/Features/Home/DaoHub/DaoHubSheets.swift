//
//  DaoHubSheets.swift
//  Home
//
//  Sheets for importing a DAO, issuing governance tokens, and sharing a role.
//

import ComposableArchitecture
import CoreImage.CIFilterBuiltins
import Generated
import Pasteboard
import SwiftUI
import UIComponents
import UIKit

struct ImportGroupSheet: View {
    var onSubmit: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var toml = ""

    private var canSubmit: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !toml.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(L10n.Nighthawk.DaoHub.name)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                NighthawkTextField(placeholder: L10n.Nighthawk.DaoHub.name, text: $name)

                Text(L10n.Nighthawk.DaoHub.importToml)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                Text(L10n.Nighthawk.DaoHub.importHint)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                // A DAO file is long. It scrolls inside.
                NighthawkTextEditor(placeholder: L10n.Nighthawk.DaoHub.importToml, text: $toml)
                    .frame(height: 180)
            }
            .padding(25)
        }
        .scrollDismissesKeyboard(.interactively)
        // Above the keyboard, which would cover it on a small iPhone.
        .safeAreaInset(edge: .bottom, alignment: .leading) {
            Button(L10n.Nighthawk.DaoHub.importDao) {
                onSubmit(name, toml)
            }
            .buttonStyle(.nighthawkPrimary())
            .disabled(!canSubmit)
            .padding(.horizontal, 25)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(NighthawkScreenBackdrop())
        }
        .nighthawkTopBar(leading: .close, title: L10n.Nighthawk.DaoHub.importDao) {
            dismiss()
        }
        .applyNighthawkBackground()
    }
}

struct IssueTokenSheet: View {
    var onSubmit: (String, String, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var amount = ""
    @State private var recipient = ""

    private var canSubmit: Bool {
        name.trimmingCharacters(in: .whitespacesAndNewlines).count <= 5
            && DaoDecimalInput.normalizedPositive(amount) != nil
            && !recipient.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(L10n.Nighthawk.DaoHub.tokenAlias)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                NighthawkTextField(placeholder: L10n.Nighthawk.DaoHub.tokenAliasPlaceholder, text: $name)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()

                Text(L10n.Nighthawk.DaoHub.amount)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                NighthawkTextField(placeholder: L10n.Nighthawk.DaoHub.amount, text: $amount)
                    .keyboardType(.decimalPad)

                Text(L10n.Nighthawk.DaoHub.recipient)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                NighthawkTextField(placeholder: L10n.Nighthawk.DaoHub.recipient, text: $recipient)

                Text(L10n.Nighthawk.DaoHub.issueHint)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)

                Button(L10n.Nighthawk.DaoHub.createToken) {
                    onSubmit(name, amount, recipient)
                }
                .buttonStyle(.nighthawkPrimary())
                .disabled(!canSubmit)
            }
            .padding(25)
        }
        .nighthawkTopBar(leading: .close, title: L10n.Nighthawk.DaoHub.createToken) {
            dismiss()
        }
        .applyNighthawkBackground()
    }
}

struct AmountRecipientSheet: View {
    var title: String
    var tokenLabel: String
    var onSubmit: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var amount = ""
    @State private var recipient = ""

    private var canSubmit: Bool {
        DaoDecimalInput.normalizedPositive(amount) != nil
            && !recipient.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(tokenLabel)
                    .font(.custom(FontFamily.IbmPlexMono.regular.name, size: 13))
                    .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)

                Text(L10n.Nighthawk.DaoHub.amount)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                NighthawkTextField(placeholder: L10n.Nighthawk.DaoHub.amount, text: $amount)
                    .keyboardType(.decimalPad)

                Text(L10n.Nighthawk.DaoHub.recipient)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                NighthawkTextField(placeholder: L10n.Nighthawk.DaoHub.recipient, text: $recipient)

                Button(title) { onSubmit(amount, recipient) }
                    .buttonStyle(.nighthawkPrimary())
                    .disabled(!canSubmit)
            }
            .padding(25)
        }
        .nighthawkTopBar(leading: .close, title: title) {
            dismiss()
        }
        .applyNighthawkBackground()
    }
}

struct RoleQrSheet: View {
    var payload: String
    var onClose: () -> Void
    @Dependency(\.pasteboard) var pasteboard
    @State private var isCaptured = false

    var body: some View {
        VStack(spacing: 16) {
            Text(L10n.Nighthawk.DaoHub.roleExportTitle)
                .font(.custom(FontFamily.PulpDisplay.bold.name, size: 20))
                .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
            if isCaptured {
                Text(L10n.Nighthawk.DaoHub.captured)
                    .font(.custom(FontFamily.SourceSans3.regular.name, size: 14))
                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                    .multilineTextAlignment(.center)
            } else if let image = roleQrImage(payload) {
                image
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 220, height: 220)
            }
            Text(L10n.Nighthawk.DaoHub.roleExportHint)
                .font(.custom(FontFamily.SourceSans3.regular.name, size: 14))
                .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                .multilineTextAlignment(.center)
            if !isCaptured {
                Button(L10n.Nighthawk.DaoHub.copy) {
                    pasteboard.setString(payload.redacted)
                }
                .buttonStyle(.nighthawkSecondary(width: 220))
            }
            Button(L10n.Nighthawk.DaoHub.close, action: onClose)
                .buttonStyle(.nighthawkPrimary())
        }
        .padding()
        .onAppear { isCaptured = UIScreen.main.isCaptured }
        .onReceive(NotificationCenter.default.publisher(for: UIScreen.capturedDidChangeNotification)) { _ in
            isCaptured = UIScreen.main.isCaptured
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.userDidTakeScreenshotNotification)) { _ in
            isCaptured = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                isCaptured = UIScreen.main.isCaptured
            }
        }
        .applyNighthawkBackground()
    }

    func roleQrImage(_ payload: String) -> Image? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(payload.utf8)
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        let context = CIContext()
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return Image(uiImage: UIImage(cgImage: cgImage))
    }
}
