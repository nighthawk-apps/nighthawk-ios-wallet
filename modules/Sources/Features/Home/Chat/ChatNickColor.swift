//
//  ChatNickColor.swift
//  stealth
//
//  Peer nick hues shared with Android ChatChrome. Light and Paper use the
//  dark ink set so names stay readable on white. Dark themes keep the
//  bright slate set.
//

import Generated
import Models
import SwiftUI

enum ChatNickColor {
    private static let darkPeers: [Color] = [
        rgb(0x7D, 0xAD, 0xB9),
        rgb(0x7A, 0xA3, 0xF3),
        rgb(0x9B, 0xBD, 0xCF),
        rgb(0x9D, 0xEA, 0x79),
        rgb(0xA8, 0xB2, 0xBD),
        rgb(0x9C, 0x57, 0x76),
        rgb(0x4F, 0x87, 0x99),
        rgb(0xC5, 0xCE, 0xD6)
    ]

    private static let lightPeers: [Color] = [
        rgb(0x1F, 0x5F, 0x72),
        rgb(0x1D, 0x4E, 0xD8),
        rgb(0x2B, 0x54, 0x6A),
        rgb(0x1E, 0x6F, 0x3D),
        rgb(0x3E, 0x4C, 0x59),
        rgb(0x7A, 0x28, 0x52),
        rgb(0x23, 0x5A, 0x6C),
        rgb(0x47, 0x54, 0x67)
    ]

    static func foreground(sender: String, isOutgoing: Bool, theme: NighthawkSetting.Theme) -> Color {
        if sender.compare("System", options: .caseInsensitive) == .orderedSame {
            return Asset.Colors.Nighthawk.textMuted.color
        }
        if isOutgoing {
            return theme.primaryAccentColor
        }
        let palette = theme.colorScheme == .light ? lightPeers : darkPeers
        return palette[index(sender)]
    }

    /// Same 32-bit hash as Android `ChatChrome.peerNickIndex`.
    static func index(_ nick: String) -> Int {
        var hash: UInt32 = 0
        for unit in nick.lowercased().utf16 {
            hash = (hash &* 31 &+ UInt32(unit)) & 0x7FFF_FFFF
        }
        return Int(hash % 8)
    }

    private static func rgb(_ red: Double, _ green: Double, _ blue: Double) -> Color {
        Color(red: red / 255, green: green / 255, blue: blue / 255)
    }
}
