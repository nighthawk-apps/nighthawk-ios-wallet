//
//  FontTests.swift
//  stealthTests
//
//  A wrong font name shows a substitute font in SwiftUI and used to crash the
//  amount field on the Send screen.
//

import Generated
import UIKit
import XCTest

final class FontTests: XCTestCase {
    func testEveryFontLoadsUnderItsName() {
        FontFamily.registerAllCustomFonts()
        for font in FontFamily.allCustomFonts {
            XCTAssertEqual(UIFont(name: font.name, size: 20)?.fontName, font.name)
        }
    }
}
