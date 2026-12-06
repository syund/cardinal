// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import XCTest

@testable import CardinalCore

final class MergeTests: XCTestCase {
    func base() -> Logbook {
        var p = Pilot(id: "p1", name: "Riley", at: t0)
        p.setStamp(.airport, "KHEF", stamped: true, day: CalendarDay(rawValue: "2026-11-01"), at: at(10))
        return Logbook(pilots: [p])
    }

    func edit(_ b: Logbook, _ f: (inout Pilot) -> Void) -> Logbook {
        var b = b
        f(&b.pilots[0])
        return b
    }

    func testIdempotent() {
        let a = base()
        XCTAssertEqual(a.merged(with: a), a)
        let b = edit(a) { $0.setStamp(.airport, "KRIC", stamped: true, at: at(20)) }
        let m = a.merged(with: b)
        XCTAssertEqual(m.merged(with: b), m)
        XCTAssertEqual(m.merged(with: m), m)
    }

    func testCommutative() {
        let a = edit(base()) {
            $0.setStamp(.airport, "KRIC", stamped: true, at: at(20))
            $0.rename("S", at: at(30))
        }
        var other = Pilot(id: "p2", name: "Dana", at: at(5))
        other.setStamp(.museum, "udvar", stamped: true, at: at(40))
        let b = edit(base()) {
            $0.setStamp(.airport, "KORF", stamped: true, at: at(25))
            $0.setSeminar(1, at: at(26))
        }
        .withPilot(other)
        XCTAssertEqual(a.merged(with: b), b.merged(with: a))
    }

    func testBothSidesKeepTheirOwnStamps() {
        let a = edit(base()) { $0.setStamp(.airport, "KRIC", stamped: true, at: at(20)) }
        let b = edit(base()) { $0.setStamp(.airport, "KORF", stamped: true, at: at(21)) }
        let m = a.merged(with: b).pilots[0]
        XCTAssertTrue(m.has(.airport, "KHEF") && m.has(.airport, "KRIC") && m.has(.airport, "KORF"))
    }

    func testTombstoneBeatsOlderStamp() {
        let removed = edit(base()) { $0.setStamp(.airport, "KHEF", stamped: false, at: at(50)) }
        let m = base().merged(with: removed).pilots[0]
        XCTAssertFalse(m.has(.airport, "KHEF"))
        XCTAssertNotNil(m.airports["KHEF"], "the tombstone is kept")
        XCTAssertEqual(removed.merged(with: base()), base().merged(with: removed))
    }

    func testNewerStampBeatsOlderTombstone() {
        let removed = edit(base()) { $0.setStamp(.airport, "KHEF", stamped: false, at: at(50)) }
        let restamped = edit(base()) {
            $0.setStamp(.airport, "KHEF", stamped: true, day: CalendarDay(rawValue: "2026-11-20"), at: at(60))
        }
        let m = removed.merged(with: restamped).pilots[0]
        XCTAssertTrue(m.has(.airport, "KHEF"))
        XCTAssertEqual(m.day(.airport, "KHEF")?.rawValue, "2026-11-20")
    }

    func testTombstoneWinsATie() {
        let removed = edit(base()) { $0.setStamp(.airport, "KHEF", stamped: false, at: at(10)) }
        XCTAssertFalse(base().merged(with: removed).pilots[0].has(.airport, "KHEF"))
        XCTAssertFalse(removed.merged(with: base()).pilots[0].has(.airport, "KHEF"))
    }

    func testPilotOnOneSideIsKept() {
        let other = Logbook(pilots: [Pilot(id: "p2", name: "Dana", at: at(5))])
        let m = base().merged(with: other)
        XCTAssertEqual(m.pilots.map(\.id), ["p1", "p2"])
        XCTAssertEqual(other.merged(with: base()), m)
        XCTAssertEqual(m.merged(with: m), m)
        XCTAssertEqual(m.merged(with: base()), m)
    }

    func testResetStaysResetWhenMergedWithAnOlderCopy() {
        let reset = edit(base()) {
            $0.setSeminar(2, at: at(20))
            $0.reset(at: at(70))
        }
        let merged = base().merged(with: reset).pilots[0]
        XCTAssertEqual(merged.name, Pilot.startingName)
        XCTAssertEqual(merged.airportCount, 0)
        XCTAssertEqual(merged.seminar.value, 0)
    }

    func testIncludingKeepsOnlyTheChosenPilots() {
        let book = Logbook(pilots: [Pilot(id: "p1", name: "A", at: t0), Pilot(id: "p2", name: "B", at: t0)])
        XCTAssertEqual(book.including(pilots: ["p2", "p3"]).pilots.map(\.id), ["p2"])
        XCTAssertEqual(book.including(pilots: []).pilots, [])
    }

    func testSettingsLastWriteWins() {
        var a = base()
        var b = base()
        a.settings = Settings(home: "KRIC", updatedAt: at(5))
        b.settings = Settings(home: "KORF", updatedAt: at(9))
        XCTAssertEqual(a.merged(with: b).settings.home, "KORF")
        XCTAssertEqual(b.merged(with: a).settings.home, "KORF")
    }
}

extension Logbook {
    func withPilot(_ p: Pilot) -> Logbook { Logbook(pilots: pilots + [p], settings: settings) }
}
