// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation

/// Per-stamp last-write-wins. `merged` is commutative and idempotent, so devices can exchange
/// logbooks in any order, any number of times. A pilot on either side is kept. A stamp tombstone
/// beats a stamp written at the same instant, so an un-stamp is never undone by a tie.
extension Logbook {
    public func merged(with other: Logbook) -> Logbook {
        var byID: [String: Pilot] = [:]
        for p in pilots + other.pilots {
            byID[p.id] = byID[p.id].map { $0.merged(with: p) } ?? p
        }
        let order = byID.values.sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }
        return Logbook(pilots: order, settings: settings.merged(with: other.settings))
    }
}

extension Pilot {
    func merged(with o: Pilot) -> Pilot {
        let meta = Pilot.newerMeta(self, o)
        var out = self
        out.updatedAt = meta.updatedAt
        out.name = meta.name
        out.airports = Pilot.mergeStamps(airports, o.airports)
        out.museums = Pilot.mergeStamps(museums, o.museums)
        out.seminar = Pilot.newer(seminar, o.seminar)
        out.flyIn = Pilot.newer(flyIn, o.flyIn)
        return out
    }

    /// This pilot with a backup's stamps and counts brought in, for an import the person asked
    /// for. Unlike `merged`, nothing in the backup loses to a later removal here: every stamp it
    /// holds comes back, and nothing stamped here is removed. What the import brings back is
    /// written at `now`, so syncing with a device that still has the older removal keeps it.
    func adding(_ backup: Pilot, at now: Date) -> Pilot {
        var out = self
        let meta = Pilot.newerMeta(self, backup)
        out.updatedAt = meta.updatedAt
        out.name = meta.name
        for kind in StampKind.allCases {
            for (id, theirs) in backup[keyPath: kind.stamps] {
                let mine = self[keyPath: kind.stamps][id]
                let live = mine.map { !$0.removed } ?? false
                let next: Stamp
                switch (theirs.removed, live) {
                case (true, true): continue
                case (false, false):
                    next = Stamp(day: theirs.day, updatedAt: max(theirs.updatedAt, now))
                default:
                    next = mine.map { Pilot.mergeStamps([id: $0], [id: theirs])[id]! } ?? theirs
                }
                out[keyPath: kind.stamps][id] = next
            }
        }
        out.seminar = Pilot.larger(seminar, backup.seminar, at: now)
        out.flyIn = Pilot.larger(flyIn, backup.flyIn, at: now)
        return out
    }

    /// This pilot with the backup's stamps and counts exactly, for an import the person asked
    /// for. Every stamp and count that changes is written at `now`, so syncing with a device that
    /// still has the old state takes this one.
    func overwritten(with backup: Pilot, at now: Date) -> Pilot {
        var out = self
        let meta = Pilot.newerMeta(self, backup)
        out.updatedAt = meta.updatedAt
        out.name = meta.name
        for kind in StampKind.allCases {
            let ids = Set(self[keyPath: kind.stamps].keys).union(backup[keyPath: kind.stamps].keys)
            for id in ids where has(kind, id) != backup.has(kind, id) || day(kind, id) != backup.day(kind, id) {
                out.setStamp(kind, id, stamped: backup.has(kind, id), day: backup.day(kind, id), at: now)
            }
        }
        if seminar.value != backup.seminar.value { out.setSeminar(backup.seminar.value, at: now) }
        if flyIn.value != backup.flyIn.value { out.setFlyIn(backup.flyIn.value, at: now) }
        return out
    }

    /// The newest time anything about this pilot was written: the name, a stamp or a count.
    public var latestChange: Date {
        let stamps = Array(airports.values.map(\.updatedAt)) + Array(museums.values.map(\.updatedAt))
        return ([updatedAt, seminar.updatedAt, flyIn.updatedAt] + stamps).max() ?? updatedAt
    }

    /// This pilot with the name, every live stamp and every count written again at `now`, so the
    /// copy wins a merge with every older one. A removal keeps its own date: written again, it
    /// could beat a stamp another device made after it. It brings back a pilot who was removed or
    /// started over without a merge undoing it.
    public func rewritten(at now: Date) -> Pilot {
        var out = self
        out.updatedAt = now
        for kind in StampKind.allCases {
            for (id, stamp) in self[keyPath: kind.stamps] where !stamp.removed {
                out.setStamp(kind, id, stamped: true, day: stamp.day, at: now)
            }
        }
        out.setSeminar(seminar.value, at: now)
        out.setFlyIn(flyIn.value, at: now)
        return out
    }

    /// This pilot with the change from `old` to `new` taken back, for an undo. Only what the change
    /// touched is written, at `now`, and a stamp it added becomes a dated removal, so a merge with a
    /// device that saw the change takes the undo. What has been changed again since, such as by
    /// another device, is kept.
    public func undoing(from old: Pilot, to new: Pilot, at now: Date) -> Pilot {
        var out = self
        if old.name != new.name, name == new.name { out.rename(old.name, at: now) }
        for kind in StampKind.allCases {
            func same(_ a: Pilot, _ b: Pilot, _ id: String) -> Bool {
                a.has(kind, id) == b.has(kind, id) && a.day(kind, id) == b.day(kind, id)
            }
            let ids = Set(old[keyPath: kind.stamps].keys).union(new[keyPath: kind.stamps].keys)
            for id in ids where !same(old, new, id) && same(self, new, id) {
                out.setStamp(kind, id, stamped: old.has(kind, id), day: old.day(kind, id), at: now)
            }
        }
        if old.seminar.value != new.seminar.value, seminar.value == new.seminar.value {
            out.setSeminar(old.seminar.value, at: now)
        }
        if old.flyIn.value != new.flyIn.value, flyIn.value == new.flyIn.value {
            out.setFlyIn(old.flyIn.value, at: now)
        }
        return out
    }

    private static func larger(_ mine: Counter, _ theirs: Counter, at now: Date) -> Counter {
        theirs.value > mine.value ? Counter(value: theirs.value, updatedAt: max(theirs.updatedAt, now)) : mine
    }

    private static func newerMeta(_ a: Pilot, _ b: Pilot) -> Pilot {
        if a.updatedAt != b.updatedAt { return a.updatedAt > b.updatedAt ? a : b }
        return a.name >= b.name ? a : b
    }

    private static func newer(_ a: Counter, _ b: Counter) -> Counter {
        if a.updatedAt != b.updatedAt { return a.updatedAt > b.updatedAt ? a : b }
        return a.value >= b.value ? a : b
    }

    private static func mergeStamps(_ a: [String: Stamp], _ b: [String: Stamp]) -> [String: Stamp] {
        a.merging(b) { x, y in
            if x.updatedAt != y.updatedAt { return x.updatedAt > y.updatedAt ? x : y }
            if x.removed != y.removed { return x.removed ? x : y }
            return (x.day?.rawValue ?? "") >= (y.day?.rawValue ?? "") ? x : y
        }
    }
}

extension Settings {
    func merged(with o: Settings) -> Settings {
        if updatedAt != o.updatedAt { return updatedAt > o.updatedAt ? self : o }
        // Same instant, different values: pick by encoded form so both sides agree.
        return Settings.tieKey(self) >= Settings.tieKey(o) ? self : o
    }

    private static func tieKey(_ s: Settings) -> String {
        let e = JSONEncoder()
        e.outputFormatting = .sortedKeys
        return (try? e.encode(s)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }
}
