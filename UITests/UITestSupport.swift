// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

// UI tests check that the screens are wired up: what a person taps reaches the model and what
// they see comes back. The rules behind them (levels, the planner, import plans, persistence) are
// tested much faster in Tests/ and Packages/CardinalCore/Tests. Launching the app is the slowest
// step, so each test covers one journey with as few launches as it needs. In UI-test mode the app
// runs without animations.

import XCTest

extension XCUIApplication {
    /// Launches Cardinal in UI-test mode, with a fresh logbook. The device is held upright unless
    /// the tests run with UI_ORIENTATION=landscape (TEST_RUNNER_UI_ORIENTATION=landscape for
    /// xcodebuild), which turns an iPad on its side; the iPhone app is upright only.
    static func cardinal(_ arguments: [String] = []) -> XCUIApplication {
        let landscape = ProcessInfo.processInfo.environment["UI_ORIENTATION"] == "landscape"
        XCUIDevice.shared.orientation = landscape ? .landscapeLeft : .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "YES"] + arguments
        app.launch()
        return app
    }

    /// Opens a tab and waits for its screen, which is titled with the tab's name. On iPad the tabs
    /// float at the top of the screen, and accessibility shows them as plain buttons rather than a
    /// tab bar; iPadOS 18 doesn't mark the open one as selected.
    func openTab(_ tab: String) {
        let button = UIDevice.current.userInterfaceIdiom == .pad ? buttons[tab].firstMatch : tabBars.buttons[tab]
        button.tap()
        XCTAssertTrue(navigationBars[tab].waitForExistence(timeout: 10), "the \(tab) tab opens")
    }

    /// Scrolls the screen's list up until all of `element` is on screen. Lists load rows as they
    /// scroll into view, and how many fit depends on the screen: an iPad mini in portrait shows
    /// three under its map. Each step drags the list, not the middle of the screen, which can be
    /// that map, by half its height and holds before lifting, so the list stops there; a swipe
    /// flings it on and can carry the element past.
    func scroll(to element: XCUIElement) {
        let list = collectionViews.firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 5), "the screen shows a list")
        _ = element.waitForExistence(timeout: 2)
        let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        let end = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
        var steps = 0
        while !isOnScreen(element), steps < 30 {
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0.2)
            steps += 1
        }
        XCTAssertTrue(isOnScreen(element), "\(element) is on screen")
    }

    /// Whether all of `element` is on screen. An element with a sliver on screen counts as
    /// hittable, but a tap there can land on the screen's edge and do nothing. `exists` answers at
    /// once; asking whether a missing element is hittable retries for about two seconds.
    func isOnScreen(_ element: XCUIElement) -> Bool {
        element.exists && element.isHittable && windows.firstMatch.frame.contains(element.frame)
    }

    /// Waits up to `timeout` seconds for all of `element` to be on screen.
    func waitUntilOnScreen(_ element: XCUIElement, timeout: TimeInterval = 3) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !isOnScreen(element) {
            if Date() > deadline { return false }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return true
    }

    /// Waits until `element` stops moving, as a map's dots do while the map settles on its region.
    /// A tap goes to where the element was when the tap was asked for.
    func waitUntilStill(_ element: XCUIElement, timeout: TimeInterval = 5) {
        let deadline = Date().addingTimeInterval(timeout)
        var frame = element.frame
        while Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
            if element.frame == frame { return }
            frame = element.frame
        }
        XCTFail("\(element) is still moving after \(timeout) seconds")
    }

    /// Taps `button` on the Settings tab and checks that the Files picker opens to save `file`. The
    /// picker belongs to iOS and its buttons differ by version and by the folder it opens in, so
    /// the test can't close it reliably: call this last.
    func assertFilesPickerOpens(_ button: XCUIElement, for file: String) {
        scroll(to: button)
        button.tap()
        // Which of the picker's elements accessibility can see depends on the iOS version and the
        // folder it opens in: its filename field, the file's name, or only its Save (iOS 26) or
        // Move (iOS 18) button.
        let signs = "identifier BEGINSWITH 'DOCPicker.' OR value BEGINSWITH 'Cardinal-' OR label IN {'Save', 'Move'}"
        let picker = descendants(matching: .any).matching(NSPredicate(format: signs)).firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 30), "the Files picker opens to save \(file)")
    }

    /// The first element whose label contains `text`.
    func showing(_ text: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
}
