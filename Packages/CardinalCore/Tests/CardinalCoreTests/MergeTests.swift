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

    @Test func aRewrittenPilotKeepsItsContentAndBeatsTheResetCopy() {
        let before = edit(base()) {
            $0.setStamp(.museum, "udvar", stamped: true, day: CalendarDay(rawValue: "2026-11-02"), at: at(12))
            $0.setStamp(.airport, "KRIC", stamped: true, at: at(15))
            $0.setStamp(.airport, "KRIC", stamped: false, at: at(16))
            $0.setSeminar(2, at: at(20))
        }.pilots[0]
        var reset = before
        reset.reset(at: at(70))
        let back = before.rewritten(at: at(80))
        #expect(back.name == before.name)
        #expect(back.day(.airport, "KHEF") == CalendarDay(rawValue: "2026-11-01"))
        #expect(back.day(.museum, "udvar") == CalendarDay(rawValue: "2026-11-02"))
        #expect(back.has(.airport, "KRIC") == false, "a removal stays a removal")
        #expect(back.seminar.value == 2)
        #expect(back.latestChange == at(80))
        #expect(reset.latestChange == at(70))
        let merged = Logbook(pilots: [reset]).merged(with: Logbook(pilots: [back]))
        #expect(merged.pilots[0] == back)
        #expect(merged == Logbook(pilots: [back]).merged(with: Logbook(pilots: [reset])))
    }

    @Test func aRewrittenPilotDoesNotBeatAStampMadeAfterARemoval() {
        let before = edit(base()) {
            $0.setStamp(.airport, "KRIC", stamped: true, at: at(15))
            $0.setStamp(.airport, "KRIC", stamped: false, at: at(16))
        }.pilots[0]
        // Another device stamps KRIC again at 75; this device brings the pilot back at 80.
        var elsewhere = before
        elsewhere.setStamp(.airport, "KRIC", stamped: true, at: at(75))
        let back = before.rewritten(at: at(80))
        #expect(back.airports["KRIC"]?.updatedAt == at(16), "a removal keeps its date")
        let merged = Logbook(pilots: [back]).merged(with: Logbook(pilots: [elsewhere]))
        #expect(merged.pilots[0].has(.airport, "KRIC"), "the stamp nobody removed survives")
        #expect(merged == Logbook(pilots: [elsewhere]).merged(with: Logbook(pilots: [back])))
    }

    /// A change that stamps KJYO, removes KHEF, moves KRIC's date and adds a seminar, and the pilot
    /// from before it.
    private func change() -> (old: Pilot, new: Pilot) {
        let old = edit(base()) {
            $0.setStamp(.airport, "KRIC", stamped: true, day: CalendarDay(rawValue: "2026-10-01"), at: at(15))
        }.pilots[0]
        var new = old
        new.setStamp(.airport, "KJYO", stamped: true, at: at(50))
        new.setStamp(.airport, "KHEF", stamped: false, at: at(50))
        new.setStamp(.airport, "KRIC", stamped: true, day: CalendarDay(rawValue: "2026-10-09"), at: at(50))
        new.setSeminar(1, at: at(50))
        return (old, new)
    }

    @Test func anUndoneChangeStaysUndoneOnADeviceThatSawIt() {
        let (old, new) = change()
        let undone = new.undoing(from: old, to: new, at: at(60))
        for merged in [undone.merged(with: new), new.merged(with: undone)] {
            #expect(merged == undone)
            #expect(merged.has(.airport, "KJYO") == false, "a stamp the change added is a dated removal")
            #expect(merged.day(.airport, "KHEF") == old.day(.airport, "KHEF"))
            #expect(merged.day(.airport, "KRIC") == CalendarDay(rawValue: "2026-10-01"))
            #expect(merged.seminar.value == 0)
        }
        let redone = undone.undoing(from: new, to: old, at: at(70))
        #expect(redone.has(.airport, "KJYO") && !redone.has(.airport, "KHEF"))
        #expect(redone.merged(with: undone) == redone, "redo beats the undo")
    }

    @Test func undoKeepsWhatArrivedSinceTheChange() {
        let (old, new) = change()
        var now = new
        now.setStamp(.airport, "KORF", stamped: true, at: at(55))
        now.setStamp(.airport, "KJYO", stamped: true, day: CalendarDay(rawValue: "2026-10-20"), at: at(56))
        let undone = now.undoing(from: old, to: new, at: at(60))
        #expect(undone.has(.airport, "KORF"), "a stamp the change didn't touch")
        #expect(undone.day(.airport, "KJYO") == CalendarDay(rawValue: "2026-10-20"), "one dated again since")
        #expect(undone.has(.airport, "KHEF"))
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
