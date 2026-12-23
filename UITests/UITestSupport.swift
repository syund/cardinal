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

/// Whether `condition` holds within `seconds`. It looks at once, then after 0.2 seconds, then less and
/// less often, up to once a second, which is how often XCTest's own waits look and why no test uses
/// those: they first look after a full second. Looking more often than this slows a busy Mac.
@MainActor
func poll(within seconds: TimeInterval, until condition: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(seconds)
    var pause: TimeInterval = 0.2
    while !condition() {
        let left = deadline.timeIntervalSinceNow
        if left <= 0 { return false }
        RunLoop.current.run(until: Date().addingTimeInterval(min(pause, left)))
        pause = min(pause * 1.5, 1)
    }
    return true
}

extension XCUIElement {
    /// Whether the element exists within `seconds`; see `poll`.
    func appears(within seconds: TimeInterval) -> Bool { poll(within: seconds) { exists } }

    /// Whether the element is gone within `seconds`; see `poll`.
    func disappears(within seconds: TimeInterval) -> Bool { poll(within: seconds) { !exists } }
}

extension XCUIDevice {
    /// Whether this is an iPhone Duo; see `setHinge`.
    var folds: Bool {
        #if compiler(>=6.4.4)
            return hinge != nil
        #else
            return false
        #endif
    }

    /// Folds or unfolds an iPhone Duo. False on any other device, and in a build made with an Xcode
    /// before 27.3 (Swift 6.4.4), whose SDK has no hinge.
    func setHinge(open: Bool) -> Bool {
        #if compiler(>=6.4.4)
            guard let hinge else { return false }
            hinge.angle = open ? .pi : 0
            return true
        #else
            return false
        #endif
    }
}

extension XCUIApplication {
    /// Launches Cardinal in UI-test mode, with a fresh logbook. The device is held upright unless
    /// the tests run with UI_ORIENTATION=landscape (TEST_RUNNER_UI_ORIENTATION=landscape for
    /// xcodebuild), which turns an iPad on its side; the iPhone app is upright only. An iPhone Duo is
    /// folded, so the app starts on its cover screen, unless the tests run with UI_HINGE=open, which
    /// unfolds it first.
    static func cardinal(_ arguments: [String] = []) -> XCUIApplication {
        let environment = ProcessInfo.processInfo.environment
        let landscape = environment["UI_ORIENTATION"] == "landscape"
        XCUIDevice.shared.orientation = landscape ? .landscapeLeft : .portrait
        if XCUIDevice.shared.setHinge(open: environment["UI_HINGE"] == "open") { sleep(3) }
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "YES"] + arguments
        app.launch()
        return app
    }

    /// Opens a tab and waits for its screen, which is titled with the tab's name. On iPad the tabs
    /// float at the top of the screen, and on an iPhone Duo they run down beside its content;
    /// accessibility shows both as plain buttons rather than a tab bar. iPadOS 18 doesn't mark the
    /// open one as selected.
    func openTab(_ tab: String) {
        let onTabBar = UIDevice.current.userInterfaceIdiom != .pad && tabBars.firstMatch.exists
        let button = onTabBar ? tabBars.buttons[tab] : buttons[tab].firstMatch
        button.tap()
        XCTAssertTrue(navigationBars[tab].appears(within: 10), "the \(tab) tab opens")
    }

    /// Scrolls the screen's list until all of `element` is on screen: up, or back down to the top of
    /// the list with `towardTop`, for an element above where the list stands. Lists load rows as they
    /// scroll into view, and how many fit depends on the screen: an iPad mini in portrait shows
    /// three under its map. Once the element is loaded, its place says which way to go. Each step
    /// drags the list, not the middle of the screen, which can be that map, by half its height and
    /// holds before lifting, so the list stops there; a swipe flings it on and can carry the element
    /// past.
    func scroll(to element: XCUIElement, towardTop: Bool = false) {
        let list = collectionViews.firstMatch
        // Once the list has rows, one that isn't there is out of sight and won't come by waiting.
        XCTAssertTrue(list.cells.firstMatch.appears(within: 5), "the screen shows a list")
        _ = element.appears(within: 0.5)
        let low = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        let high = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
        var steps = 0
        while !isOnScreen(element), steps < 30 {
            let isAbove = element.exists ? element.frame.midY < list.frame.midY : towardTop
            (isAbove ? high : low).press(
                forDuration: 0.05, thenDragTo: isAbove ? low : high, withVelocity: .default, thenHoldForDuration: 0.2)
            steps += 1
        }
        XCTAssertTrue(isOnScreen(element), "\(element) is on screen")
    }

    /// Whether all of `element` is on screen and clear of the bars. An element with a sliver on screen,
    /// or one that shows through a bar, counts as hittable, but a tap there can land on the screen's
    /// edge or the bar and do nothing. `exists` answers at once; asking whether a missing element is
    /// hittable retries for about two seconds.
    func isOnScreen(_ element: XCUIElement) -> Bool {
        guard element.exists, element.isHittable else { return false }
        let frame = element.frame
        guard windows.firstMatch.frame.contains(frame),
            !navigationBars.allElementsBoundByIndex.contains(where: { $0.frame.intersects(frame) })
        else { return false }
        // A full-screen map covers the tab bar, which is then in nobody's way.
        let tabs = tabBars.firstMatch
        return !(tabs.exists && tabs.frame.intersects(frame) && tabs.buttons.firstMatch.isHittable)
    }

    /// Whether all of `element` is on screen within `timeout` seconds.
    func waitUntilOnScreen(_ element: XCUIElement, timeout: TimeInterval = 3) -> Bool {
        poll(within: timeout) { isOnScreen(element) }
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
        XCTAssertTrue(picker.appears(within: 30), "the Files picker opens to save \(file)")
    }

    /// An airport's or museum's row. It is a button only where a tap on it does something.
    func row(_ id: String) -> XCUIElement { descendants(matching: .any)[id].firstMatch }

    /// The first element whose label contains `text`.
    func showing(_ text: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
}
