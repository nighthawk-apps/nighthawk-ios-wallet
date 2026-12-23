//
//  Date+Readable.swift
//  stealth
//
//  Created by Lukáš Korba on 12.05.2022.
//

import Foundation

extension Date {
    /// Shown next to the label "Time (UTC)".
    public static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy/MM/dd HH:mm:ss"
        return formatter
    }()

    public static let humanReadableFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()

    public func timestamp() -> String {
        Date.timestampFormatter.string(from: self)
    }

    public func asHumanReadable() -> String {
        return Date.humanReadableFormatter.string(from: self)
    }
}
