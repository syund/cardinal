// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation

/// The choices a person makes before a backup changes anything: where each pilot in the backup
/// goes, what they are called, and which pilot is them. `issues` must be empty before `apply`.
public struct ImportPlan: Equatable, Sendable {
    /// Where a pilot from the backup ends up.
    public enum Destination: Hashable, Sendable {
        case skip
        case new
        /// Keep this device pilot's stamps and add the backup's.
        case merge(String)
        /// Make this device pilot match the backup.
        case overwrite(String)
    }

    /// A pilot on the roster after the import.
    public enum Entry: Hashable, Sendable {
        case device(String)
        case backup(String)
    }

    public struct Choice: Identifiable, Equatable, Sendable {
        /// The pilot as the backup has them.
        public let pilot: Pilot
        public var destination: Destination
        public var name: String
        public var id: String { pilot.id }
        public var included: Bool { destination != .skip }
    }

    /// One row of the roster after the import.
    public struct Line: Identifiable, Equatable, Sendable {
        public enum Source: Equatable, Sendable {
            case device
            case backup
            /// The backup's stamps added to a device pilot's.
            case merged
            /// A device pilot made to match the backup.
            case overwritten
        }
        public let entry: Entry
        public let name: String
        public let source: Source
        public let airports: Int
        public let museums: Int
        /// Whether the import changes the device pilot this line takes over.
        public var changed = true
        /// Stamps gained and lost by the device pilot this line takes over.
        public var airportsAdded = 0, airportsRemoved = 0
        public var museumsAdded = 0, museumsRemoved = 0
        /// What the import takes from that pilot, for the person to see before they agree to it.
        public var losses: [Loss] = []
        public var id: Entry { entry }
    }

    /// Something the device pilot has now and won't have after the import.
    public enum Loss: Hashable, Sendable {
        /// A stamp, with the date it has.
        case stamp(PassportPlace, day: CalendarDay?)
        /// A stamp's date, replaced by the backup's, which may be none.
        case date(PassportPlace, from: CalendarDay, to: CalendarDay?)
        /// Some of the seminars or fly-ins counted.
        case count(PassportPlace, from: Int, to: Int)
    }

    public enum Issue: Hashable, Sendable {
        case noPilots
        case blankName
        case duplicateName(String)
        case noMe
    }

    public private(set) var current: Logbook
    public let incoming: Logbook
    public var choices: [Choice]
    public var useBackupSettings: Bool
    /// Read `resolvedMe`; this is the raw pick and may point at a pilot the plan no longer keeps.
    public var me: Entry?

    /// A fresh install's lone pilot with nothing stamped. The backup's pilots take its place.
    public private(set) var placeholder: String?

    public init(current: Logbook, incoming: Logbook, me currentMe: String) {
        self.current = current
        self.incoming = incoming
        let empty =
            current.pilots.count == 1 && current.pilots[0].isEmpty
            && !incoming.pilots.contains { $0.id == current.pilots[0].id }
        placeholder = empty ? current.pilots[0].id : nil
        // A pilot already here goes back to themselves. Otherwise a pilot here with the same name
        // is taken to be the same person, and the backup's stamps are added to them.
        let incomingIDs = Set(incoming.pilots.map(\.id))
        var claimed = Set(incoming.pilots.map(\.id).filter { id in current.pilots.contains { $0.id == id } })
        let placeholder = placeholder
        choices = incoming.pilots.map { p in
            if let here = current.pilots.first(where: { $0.id == p.id }) {
                return Choice(pilot: p, destination: .merge(p.id), name: here.merged(with: p).name)
            }
            let twin = current.pilots.first {
                !claimed.contains($0.id) && !incomingIDs.contains($0.id) && $0.id != placeholder
                    && $0.name.nameKey == p.name.nameKey
            }
            if let twin {
                claimed.insert(twin.id)
                return Choice(pilot: p, destination: .merge(twin.id), name: twin.merged(with: p).name)
            }
            return Choice(pilot: p, destination: .new, name: p.name)
        }
        useBackupSettings = Self.suggestsBackupSettings(incoming, over: current)
        me = empty ? nil : .device(currentMe)
    }

