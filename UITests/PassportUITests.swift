// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import XCTest

/// Stamping on the Passport tab works, and a stamped airport opens its sheet instead of losing the
/// stamp. A dot on the map finds its airport: on a wide
/// screen the map sits beside the list and the list scrolls to the row; on a phone the row shows
/// under the map, ready to stamp. Export stamps as CSV opens the Files picker. AppModelTests
/// covers stamps being saved and reloaded, and the CSV's contents.
@MainActor
final class PassportUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testStampAndTheMapFindsAnAirport() {
        let app = XCUIApplication.cardinal()
        let row = app.buttons["airport-KHEF"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(row.value as? String, "not stamped")
        row.tap()
        XCTAssertEqual(row.value as? String, "stamped")

        row.tap()
        let remove = app.buttons["remove-stamp"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5), "a stamped airport opens its sheet")
        remove.tap()
        XCTAssertEqual(row.value as? String, "not stamped")

        // The map. Tangier Island is the last region's first field, far down the list.
        let mapButton = app.navigationBars.buttons["Map"]
        let narrow = mapButton.waitForExistence(timeout: 3)
        if narrow { mapButton.tap() }
        let tangier = app.buttons["airport-KTGI"]
        if !narrow { XCTAssertFalse(tangier.exists && tangier.isHittable, "Tangier Island starts off screen") }
        let pin = app.descendants(matching: .any)["pin-KTGI"]
        XCTAssertTrue(pin.waitForExistence(timeout: 5), "the map shows Tangier Island's dot")
        app.waitUntilStill(pin)
        pin.tap()
        XCTAssertTrue(tangier.waitForExistence(timeout: 3), "the dot finds Tangier Island")
        XCTAssertTrue(tangier.wait(for: \.isHittable, toEqual: true, timeout: 3), "Tangier Island's row is on screen")
        tangier.tap()
        XCTAssertEqual(tangier.value as? String, "stamped", "the found row stamps like any other")
        if narrow { app.navigationBars.buttons["Done"].tap() }

        app.openTab("Settings")
        let csv = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Export stamps as CSV'")).firstMatch
        app.assertFilesPickerOpens(csv, for: "the CSV")
    }
}
