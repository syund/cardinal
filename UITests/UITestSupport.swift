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
    /// Launches Cardinal in UI-test mode, with a fresh logbook.
    static func cardinal(_ arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "YES"] + arguments
        app.launch()
        return app
    }

    func openTab(_ tab: String) {
        let button = tabBars.buttons[tab]
        button.tap()
        XCTAssertTrue(button.wait(for: \.isSelected, toEqual: true, timeout: 10), "the \(tab) tab opens")
    }

    /// Swipes up until `element` can be tapped. Lists load rows as they scroll into view. `exists`
    /// answers at once; asking whether a missing element is hittable retries for about two seconds.
    func scroll(to element: XCUIElement) {
        var swipes = 0
        while !(element.exists && element.isHittable), swipes < 10 {
            swipeUp()
            swipes += 1
        }
        XCTAssertTrue(element.isHittable, "\(element) is on screen")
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