    /// Takes in what changed on this device since the plan was made: iCloud can deliver pilots and
    /// stamps while the choices are on screen, and applying the plan must keep them. A pilot of the
    /// backup who has arrived meanwhile gets the backup's stamps instead of being added twice, and
    /// one whose choice was a pilot who has gone comes in as a new pilot. A name and settings the
    /// person has left as suggested are suggested again from what is here now.
    public mutating func update(current latest: Logbook) {
        let old = current
        let had = Set(old.pilots.map(\.id))
        let namesLeft = choices.map { $0.name == suggestedName(for: $0, in: old) }
        if useBackupSettings == Self.suggestsBackupSettings(incoming, over: old) {
            useBackupSettings = Self.suggestsBackupSettings(incoming, over: latest)
        }
        current = latest
        if let id = placeholder, latest.pilots.first(where: { $0.id == id })?.isEmpty != true { placeholder = nil }
        let here = Set(latest.pilots.map(\.id))
        for i in choices.indices where choices[i].included {
            let id = choices[i].id
            if here.contains(id) && !had.contains(id) {
                choices[i].destination = .merge(id)
            } else if let x = target(choices[i]), !here.contains(x) {
                choices[i].destination = .new
            }
        }
        for i in choices.indices where namesLeft[i] { choices[i].name = suggestedName(for: choices[i], in: latest) }
    }

    /// The newer name of the backup's pilot and the pilot here they match, or the backup's.
    private func suggestedName(for c: Choice, in book: Logbook) -> String {
        let match = book.pilots.first { $0.id == target(c) ?? c.id }
        return match.map { $0.merged(with: c.pilot).name } ?? c.pilot.name
    }

    private static func suggestsBackupSettings(_ backup: Logbook, over here: Logbook) -> Bool {
        backup.settings.updatedAt > here.settings.updatedAt
    }

    // MARK: Reading the plan

    private var included: [Choice] { choices.filter(\.included) }

    private func target(_ c: Choice) -> String? {
        switch c.destination {
        case .merge(let x), .overwrite(let x): x
        case .new, .skip: nil
        }
    }

    /// Who is on the roster afterward, in order.
    public var roster: [Line] {
        let taken = Set(included.compactMap(target))
        var out: [Line] = []
        for p in current.pilots where !taken.contains(p.id) && p.id != placeholder {
            out.append(
                Line(
                    entry: .device(p.id), name: p.name, source: .device, airports: p.airportCount,
                    museums: p.museumCount))
        }
        for c in included {
            var line = Line(
                entry: .backup(c.id), name: c.name.trimmed, source: .backup,
                airports: c.pilot.airportCount, museums: c.pilot.museumCount)
            if let x = target(c), let local = current.pilots.first(where: { $0.id == x }) {
                let p = combine(local, c, at: Date())
                func diff(_ kind: StampKind) -> (added: Int, removed: Int) {
                    let ids = Set(p[keyPath: kind.stamps].keys).union(local[keyPath: kind.stamps].keys)
                    return (
                        ids.filter { p.has(kind, $0) && !local.has(kind, $0) }.count,
                        ids.filter { !p.has(kind, $0) && local.has(kind, $0) }.count
                    )
                }
                let a = diff(.airport)
                let m = diff(.museum)
                let overwrite = if case .overwrite = c.destination { true } else { false }
                line = Line(
                    entry: line.entry, name: line.name, source: overwrite ? .overwritten : .merged,
                    airports: p.airportCount, museums: p.museumCount,
                    changed: p.airports != local.airports || p.museums != local.museums
                        || p.seminar != local.seminar || p.flyIn != local.flyIn,
                    airportsAdded: a.added, airportsRemoved: a.removed,
                    museumsAdded: m.added, museumsRemoved: m.removed, losses: losses(from: local, to: p))
            }
            out.append(line)
        }
        return out
    }

    private func losses(from old: Pilot, to new: Pilot) -> [Loss] {
        let places = StampKind.allCases.flatMap { kind in old[keyPath: kind.stamps].keys.sorted().map(kind.place) }
        let stamps = places.compactMap { place -> Loss? in
            guard old.has(place) else { return nil }
            guard new.has(place) else { return .stamp(place, day: old.day(place)) }
            guard let day = old.day(place), new.day(place) != day else { return nil }
            return .date(place, from: day, to: new.day(place))
        }
        let counts = [
            (PassportPlace.seminar, old.seminar.value, new.seminar.value),
            (.flyIn, old.flyIn.value, new.flyIn.value),
        ].filter { $0.1 > $0.2 }.map { Loss.count($0.0, from: $0.1, to: $0.2) }
        return stamps + counts
    }

    /// The pilot who will be "me". It follows a device pilot into the backup pilot combined with
    /// them, and when only one pilot is left, it is them.
    public var resolvedMe: Entry? {
        var m = me
        if case .device(let x)? = m, let c = included.first(where: { target($0) == x }) { m = .backup(c.id) }
        let kept = roster
        if kept.contains(where: { $0.entry == m }) { return m }
        return kept.count == 1 ? kept[0].entry : nil
    }

