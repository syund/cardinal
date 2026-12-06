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
        public var id: Entry { entry }
    }

    public enum Issue: Hashable, Sendable {
        case noPilots
        case blankName
        case duplicateName(String)
        case tooManyPilots(Int)
        case noMe
    }

    public let current: Logbook
    public let incoming: Logbook
    public var choices: [Choice]
    public var useBackupSettings: Bool
    /// Read `resolvedMe`; this is the raw pick and may point at a pilot the plan no longer keeps.
    public var me: Entry?

    /// A fresh install's lone pilot with nothing stamped. The backup's pilots take its place.
    public let placeholder: String?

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
        useBackupSettings = incoming.settings.updatedAt > current.settings.updatedAt
        me = empty ? nil : .device(currentMe)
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
                    museumsAdded: m.added, museumsRemoved: m.removed)
            }
            out.append(line)
        }
        return out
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
        if kept.count > Logbook.maxPilots { out.append(.tooManyPilots(kept.count)) }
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
            if let x = target(c) {
                if let i = pilots.firstIndex(where: { $0.id == x }) {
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
                }
            } else if pilots.contains(where: { $0.id == p.id }) {
                p = p.copy(id: Pilot.makeID())
            }
            let name = c.name.trimmed
            if p.name != name { p.rename(name, at: now) }
            pilots.insert(p, at: slot)
            resultID[c.id] = p.id
        }

        let chosen = useBackupSettings ? incoming.settings : current.settings
        let other = useBackupSettings ? current.settings : incoming.settings
        var settings = chosen
        if other.updatedAt >= chosen.updatedAt && other != chosen { settings.updatedAt = now }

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
        if case .overwrite = c.destination { return local.overwritten(with: c.pilot, at: now) }
        return local.adding(c.pilot, at: now)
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
