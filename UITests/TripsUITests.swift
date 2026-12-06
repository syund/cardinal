// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import XCTest

/// The Trips tab shows a plan whose days can be copied, and a pilot added on the Crew tab can sit
/// out. About shows the version and links to the privacy policy and the source code, which the App
/// Store and the license require. Save backup to Files opens the Files picker. PlannerTests and
/// AppModelTests cover the plans, who is flying, and the backup's name and contents.
@MainActor
final class TripsUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testPlanShowsDaysPilotsCanSitOutAndAboutAndBackupOpen() {
        let app = XCUIApplication.cardinal(["-initialTab", "crew"])
        app.buttons["add-pilot"].tap()
        // Return adds, as the Add button does. On iOS 27 XCTest sometimes takes the app's own alert
        // for an interruption and closes it with Cancel before a tap on Add lands.
        app.alerts.textFields.firstMatch.typeText("Dana\n")
        XCTAssertTrue(app.alerts.firstMatch.wait(for: \.exists, toEqual: false, timeout: 5), "Return closes the alert")
        app.openTab("Trips")

        let chips = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'flying-'"))
        XCTAssertTrue(chips.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(chips.count, 2, "Dana was added")
        chips.element(boundBy: 0).tap()
        XCTAssertEqual(chips.element(boundBy: 0).value as? String, "Not flying")
        chips.element(boundBy: 1).tap()
        XCTAssertTrue(app.staticTexts["Pick who's flying"].waitForExistence(timeout: 5))
        chips.element(boundBy: 0).tap()
        XCTAssertEqual(chips.element(boundBy: 0).value as? String, "Flying")

        app.scroll(to: app.buttons["copy-1"])
        XCTAssertFalse(
            app.descendants(matching: .any)["foreflight-1"].exists, "no ForeFlight button without ForeFlight installed")

        app.openTab("Settings")
        let about = app.buttons["About Cardinal"]
        app.scroll(to: about)
        about.tap()
        app.scroll(to: app.descendants(matching: .any)["Privacy policy"])
        app.scroll(to: app.descendants(matching: .any)["Source code"])
        let version = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", #".*\d+\.\d+\.\d+ \(\d+\)"#))
        XCTAssertTrue(version.firstMatch.exists, "the version shows its build number")
        app.navigationBars.buttons.firstMatch.tap()

        app.assertFilesPickerOpens(app.buttons["export-json"], for: "the backup")
    }
}
