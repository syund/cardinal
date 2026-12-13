// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Testing

@testable import CardinalCore

struct LevelsTests {
    let catalog = Catalog.standard

    func pilot(airports: Int, museums: Int, seminar: Bool, flyIn: Bool) -> Pilot {
        var p = Pilot(name: "T", at: t0)
        for a in catalog.airports.prefix(airports) { p.setStamp(.airport, a.id, stamped: true, at: t0) }
        for m in catalog.museums.prefix(museums) { p.setStamp(.museum, m.id, stamped: true, at: t0) }
        p.setSeminar(seminar ? 1 : 0, at: t0)
        p.setFlyIn(flyIn ? 1 : 0, at: t0)
        return p
    }

    func level(_ p: Pilot) -> Level? { p.status(in: catalog).level }

    @Test func thresholds() {
        #expect(level(pilot(airports: 24, museums: 4, seminar: true, flyIn: true)) == nil)
        #expect(level(pilot(airports: 25, museums: 4, seminar: true, flyIn: true)) == .bronze)
        #expect(level(pilot(airports: 50, museums: 4, seminar: true, flyIn: true)) == .silver)
        #expect(level(pilot(airports: 65, museums: 4, seminar: true, flyIn: true)) == .silver)
        #expect(level(pilot(airports: 66, museums: 4, seminar: true, flyIn: true)) == .gold)
    }

    @Test func everyLevelNeedsTheExtras() {
        #expect(level(pilot(airports: 66, museums: 3, seminar: true, flyIn: true)) == nil)
        #expect(level(pilot(airports: 66, museums: 4, seminar: false, flyIn: true)) == nil)
        #expect(level(pilot(airports: 66, museums: 4, seminar: true, flyIn: false)) == nil)
    }

    @Test func fifthMuseumStandsInForTheFlyIn() {
        #expect(level(pilot(airports: 25, museums: 5, seminar: true, flyIn: false)) == .bronze)
        #expect(level(pilot(airports: 25, museums: 4, seminar: true, flyIn: false)) == nil)
    }

    @Test func removedStampsDoNotCount() {
        var p = pilot(airports: 25, museums: 4, seminar: true, flyIn: true)
        p.setStamp(.airport, catalog.airports[0].id, stamped: false, at: at(1))
        #expect(level(p) == nil)
        #expect(p.status(in: catalog).airports == 24)
    }

    @Test func nextLevel() {
        #expect(pilot(airports: 0, museums: 0, seminar: false, flyIn: false).status(in: catalog).next == .bronze)
        #expect(pilot(airports: 25, museums: 4, seminar: true, flyIn: true).status(in: catalog).next == .silver)
        #expect(pilot(airports: 66, museums: 4, seminar: true, flyIn: true).status(in: catalog).next == nil)
    }
}
