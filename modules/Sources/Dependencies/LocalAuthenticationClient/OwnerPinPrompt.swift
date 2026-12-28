//
//  OwnerPinPrompt.swift
//  LocalAuthenticationClient
//

import Generated
import Models
import UIKit

/// The app PIN as a system prompt in a window of its own, so that a sheet that closes at the same
/// time does not take it along.
@MainActor
final class OwnerPinPrompt {
    private var window: UIWindow?
    private var answer: CheckedContinuation<String?, Never>?

    static func ask(reason: String) async -> Bool {
        var message = reason
        while !Task.isCancelled {
            guard let entered = await OwnerPinPrompt().enteredPin(message: message), !Task.isCancelled else {
                return false
            }
            switch SecurityPinStore.verifyPin(entered) {
            case .success:
                return true
            case .failure:
                message = L10n.Nighthawk.Splash.pinErrorIncorrect
            case let .lockedOut(retryAfterSeconds):
                message = L10n.Nighthawk.Splash.pinErrorLockedOut(
                    SecurityPinStore.lockoutCountdown(seconds: retryAfterSeconds)
                )
            }
        }
        return false
    }

    /// Nil when the user cancels, or when the screen that asked is gone.
    private func enteredPin(message: String) async -> String? {
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                answer = continuation
                show(message: message)
            }
        } onCancel: {
            Task { @MainActor in self.finish(nil) }
        }
    }

    private func show(message: String) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard !Task.isCancelled,
              let scene = scenes.first(where: { $0.activationState == .foregroundActive })
                ?? scenes.first(where: { $0.activationState == .foregroundInactive }) else {
            finish(nil)
            return
        }
        let alert = UIAlertController(
            title: L10n.Nighthawk.Splash.enterAppPin,
            message: message,
            preferredStyle: .alert
        )
        alert.addTextField { field in
            field.placeholder = L10n.Nighthawk.Splash.sixDigitPin
            field.isSecureTextEntry = true
            field.keyboardType = .numberPad
        }
        alert.addAction(UIAlertAction(title: L10n.General.cancel, style: .cancel) { _ in self.finish(nil) })
        alert.addAction(UIAlertAction(title: L10n.General.ok, style: .default) { [weak alert] _ in
            self.finish(alert?.textFields?.first?.text ?? "")
        })

        let host = UIWindow(windowScene: scene)
        host.windowLevel = .alert + 1
        host.rootViewController = UIViewController()
        host.makeKeyAndVisible()
        window = host
        host.rootViewController?.present(alert, animated: true)
    }

    private func finish(_ pin: String?) {
        window?.isHidden = true
        window = nil
        answer?.resume(returning: pin)
        answer = nil
    }
}
