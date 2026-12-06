// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI
import XCTest

@testable import Cardinal

final class ThemeSettingsTests: XCTestCase {
    func testDefaultsFollowTheSystemWithDogwoodByDayAndBlueRidgeDuskByNight() {
        let s = ThemeSettings(defaults: freshDefaults())
        XCTAssertEqual(s.mode, .dayNight)
        XCTAssertEqual(s.resolved(for: .light), .cardinalDogwood)
        XCTAssertEqual(s.resolved(for: .dark), .blueRidgeDusk)
    }

    /// A dark day theme would put light palette text under the system's light bars and labels.
    func testDayNightThemesAlwaysMatchTheSystemAppearance() {
        let d = freshDefaults()
        d.set("dayNight", forKey: "appearanceMode")
        d.set("blueRidgeDusk", forKey: "dayTheme")
        d.set("sectional", forKey: "nightTheme")
        let s = ThemeSettings(defaults: d)
        XCTAssertEqual(s.resolved(for: .light).colorScheme, .light)
        XCTAssertEqual(s.resolved(for: .dark).colorScheme, .dark)
    }

    func testMatchingStoredThemesAreKept() {
        let d = freshDefaults()
        d.set("sectional", forKey: "dayTheme")
        d.set("blueRidgeDusk", forKey: "nightTheme")
        let s = ThemeSettings(defaults: d)
        XCTAssertEqual(s.dayTheme, .sectional)
        XCTAssertEqual(s.nightTheme, .blueRidgeDusk)
    }

    func testSingleThemePinsItsOwnAppearance() {
        let d = freshDefaults()
        d.set("single", forKey: "appearanceMode")
        d.set("chesapeakeNight", forKey: "theme")
        XCTAssertEqual(ThemeSettings(defaults: d).forcedScheme, .dark)
    }
}
