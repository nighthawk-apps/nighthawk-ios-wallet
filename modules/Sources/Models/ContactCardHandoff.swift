//
//  ContactCardHandoff.swift
//  Models
//
//  A contact card waiting for the user to confirm it in the New DM sheet.
//

import Foundation

/// Hands a scanned or opened contact card to Chat, which shows it in the New DM sheet. Nothing is
/// saved until the user confirms there, so a QR code cannot add or overwrite a contact on its own.
public enum ContactCardHandoff {
    static let pendingKey = "nighthawk.pendingContactCard"
    public static let pendingNotification = Notification.Name("nighthawk.pendingContactCardAvailable")

    /// Holds `raw` for the New DM sheet and tells Home to open it.
    public static func offer(_ raw: String, defaults: UserDefaults = .standard) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        defaults.set(trimmed, forKey: pendingKey)
        NotificationCenter.default.post(name: pendingNotification, object: nil)
    }

    /// The card waiting for confirmation, removed as it is read.
    public static func take(defaults: UserDefaults = .standard) -> String? {
        let value = defaults.string(forKey: pendingKey)?.trimmingCharacters(in: .whitespacesAndNewlines)
        defaults.removeObject(forKey: pendingKey)
        guard let value, !value.isEmpty else { return nil }
        return value
    }

    /// Drops a card nobody confirmed (wallet wipe).
    public static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: pendingKey)
    }
}
