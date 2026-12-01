//
//  RecoveryFlowTests.swift
//  stealthTests
//
//  Created by Francisco Gindre on 10/29/21.
//

import XCTest
import Models
@testable import stealth_testnet

class RecoveryPhraseBackupTests: XCTestCase {
    func testGiven24WordsBIP39ChunkItIntoQuarters() throws {
        let words = [
            "bring", "salute", "thank",
            "require", "spirit", "toe",
            // second chunk
            "boil", "hill", "casino",
            "trophy", "drink", "frown",
            // third chunk
            "bird", "grit", "close",
            "morning", "bind", "cancel",
            // Fourth chunk
            "daughter", "salon", "quit",
            "pizza", "just", "garlic"
        ]
        let phrase = RecoveryPhrase(words: words.map { $0.redacted })

        let chunks = phrase.toGroups()

        XCTAssertEqual(chunks.count, 4)
        XCTAssertEqual(chunks[0].startIndex, 1)
        XCTAssertEqual(chunks[0].words, ["bring", "salute", "thank", "require", "spirit", "toe"].map { $0.redacted })
        XCTAssertEqual(chunks[1].startIndex, 7)
        XCTAssertEqual(chunks[2].startIndex, 13)
        XCTAssertEqual(chunks[3].startIndex, 19)
    }

    func test22WordPhraseKeepsTheFinalWord() {
        let words = (1...22).map { "word\($0)long" }
        let phrase = RecoveryPhrase(words: words.map { $0.redacted })
        let chunks = phrase.toGroups(groupSizeOverride: 3)

        let shown = chunks.flatMap(\.words).map(\.data)
        XCTAssertEqual(shown.count, 22)
        XCTAssertEqual(shown.last, "word22long")
        XCTAssertEqual(chunks.last?.words.count, 1)
    }
}
