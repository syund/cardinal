// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import Foundation
import Testing

@testable import Cardinal

/// The trip plan the Trips screen shows, and the settings it is made from.
@MainActor
struct PlanSettingsTests {
    private let scratch = Scratch()

    private func model() -> AppModel {
        AppModel(store: FileStore(url: scratch.folder().appending(path: "logbook.json")), defaults: scratch.defaults())
    }

    @Test func thePlanFollowsAChangedSetting() throws {
        let m = model()
        m.planOptions.mode = .tour
        let tour = try #require(m.planReport)
        m.planOptions.mode = .home
        let home = try #require(m.planReport)
        #expect(home.distanceNM != tour.distanceNM)
        #expect(home.distanceNM == m.planner?.report().distanceNM)
    }

    @Test func thePlanFollowsANewStamp() throws {
        let m = model()
        let before = try #require(m.planReport)
        let field = try #require(before.days.first?.day.stops.first?.id)
        m.toggleStamp(.airport, field)
        #expect(m.planReport?.stopCount == before.stopCount - 1)
    }

    @Test func aNegativeNumberIsTakenAsZero() {
        let m = model()
        m.planOptions.tas = -40
        #expect(m.planOptions.tas == 0)
    }
}
