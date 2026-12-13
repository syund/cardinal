// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Testing

@testable import CardinalCore

struct MergeTests {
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

    @Test func idempotent() {
        let a = base()
        #expect(a.merged(with: a) == a)
        let b = edit(a) { $0.setStamp(.airport, "KRIC", stamped: true, at: at(20)) }
        let m = a.merged(with: b)
        #expect(m.merged(with: b) == m)
        #expect(m.merged(with: m) == m)
    }

    @Test func commutative() {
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
        #expect(a.merged(with: b) == b.merged(with: a))
    }

    @Test func bothSidesKeepTheirOwnStamps() {
        let a = edit(base()) { $0.setStamp(.airport, "KRIC", stamped: true, at: at(20)) }
        let b = edit(base()) { $0.setStamp(.airport, "KORF", stamped: true, at: at(21)) }
        let m = a.merged(with: b).pilots[0]
        #expect(m.has(.airport, "KHEF") && m.has(.airport, "KRIC") && m.has(.airport, "KORF"))
    }

    @Test func tombstoneBeatsOlderStamp() {
        let removed = edit(base()) { $0.setStamp(.airport, "KHEF", stamped: false, at: at(50)) }
        let m = base().merged(with: removed).pilots[0]
        #expect(m.has(.airport, "KHEF") == false)
        #expect(m.airports["KHEF"] != nil, "the tombstone is kept")
        #expect(removed.merged(with: base()) == base().merged(with: removed))
    }

    @Test func newerStampBeatsOlderTombstone() {
        let removed = edit(base()) { $0.setStamp(.airport, "KHEF", stamped: false, at: at(50)) }
        let restamped = edit(base()) {
            $0.setStamp(.airport, "KHEF", stamped: true, day: CalendarDay(rawValue: "2026-11-20"), at: at(60))
        }
        let m = removed.merged(with: restamped).pilots[0]
        #expect(m.has(.airport, "KHEF"))
        #expect(m.day(.airport, "KHEF")?.rawValue == "2026-11-20")
    }

    @Test func tombstoneWinsATie() {
        let removed = edit(base()) { $0.setStamp(.airport, "KHEF", stamped: false, at: at(10)) }
        #expect(base().merged(with: removed).pilots[0].has(.airport, "KHEF") == false)
        #expect(removed.merged(with: base()).pilots[0].has(.airport, "KHEF") == false)
    }

    @Test func pilotOnOneSideIsKept() {
        let other = Logbook(pilots: [Pilot(id: "p2", name: "Dana", at: at(5))])
        let m = base().merged(with: other)
        #expect(m.pilots.map(\.id) == ["p1", "p2"])
        #expect(other.merged(with: base()) == m)
        #expect(m.merged(with: m) == m)
        #expect(m.merged(with: base()) == m)
    }

    @Test func resetStaysResetWhenMergedWithAnOlderCopy() {
        let reset = edit(base()) {
            $0.setSeminar(2, at: at(20))
            $0.reset(at: at(70))
        }
        let merged = base().merged(with: reset).pilots[0]
        #expect(merged.name == Pilot.startingName)
        #expect(merged.airportCount == 0)
        #expect(merged.seminar.value == 0)
    }

    @Test func includingKeepsOnlyTheChosenPilots() {
        let book = Logbook(pilots: [Pilot(id: "p1", name: "A", at: t0), Pilot(id: "p2", name: "B", at: t0)])
        #expect(book.including(pilots: ["p2", "p3"]).pilots.map(\.id) == ["p2"])
        #expect(book.including(pilots: []).pilots == [])
    }

    @Test func settingsLastWriteWins() {
        var a = base()
        var b = base()
        a.settings = Settings(home: "KRIC", updatedAt: at(5))
        b.settings = Settings(home: "KORF", updatedAt: at(9))
        #expect(a.merged(with: b).settings.home == "KORF")
        #expect(b.merged(with: a).settings.home == "KORF")
    }
}

extension Logbook {
    func withPilot(_ p: Pilot) -> Logbook { Logbook(pilots: pilots + [p], settings: settings) }
}
