// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import XCTest

/// Only the circle stamps on the Passport tab; the rest of a row stamps nothing, and a stamped
/// airport opens its sheet instead of losing the stamp. A dot on the map finds its airport: on a wide
/// screen the map sits beside the list and the list scrolls to the row; on a phone the row shows
/// under the map, ready to stamp. A new pilot is offered the passport scan, and the offer stays
/// after their first stamp by hand. Export Stamps as CSV opens the Files picker. AppModelTests
/// covers stamps being saved and reloaded, and the CSV's contents.
@MainActor
final class PassportUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testStampAndTheMapFindsAnAirport() {
        let app = XCUIApplication.cardinal(["-scanAvailability", "ready", "-showTips", "YES"])
        let scan = app.buttons["Scan Passport"]
        XCTAssertTrue(scan.appears(within: 5), "a new pilot is offered the scan")
        scan.tap()
        XCTAssertTrue(app.buttons["scan-photos"].appears(within: 5), "the scan opens")
        app.navigationBars["Scan Passport"].buttons["Cancel"].tap()

        let row = app.row("airport-KHEF")
        let circle = app.buttons["stamp-airport-KHEF"]
        app.scroll(to: row)
        XCTAssertEqual(row.value as? String, "not stamped")
        row.tap()
        XCTAssertEqual(row.value as? String, "not stamped", "the rest of the row stamps nothing")
        circle.tap()
        XCTAssertEqual(row.value as? String, "stamped")
        for (choice, value) in [("Undo Stamp KHEF", "not stamped"), ("Redo Stamp KHEF", "stamped")] {
            app.buttons["undo-menu"].tap()
            app.buttons[choice].tap()
            XCTAssertEqual(row.value as? String, value, choice)
        }
        // The offer stays after a first stamp by hand, at the top of the list.
        app.scroll(to: scan, towardTop: true)

        app.scroll(to: row)
        row.tap()
        let remove = app.buttons["remove-stamp"]
        XCTAssertTrue(remove.appears(within: 5), "a stamped airport opens its sheet")
        remove.tap()
        XCTAssertEqual(row.value as? String, "not stamped")

        // The map. Tangier Island is the last region's first field, far down the list.
        let mapButton = app.buttons["Map"].firstMatch
        let narrow = mapButton.appears(within: 3)
        if narrow { mapButton.tap() }
        let tangier = app.row("airport-KTGI")
        if !narrow { XCTAssertFalse(app.isOnScreen(tangier), "Tangier Island starts off screen") }
        let pin = app.descendants(matching: .any)["pin-KTGI"]
        XCTAssertTrue(pin.appears(within: 5), "the map shows Tangier Island's dot")
        app.waitUntilStill(pin)
        pin.tap()
        XCTAssertTrue(tangier.appears(within: 3), "the dot finds Tangier Island")
        XCTAssertTrue(app.waitUntilOnScreen(tangier), "all of Tangier Island's row is on screen")
        app.buttons["stamp-airport-KTGI"].tap()
        XCTAssertEqual(tangier.value as? String, "stamped", "the found row stamps like any other")
        if narrow { app.navigationBars.buttons["Done"].tap() }

        app.openTab("Settings")
        let csv = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Export Stamps as CSV'")).firstMatch
        app.assertFilesPickerOpens(csv, for: "the CSV")
    }

    /// The Passport tab holds everything a level takes: the seminar and the fly-in are counted on its
    /// card, and its museums are a tap from its airports. A search looks through both, whichever is
    /// shown, and a dot it faded brings back the list that has the place.
    func testMuseumsCountsAndASearchOverBoth() {
        let app = XCUIApplication.cardinal()
        let seminar = app.row("seminar")
        app.scroll(to: seminar)
        XCTAssertEqual(seminar.value as? String, "0")
        // The plus is at the row's trailing edge; accessibility shows the row as one element.
        seminar.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5)).withOffset(CGVector(dx: -23, dy: 0)).tap()
        XCTAssertEqual(seminar.value as? String, "1", "the seminar is counted")

        let museums = app.buttons["Museums"].firstMatch
        app.scroll(to: museums)
        XCTAssertTrue(app.buttons["sort-menu"].exists, "the airports can be sorted")
        museums.tap()
        XCTAssertTrue(app.buttons["sort-menu"].disappears(within: 3), "the museums have one order")
        let udvar = app.row("museum-udvar")
        app.scroll(to: udvar)
        app.buttons["stamp-museum-udvar"].tap()
        XCTAssertEqual(udvar.value as? String, "stamped")

        let needed = app.row("museums-needed")
        app.scroll(to: needed, towardTop: true)
        XCTAssertTrue(needed.label.contains("1 of 4"), "the stamp counts toward the level: \(needed.label)")

        app.buttons["Airports"].firstMatch.tap()
        let field = app.searchFields.firstMatch
        field.tap()
        field.typeText("Hampton")
        XCTAssertTrue(app.row("airport-KPVG").appears(within: 5), "the search finds an airport")
        XCTAssertTrue(app.row("museum-airpwr").exists, "and a museum, with the airports picked")

        let pin = app.descendants(matching: .any)["pin-udvar"]
        guard pin.exists else { return }  // The map is a tap away on a phone.
        app.waitUntilStill(pin)
        // Its label hangs below the pin, and the middle of the two is nearer to Manassas.
        pin.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: 14)).tap()
        XCTAssertTrue(app.waitUntilOnScreen(udvar, timeout: 5), "a faded museum's dot finds its row")
    }
}