    /// Where this backup pilot may go, device pilots first. A pilot already on the device only
    /// matches themselves; any other pilot can join someone not already claimed.
    public func destinations(for id: String) -> [Destination] {
        if current.pilots.contains(where: { $0.id == id }) { return [.merge(id), .overwrite(id), .new, .skip] }
        let claimed = Set(included.filter { $0.id != id }.compactMap(target))
        let incomingIDs = Set(incoming.pilots.map(\.id))
        let open = current.pilots.filter {
            !claimed.contains($0.id) && !incomingIDs.contains($0.id) && $0.id != placeholder
        }
        return open.flatMap { [.merge($0.id), .overwrite($0.id)] } + [.new, .skip]
    }

    /// Whether another roster pilot has the same name as this one.
    public func hasClash(_ entry: Entry) -> Bool {
        let kept = roster
        guard let mine = kept.first(where: { $0.entry == entry }), !mine.name.isEmpty else { return false }
        return kept.contains { $0.entry != entry && $0.name.nameKey == mine.name.nameKey }
    }

    public var issues: [Issue] {
        var out: [Issue] = []
        let kept = roster
        if included.isEmpty { out.append(.noPilots) }
        if included.contains(where: { $0.name.trimmed.isEmpty }) { out.append(.blankName) }
        var reported: Set<String> = []
        for c in included where hasClash(.backup(c.id)) && reported.insert(c.name.nameKey).inserted {
            out.append(.duplicateName(c.name.trimmed))
        }
        if !kept.isEmpty && resolvedMe == nil { out.append(.noMe) }
        return out
    }

    // MARK: Applying it

    /// The logbook after the import, and the id of the pilot who is "me". Call only when `issues`
    /// is empty.
    public func apply(at now: Date) -> (logbook: Logbook, me: String) {
        var pilots = current.pilots.filter { $0.id != placeholder }
        var resultID: [String: String] = [:]
        for c in included {
            var p = c.pilot
            var slot = pilots.endIndex
            if let x = target(c), let i = pilots.firstIndex(where: { $0.id == x }) {
                if pilots.contains(where: { $0.id == p.id }) {
                    // The same pilot: the one here takes the stamps.
                    p = combine(pilots.remove(at: i), c, at: now)
                } else {
                    // The device's pilot takes the backup's id, so later imports in either
                    // direction line up, and the old id is gone.
                    p = combine(pilots[i].copy(id: p.id, createdAt: p.createdAt), c, at: now)
                    pilots.remove(at: i)
                }
                slot = i
            } else if pilots.contains(where: { $0.id == p.id }) {
                p = p.copy(id: Pilot.makeID())
            }
            let name = c.name.trimmed
            if p.name != name { p.rename(name, at: Self.time(now, after: p.updatedAt)) }
            pilots.insert(p, at: slot)
            resultID[c.id] = p.id
        }

        let chosen = useBackupSettings ? incoming.settings : current.settings
        let other = useBackupSettings ? current.settings : incoming.settings
        var settings = chosen
        if other.updatedAt >= chosen.updatedAt && other != chosen {
            settings.updatedAt = Self.time(now, after: other.updatedAt)
        }

        let me: String
        switch resolvedMe {
        case .device(let x)?: me = x
        case .backup(let id)?: me = resultID[id] ?? id
        case nil: me = pilots.first?.id ?? ""
        }
        return (Logbook(pilots: pilots, settings: settings), me)
    }

    /// The device pilot after the backup pilot in `c` goes into them.
    private func combine(_ local: Pilot, _ c: Choice, at now: Date) -> Pilot {
        let now = Self.time(now, after: local.latestChange)
        if case .overwrite = c.destination { return local.overwritten(with: c.pilot, at: now) }
        return local.adding(c.pilot, at: now)
    }

    /// `now`, or a second after `last` when another device's clock was ahead of this one's, so what
    /// the import writes beats what it replaces.
    private static func time(_ now: Date, after last: Date) -> Date {
        last < now ? now : last.addingTimeInterval(1)
    }
}

extension Pilot {
    fileprivate func copy(id: String, createdAt: Date? = nil) -> Pilot {
        var p = Pilot(id: id, name: name, at: createdAt ?? self.createdAt)
        p.updatedAt = updatedAt
        p.airports = airports
        p.museums = museums
        p.seminar = seminar
        p.flyIn = flyIn
        return p
    }
}
