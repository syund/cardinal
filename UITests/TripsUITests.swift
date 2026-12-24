// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import XCTest

/// The Trips tab shows a plan whose days can be copied and opened to their legs, and a pilot added on the Crew tab can sit
/// out. About shows the version and links to the privacy policy and the source code, which the App
/// Store and the license require. Save Backup to Files opens the Files picker. PlannerTests and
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
        XCTAssertTrue(app.alerts.firstMatch.disappears(within: 5), "Return closes the alert")
        app.openTab("Trips")

        let chips = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'flying-'"))
        XCTAssertTrue(chips.firstMatch.appears(within: 5))
        XCTAssertEqual(chips.count, 2, "Dana was added")
        chips.element(boundBy: 0).tap()
        XCTAssertEqual(chips.element(boundBy: 0).value as? String, "Not flying")
        chips.element(boundBy: 1).tap()
        // The message sits in the plan, below the crew: out of sight, and not yet loaded, on a short screen.
        app.scroll(to: app.staticTexts["Pick who's flying"])
        app.scroll(to: chips.element(boundBy: 0), towardTop: true)
        chips.element(boundBy: 0).tap()
        XCTAssertEqual(chips.element(boundBy: 0).value as? String, "Flying")

        app.scroll(to: app.buttons["copy-1"])
        XCTAssertFalse(
            app.descendants(matching: .any)["foreflight-1"].exists, "no ForeFlight button without ForeFlight installed")

        // A day's map opens full screen and closes again.
        app.buttons["map-1"].tap()
        XCTAssertTrue(app.navigationBars["Day 1"].appears(within: 5), "the map opens full screen")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["map-1"].appears(within: 5), "the map closes")

        // A day starts folded to its map and route; its legs are one tap away.
        let legs = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", #"[A-Z0-9]{3,4} → [A-Z0-9]{3,4}"#))
        let toggle = app.buttons["legs-1"]
        XCTAssertEqual(legs.count, 0, "legs start folded")
        XCTAssertEqual(toggle.label, "Show day 1's legs")
        toggle.tap()
        // They can open below the edge of a short screen, not yet loaded. The plan is the last list.
        if !legs.firstMatch.appears(within: 3) {
            app.collectionViews.element(boundBy: app.collectionViews.count - 1).swipeUp(velocity: .slow)
        }
        XCTAssertTrue(legs.firstMatch.appears(within: 5), "the legs show")
        XCTAssertEqual(toggle.label, "Hide day 1's legs")
        toggle.tap()
        XCTAssertTrue(legs.firstMatch.disappears(within: 5), "the legs fold away")

        app.openTab("Settings")
        let about = app.buttons["About Cardinal"]
        app.scroll(to: about)
        about.tap()
        app.scroll(to: app.descendants(matching: .any)["Privacy Policy"])
        app.scroll(to: app.descendants(matching: .any)["Source Code"])
        let version = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", #".*\d+\.\d+\.\d+ \(\d+\)"#))
        XCTAssertTrue(version.firstMatch.exists, "the version shows its build number")
        // On an iPhone Duo's cover screen the back button floats beside the page, outside the bar.
        let backInBar = app.navigationBars.buttons.firstMatch
        (backInBar.exists ? backInBar : app.buttons["BackButton"]).tap()

        app.assertFilesPickerOpens(app.buttons["export-json"], for: "the backup")
    }

    /// Side by side, the settings and the plan scroll separately. Neither moves the title or the
    /// other column, and both scroll bars run the same length of the screen.
    func testColumnsAndTheirScrollBarsStayLevel() throws {
        try XCTSkipIf(
            UIDevice.current.userInterfaceIdiom == .phone && !XCUIDevice.shared.folds, "this screen shows one list")
        let app = XCUIApplication.cardinal(["-initialTab", "trips", "-demoData", "YES"])
        // The width the app needs for two columns, so a wide screen that shows one list fails.
        try XCTSkipIf(app.windows.firstMatch.frame.width < 700, "this screen shows one list")
        let lists = app.collectionViews
        let settings = lists.element(boundBy: 0)
        let plan = lists.element(boundBy: 1)
        XCTAssertTrue(plan.appears(within: 5), "a wide screen shows two columns")
        let title = app.navigationBars["Trips"].staticTexts["Trips"]
        let titleFrame = title.frame

        let planTop = plan.cells.firstMatch.frame
        // On a busy Mac the first drag after launch can get lost.
        let settingsScroll = poll(within: 10) {
            dragPartway(settings)
            return scrollBar(of: settings).value as? String != "0%"
        }
        XCTAssertTrue(settingsScroll, "the settings scroll")
        XCTAssertEqual(title.frame, titleFrame, "the settings leave the title where it is")
        XCTAssertEqual(plan.cells.firstMatch.frame, planTop, "the settings leave the plan where it is")

        let settingsTop = settings.cells.firstMatch.frame
        dragPartway(plan)
        XCTAssertNotEqual(scrollBar(of: plan).value as? String, "0%", "the plan scrolls")
        XCTAssertEqual(title.frame, titleFrame, "the plan leaves the title where it is")
        XCTAssertEqual(settings.cells.firstMatch.frame, settingsTop, "the plan leaves the settings where they are")

        // A bar's frame is all the way it can travel, as iOS last reported it. iOS reports less of it
        // for a list at its top, and on a busy Mac can go on doing so until the list scrolls again.
        var bars: [CGRect] = []
        let areLevel = poll(within: 15) {
            bars = [settings, plan].map { scrollBar(of: $0).frame }
            if abs(bars[0].minY - bars[1].minY) <= 1 && abs(bars[0].maxY - bars[1].maxY) <= 1 { return true }
            for list in [settings, plan] { dragPartway(list) }
            return false
        }
        XCTAssertTrue(areLevel, "the scroll bars start and end level: \(bars)")
    }

    /// The title stays still over two columns and follows the list when there is one, also when an
    /// iPhone Duo folds while the app is open.
    func testTitleFollowsTheListAgainAfterFolding() throws {
        try XCTSkipUnless(XCUIDevice.shared.setHinge(open: true), "this device doesn't fold")
        let app = XCUIApplication.cardinal(["-initialTab", "trips", "-demoData", "YES"])
        let lists = app.collectionViews
        let title = app.navigationBars["Trips"].staticTexts["Trips"]
        _ = XCUIDevice.shared.setHinge(open: true)
        XCTAssertTrue(lists.element(boundBy: 1).appears(within: 10), "unfolded, there are two columns")
        _ = XCUIDevice.shared.setHinge(open: false)
        XCTAssertTrue(lists.element(boundBy: 1).disappears(within: 10), "folded, there is one list")
        XCTAssertTrue(title.exists)
        lists.firstMatch.swipeUp()
        XCTAssertTrue(title.disappears(within: 5), "the title scrolls away with the list")
    }

    /// On an iPad every tab's title is level with the tabs, the first time the tab opens and after; a
    /// second navigation bar in a tab would push it a row lower. Not checked on an iPhone, where iOS
    /// 27.3 opens a tab that has a search field with its title already small.
    func testTitlesStayLevelFromTabToTab() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the tabs are not beside the title")
        let app = XCUIApplication.cardinal(["-demoData", "YES"])
        var heights: [String: CGFloat] = [:]
        for tab in ["Museums", "Trips", "Crew", "Settings", "Passport"] {
            app.openTab(tab)
            heights[tab] = app.navigationBars[tab].staticTexts[tab].firstMatch.frame.midY
        }
        // Trips has opened before, so this is where its title belongs.
        app.openTab("Trips")
        let settled = app.navigationBars["Trips"].staticTexts["Trips"].firstMatch.frame.midY
        for (tab, height) in heights {
            XCTAssertEqual(height, settled, accuracy: 1, "the \(tab) title is level with the others")
        }
    }

    /// Scrolls a list a little and holds it, so it stops between its ends. A swipe can fling it to one.
    private func dragPartway(_ list: XCUIElement) {
        let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
        start.press(
            forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -90)), withVelocity: .default,
            thenHoldForDuration: 0.2)
    }

    private func scrollBar(of list: XCUIElement) -> XCUIElement {
        list.otherElements.matching(NSPredicate(format: "label BEGINSWITH 'Vertical scroll bar'")).firstMatch
    }
}
