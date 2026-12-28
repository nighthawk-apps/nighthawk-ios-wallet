//
//  DrkAmountTests.swift
//  stealthTests
//
//  Tests for DarkFi atomic DrkAmount formatting and decimal parsing (8 display decimals).
//

import Utils
import XCTest

final class DrkAmountTests: XCTestCase {
    func testFormattedDrkAndInputDecimalString() {
        let oneDrk: DrkAmount = 100_000_000
        XCTAssertEqual(oneDrk.inputDecimalString(), "1")
        XCTAssertEqual(oneDrk.decimalValue, NSDecimalNumber(string: "1"))

        let fractional: DrkAmount = 123_456_789
        XCTAssertEqual(fractional.inputDecimalString(), "1.23456789")

        let tiny: DrkAmount = 1
        XCTAssertEqual(tiny.inputDecimalString(), "0.00000001")

        let zero: DrkAmount = 0
        XCTAssertEqual(zero.inputDecimalString(), "0")
    }

    func testFromDecimalStringRoundTrip() {
        XCTAssertEqual(DrkAmount.fromDecimalString("1"), 100_000_000)
        XCTAssertEqual(DrkAmount.fromDecimalString("0.5", separator: "."), 50_000_000)
        XCTAssertEqual(DrkAmount.fromDecimalString("0.00000001", separator: "."), 1)
        XCTAssertEqual(DrkAmount.from(decimalString: "2.25"), 225_000_000)
        XCTAssertNil(DrkAmount.fromDecimalString("not-a-number"))
    }

    /// The keypad of a German or Arabic iPhone types "7,25" or "٧٫٢٥".
    func testAmountsTypedInOtherRegions() {
        for (typed, separator) in [("7,25", ","), ("٧٫٢٥", "٫"), ("७.२५", ".")] {
            XCTAssertEqual(DrkAmount.fromDecimalString(typed, separator: separator), 725_000_000, typed)
        }
        XCTAssertEqual(DrkAmount.fromDecimalString("0,5", separator: ","), 50_000_000)
        XCTAssertEqual(DrkAmount.fromDecimalString("1,5", separator: ","), 150_000_000)
        XCTAssertEqual(DrkAmount.fromDecimalString("7,", separator: ","), 700_000_000)
        for wrong in ["1.000", "7.25", "1.000,5", "1,2,3", "12abc", "-1", "1e3", "", ",", "99999999999999999", "0,000000015"] {
            XCTAssertNil(DrkAmount.fromDecimalString(wrong, separator: ","), wrong)
        }
        // A thousands separator is not a decimal separator.
        XCTAssertNil(DrkAmount.fromDecimalString("1,000", separator: "."))
    }

    /// Payment links, blackhawk and `inputDecimalString()` use a dot. Run with
    /// `-testRegion DE` this fails when the phone's separator is used to read them.
    func testAmountsWithADotAreReadInEveryRegion() {
        for amount: DrkAmount in [1, 725_000_000, 150_000_000, 100_000_000] {
            XCTAssertEqual(DrkAmount.from(decimalString: amount.inputDecimalString()), amount)
        }
        XCTAssertNil(DrkAmount.from(decimalString: "7,25"))
    }

    func testAddingAndSubtractingAtomicDrkAmounts() {
        let amountA: DrkAmount = 100_000
        let amountB: DrkAmount = 200_000
        XCTAssertEqual(amountA + amountB, 300_000)
        XCTAssertEqual(amountB - amountA, 100_000)
        XCTAssertEqual(amountA - amountB, -100_000)
    }

    func testCustomDecimalsSupport() {
        let sixDecimals: DrkAmount = 1_500_000
        XCTAssertEqual(sixDecimals.inputDecimalString(decimals: 6), "1.5")
        XCTAssertEqual(DrkAmount.fromDecimalString("1.5", decimals: 6, separator: "."), 1_500_000)
    }
}
