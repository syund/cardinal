// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import XCTest

/// Runs Xcode's accessibility audit (labels, hit areas, traits, clipped text) on every tab as it opens,
/// on the passport's museums, on a trip day with its legs, and on the first-launch notice, at the default text size and at the
/// largest. It runs on an iPhone, the narrowest screen.
///
/// Some of its checks misjudge this app, so they are left out:
/// - Contrast: it measures text over the theme's scenery. `Tools/check_contrast.py` checks every color.
/// - Dynamic Type support: it flags navigation bars, which show the large content viewer instead.
/// - The hit area of a map pin: a tap on the map picks the pin nearest to it, however small the pin is.
/// - The hit area of a map's "Legal" link, which MapKit draws.
/// - The hit area of text, which counts when it can be selected, such as a day's route. The Copy
///   button under the route does the same.
@MainActor
final class AccessibilityAuditTests: XCTestCase {
    private static let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    override func setUpWithError() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "runs on an iPhone")
    }

    func testEveryTab() throws { try auditTabs([]) }
    func testEveryTabWithTheLargestText() throws { try auditTabs(Self.largest) }
    func testTripDay() throws { try auditDay([]) }
    func testTripDayWithTheLargestText() throws { try auditDay(Self.largest) }
    func testUseNotice() throws { try auditNotice([]) }
    func testUseNoticeWithTheLargestText() throws { try auditNotice(Self.largest) }

    private func auditTabs(_ arguments: [String]) throws {
        let app = XCUIApplication.cardinal(["-demoData", "YES", "-showLegs", "1"] + arguments)
        for tab in ["Passport", "Trips", "Crew", "Settings"] {
            app.openTab(tab)
            try audit(app, tab)
        }
        app.openTab("Passport")
        let museums = app.buttons["Museums"].firstMatch
        app.scroll(to: museums)
        museums.tap()
        try audit(app, "the museums")
    }

    private func auditDay(_ arguments: [String]) throws {
        let app = XCUIApplication.cardinal(
            ["-demoData", "YES", "-initialTab", "trips", "-showLegs", "1", "-scrollTo", "day-1"] + arguments)
        XCTAssertTrue(app.buttons["map-1"].appears(within: 20), "the first day is on screen")
        try audit(app, "a trip day")
    }

    private func auditNotice(_ arguments: [String]) throws {
        let app = XCUIApplication.cardinal(["-acknowledgedUseNotice.v2", "NO"] + arguments)
        XCTAssertTrue(app.navigationBars["Not for Flight Planning"].appears(within: 10), "the notice comes first")
        try audit(app, "the notice")
    }

    /// Clipped text comes last: to find it, the audit enlarges the text, which moves a list, and hit
    /// areas would then be measured wherever it stops.
    private func audit(_ app: XCUIApplication, _ screen: String) throws {
        try XCTContext.runActivity(named: "Audit \(screen)") { _ in
            for checks in [
                .all.subtracting([.contrast, .dynamicType, .textClipped]), XCUIAccessibilityAuditType.textClipped,
            ] {
                try app.performAccessibilityAudit(for: checks) { issue in
                    if issue.auditType == .hitRegion, let element = issue.element,
                        element.elementType == .staticText || element.identifier.hasPrefix("pin-")
                            || element.label == "Legal"
                    {
                        return true
                    }
                    // The failure alone doesn't say which element it is about.
                    print("Audit of \(screen): \(issue.detailedDescription) \(issue.element?.debugDescription ?? "")")
                    return false
                }
            }
        }
    }
}
