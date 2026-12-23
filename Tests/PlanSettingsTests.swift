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

    @Test func thePlanFollowsAChangedSetting() async throws {
        let m = model()
        m.planOptions.mode = .tour
        let tour = try #require(await m.preparePlan())
        m.planOptions.mode = .home
        let home = try #require(await m.preparePlan())
        #expect(home.distanceNM != tour.distanceNM)
        #expect(home.distanceNM == m.planner?.report().distanceNM)
    }

    @Test func thePlanFollowsANewStamp() async throws {
        let m = model()
        let before = try #require(await m.preparePlan())
        let field = try #require(before.days.first?.day.stops.first?.id)
        m.toggleStamp(.airport, field)
        #expect(await m.preparePlan()?.stopCount == before.stopCount - 1)
    }

    @Test func thePlanBeforeAChangeStaysUntilTheNewOneIsMade() async throws {
        let m = model()
        #expect(m.isPlanning && m.planReport == nil)
        let before = try #require(await m.preparePlan())
        #expect(!m.isPlanning)
        m.toggleStamp(.airport, try #require(before.days.first?.day.stops.first?.id))
        #expect(m.isPlanning)
        #expect(m.planReport?.stopCount == before.stopCount)
        await m.preparePlan()
        #expect(!m.isPlanning)
        #expect(m.planReport?.stopCount == before.stopCount - 1)
    }

    /// A search that ends after another change must not put its plan on screen.
    @Test func aPlanOvertakenByAChangeIsDropped() async throws {
        let m = model()
        let started = Gate()
        let gate = Gate()
        m.makeReport = { planner in
            await started.open()
            await gate.pass()
            return planner.report()
        }
        async let overtaken = m.preparePlan()
        await started.pass()
        m.makeReport = { $0.report() }
        m.planOptions.mode = m.planOptions.mode == .tour ? .home : .tour
        let latest = try #require(await m.preparePlan())
        await gate.open()
        let dropped = try #require(await overtaken)
        #expect(dropped.distanceNM != latest.distanceNM)
        #expect(m.planReport?.distanceNM == latest.distanceNM)
        #expect(!m.isPlanning)
    }

    @Test func aNumberShowsAsThePlanUsesIt() {
        let m = model()
        m.planOptions.groundMinutes = 0
        m.planOptions.budgetHours = 40
        m.planOptions.tas = .infinity
        #expect(m.planOptions.groundMinutes == 25)
        #expect(m.planOptions.budgetHours == 24)
        #expect(m.planOptions.tas == 1_000)
    }
}
