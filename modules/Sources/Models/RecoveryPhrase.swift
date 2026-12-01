//
//  RecoveryPhrase.swift
//  stealth
//
//  Created by Lukáš Korba on 12.05.2022.
//

import Foundation
import Utils

public enum RecoveryPhraseError: Error {
    /// This error is thrown then the Recovery Phrase can't be generated
    case unableToGeneratePhrase
}

public struct RecoveryPhrase: Equatable, Redactable {
    public struct Group: Hashable {
        public var startIndex: Int
        public var words: [RedactableString]
    }

    public let words: [RedactableString]

    public let groupSize = 6

    public init(words: [RedactableString]) {
        self.words = words
    }

    public func toGroups(groupSizeOverride: Int? = nil) -> [Group] {
        let internalGroupSize = groupSizeOverride ?? groupSize
        guard internalGroupSize > 0 else { return [] }
        // Keep a short final group. Integer division used to drop word 22
        // when the phrase was shown in rows of 3.
        return words.chunked(into: internalGroupSize).enumerated().map { index, chunk in
            Group(startIndex: index * internalGroupSize + 1, words: chunk)
        }
    }

    public func toString() -> RedactableString {
        let result = words
            .map { $0.data }
            .joined(separator: " ")
        return result.redacted
    }
}

extension RecoveryPhrase {
    public static let testPhrase = [
        // 1
        "bring", "salute", "thank",
        "require", "spirit", "toe",
        // 7
        "boil", "hill", "casino",
        "trophy", "drink", "frown",
        // 13
        "bird", "grit", "close",
        "morning", "bind", "cancel",
        // 19
        "daughter", "salon", "quit",
        "pizza", "just", "garlic"
    ]

    public static let placeholder = RecoveryPhrase(words: testPhrase.map { $0.redacted })
    public static let empty = RecoveryPhrase(words: [])
}

extension RecoveryPhrase.Group {
    /// Returns an array of words where the word at the missing index will be an empty string
    func words(with missingIndex: Int) -> [RedactableString] {
        assert(missingIndex >= 0)
        assert(missingIndex < self.words.count)

        var wordsApplyingMissing = self.words

        wordsApplyingMissing[missingIndex] = "".redacted

        return wordsApplyingMissing
    }
}
