//
//  SendOutcome.swift
//  Models
//

import Foundation

public enum SendOutcome {
    /// The core says so in its error when the connection ended after the transaction was handed over.
    /// To send again at once could pay twice.
    public static func mayStillLand(_ errorMessage: String?) -> Bool {
        errorMessage?.localizedCaseInsensitiveContains("may still go through") ?? false
    }
}
