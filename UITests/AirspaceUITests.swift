// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import XCTest

/// The airspace switches, the altitude, the departure and its winds, the units and the home field
/// are wired up on the Trips and Settings screens. What the planner does with them is tested in
/// the package.
@MainActor
final class AirspaceUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testSwitchesAltitudeAndDepartureAreWiredUp() {
        let app = XCUIApplication.cardinal(["-initialTab", "trips", "-demoWinds", "YES"])
        let restricted = app.switches["plan-avoid-restricted"]
        let moas = app.switches["plan-avoid-moas"]
        app.scroll(to: moas)
        XCTAssertEqual(restricted.value as? String, "1", "both switches start on")
        XCTAssertEqual(moas.value as? String, "1")
        let everyAltitude = app.staticTexts.matching(NSPredicate(format: "label == 'At all altitudes'"))
        XCTAssertEqual(everyAltitude.count, 2, "with no altitude set, both kinds are avoided at all of them")

        // A tap while the list is still settling can miss, so wait for it to stop and tap again if it did.
        app.waitUntilStill(moas)
        for _ in 0..<3 where (moas.value as? String) != "0" {
            moas.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
            let deadline = Date().addingTimeInterval(3)
            while (moas.value as? String) != "0", Date() < deadline {
                RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            }
        }
        XCTAssertEqual(moas.value as? String, "0", "tapping a switch turns it off")
        XCTAssertEqual(restricted.value as? String, "1", "the switches are separate")
        XCTAssertEqual(everyAltitude.count, 1, "a switch that is off no longer says what it avoids")

        // The altitudes and departure live under the speed and fuel settings.
        // The group's identifier covers its rows too while it is open, so find it and them by label.
        let pace = app.showing("Speed, fuel, altitude, and timing")
        app.scroll(to: pace)
        // A wide screen starts with them open, and a tap would close them.
        if !app.staticTexts["Airspeed"].exists { pace.tap() }
        let altitude = app.textFields.matching(NSPredicate(format: "placeholderValue == 'Optional'")).firstMatch
        // Rows load as they scroll into view, and the first altitude sits below the other four.
        var drags = 0
        while !(altitude.exists && altitude.isHittable), drags < 12 {
            app.collectionViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
                .press(
                    forDuration: 0.05,
                    thenDragTo: app.collectionViews.firstMatch.coordinate(
                        withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)))
            drags += 1
        }
        XCTAssertTrue(altitude.exists && altitude.isHittable, "the altitude rows are under the speed and fuel settings")
        altitude.tap()
        altitude.typeText("6500")
        // A tap while Done is still sliding in with the keyboard can miss, so tap again if it did.
        let done = app.buttons["Done"]
        for _ in 0..<3 where done.exists {
            done.tap()
            _ = done.disappears(within: 3)
        }
        XCTAssertFalse(done.exists, "Done puts the keyboard away")
        // The way west shows the altitude it takes until it has its own.
        let west = app.textFields.matching(NSPredicate(format: "placeholderValue IN {'6,500', '6500'}")).firstMatch
        app.scroll(to: west)
        west.tap()
        west.typeText("5500")
        for _ in 0..<3 where done.exists {
            done.tap()
            _ = done.disappears(within: 3)
        }
        // The heading that sums the settings up can be off the top of the list by now.
        app.scroll(to: app.showing("5,500\u{a0}ft west"), towardTop: true)
        // The switches are back up the list, and rows load as they scroll into view.
        let effect = app.showing("Between 5,500\u{a0}ft and 6,500\u{a0}ft")
        var swipes = 0
        while !effect.exists, swipes < 12 {
            app.collectionViews.firstMatch.swipeDown()
            swipes += 1
        }
        XCTAssertTrue(effect.exists, "the altitudes say which areas are avoided")

        let add = app.buttons["Departure time, Not set"]
        // Back down the list: the row loads when it scrolls into view.
        drags = 0
        while !add.exists, drags < 12 {
            let list = app.collectionViews.firstMatch
            list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
                .press(forDuration: 0.05, thenDragTo: list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)))
            drags += 1
        }
        XCTAssertTrue(add.exists, "a departure can be added")
        add.tap()
        // The rows below the departure can start under the bottom of the screen.
        let remove = app.buttons["Remove Departure Time"]
        app.scroll(to: remove)
        let status = app.staticTexts["wind-status"]
        app.scroll(to: status)
        XCTAssertTrue(
            poll(within: 15) { status.exists && status.label.hasPrefix("Winds at") }, "the forecast arrives")
        app.scroll(to: remove, towardTop: true)
        remove.tap()
        XCTAssertTrue(add.appears(within: 5), "the departure is gone")
        XCTAssertTrue(status.disappears(within: 5), "no departure, no winds row")
    }

    func testUnitsChangeWhatEveryScreenShows() {
        let app = XCUIApplication.cardinal(["-initialTab", "settings", "-demoData", "YES"])
        let distance = app.buttons["unit-distance"]
        app.scroll(to: distance)
        XCTAssertFalse(app.buttons["unit-reset"].exists, "the FAA's units start selected")
        distance.tap()
        let kilometers = app.buttons["Kilometers (km)"]
        XCTAssertTrue(kilometers.appears(within: 5), "the menu opens")
        // The keyboard takes a moment to slide in, and a quick tap gets in before it.
        XCTAssertFalse(poll(within: 2) { app.keyboards.count > 0 }, "no keyboard comes up over the menu")
        kilometers.tap()
        // The open menu is a list too, and the one a scroll would find.
        XCTAssertTrue(poll(within: 5) { distance.label.contains("km") || !kilometers.exists }, "the menu closes")
        // A change offers the way back, below the last unit.
        app.scroll(to: app.buttons["unit-reset"])
        app.openTab("Trips")
        // A day's totals show kilometers. The plan's rows load as they scroll into view.
        app.scroll(to: app.showing("km ·"))
    }

    func testAnyAirportCanBeHome() {
        let app = XCUIApplication.cardinal(["-initialTab", "settings"])
        let field = app.buttons["home-field"]
        app.scroll(to: field)
        field.tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.appears(within: 5))
        search.tap()
        search.typeText("college park")
        let result = app.buttons["home-KCGS"]
        XCTAssertTrue(result.appears(within: 5), "an airport outside the program is found")
        result.tap()
        XCTAssertTrue(app.buttons["home-field"].appears(within: 5))
        XCTAssertTrue(app.staticTexts["KCGS — College Park"].exists, "it is the home field now")
    }
}
