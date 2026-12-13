// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI
import Testing

@testable import Cardinal

@MainActor
struct ThemeSettingsTests {
    private let scratch = Scratch()

    @Test func defaultsFollowTheSystemWithDogwoodByDayAndBlueRidgeDuskByNight() {
        let s = ThemeSettings(defaults: scratch.defaults())
        #expect(s.mode == .dayNight)
        #expect(s.resolved(for: .light) == .cardinalDogwood)
        #expect(s.resolved(for: .dark) == .blueRidgeDusk)
    }

    /// A dark day theme would put light palette text under the system's light bars and labels.
    @Test func dayNightThemesAlwaysMatchTheSystemAppearance() {
        let d = scratch.defaults()
        d.set("dayNight", forKey: "appearanceMode")
        d.set("blueRidgeDusk", forKey: "dayTheme")
        d.set("sectional", forKey: "nightTheme")
        let s = ThemeSettings(defaults: d)
        #expect(s.resolved(for: .light).colorScheme == .light)
        #expect(s.resolved(for: .dark).colorScheme == .dark)
    }

    @Test func matchingStoredThemesAreKept() {
        let d = scratch.defaults()
        d.set("sectional", forKey: "dayTheme")
        d.set("blueRidgeDusk", forKey: "nightTheme")
        let s = ThemeSettings(defaults: d)
        #expect(s.dayTheme == .sectional)
        #expect(s.nightTheme == .blueRidgeDusk)
    }

    @Test func singleThemePinsItsOwnAppearance() {
        let d = scratch.defaults()
        d.set("single", forKey: "appearanceMode")
        d.set("chesapeakeNight", forKey: "theme")
        #expect(ThemeSettings(defaults: d).forcedScheme == .dark)
    }
}
