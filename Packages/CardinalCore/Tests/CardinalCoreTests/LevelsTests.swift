// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import XCTest

@testable import CardinalCore

final class LevelsTests: XCTestCase {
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

    func testThresholds() {
        XCTAssertNil(level(pilot(airports: 24, museums: 4, seminar: true, flyIn: true)))
        XCTAssertEqual(level(pilot(airports: 25, museums: 4, seminar: true, flyIn: true)), .bronze)
        XCTAssertEqual(level(pilot(airports: 50, museums: 4, seminar: true, flyIn: true)), .silver)
        XCTAssertEqual(level(pilot(airports: 65, museums: 4, seminar: true, flyIn: true)), .silver)
        XCTAssertEqual(level(pilot(airports: 66, museums: 4, seminar: true, flyIn: true)), .gold)
    }

    func testEveryLevelNeedsTheExtras() {
        XCTAssertNil(level(pilot(airports: 66, museums: 3, seminar: true, flyIn: true)))
        XCTAssertNil(level(pilot(airports: 66, museums: 4, seminar: false, flyIn: true)))
        XCTAssertNil(level(pilot(airports: 66, museums: 4, seminar: true, flyIn: false)))
    }

    func testFifthMuseumStandsInForTheFlyIn() {
        XCTAssertEqual(level(pilot(airports: 25, museums: 5, seminar: true, flyIn: false)), .bronze)
        XCTAssertNil(level(pilot(airports: 25, museums: 4, seminar: true, flyIn: false)))
    }

    func testRemovedStampsDoNotCount() {
        var p = pilot(airports: 25, museums: 4, seminar: true, flyIn: true)
        p.setStamp(.airport, catalog.airports[0].id, stamped: false, at: at(1))
        XCTAssertNil(level(p))
        XCTAssertEqual(p.status(in: catalog).airports, 24)
    }

    func testNextLevel() {
        XCTAssertEqual(pilot(airports: 0, museums: 0, seminar: false, flyIn: false).status(in: catalog).next, .bronze)
        XCTAssertEqual(pilot(airports: 25, museums: 4, seminar: true, flyIn: true).status(in: catalog).next, .silver)
        XCTAssertNil(pilot(airports: 66, museums: 4, seminar: true, flyIn: true).status(in: catalog).next)
    }
}
