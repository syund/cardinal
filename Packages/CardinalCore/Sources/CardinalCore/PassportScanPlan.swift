// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation

/// How a scan goes into a pilot already here, as with a backup: merged in, or made to match.
public enum ScanMode: Hashable, Sendable {
    /// Add the scan's stamps; nothing the pilot has is removed.
    case merge
    /// Make the pilot match the scan: a stamp the scan doesn't have is removed.
    case overwrite
}

/// What a scan does to one place on a pilot.
public struct ScanChange: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case added
        /// The stamp was there; its date changes from this one.
        case redated(from: CalendarDay?)
        case removed
        case unchanged
    }
    public let place: PassportPlace
    public let kind: Kind
    /// The date afterward, or for a removed stamp the date it had.
    public let day: CalendarDay?
}

extension PassportScan {
    /// The places a pilot kept from a scan, with the date each was given.
    public typealias Kept = [(place: PassportPlace, day: CalendarDay?)]

    /// The pilot with the scan put in. A merge adds the scan's stamps and keeps every stamp the
    /// pilot has; with `scannedDates` a stamp the pilot has takes the passport's date. An
    /// overwrite makes the pilot match the scan, so a stamp on a page that wasn't photographed is
    /// removed, and its stamps take the passport's dates. Either way a box read with no date never
    /// clears a date the pilot has, and a seminar or fly-in box counts one unless the pilot
    /// already counted more. Everything that changes is written at `now`.
    public static func apply(_ kept: Kept, to pilot: Pilot, mode: ScanMode, scannedDates: Bool, at now: Date) -> Pilot {
        var p = pilot
        let useScanned = mode == .overwrite || scannedDates
        for (place, day) in kept {
            switch place {
            case .airport(let id): put(.airport, id, day, into: &p, useScanned: useScanned, at: now)
            case .museum(let id): put(.museum, id, day, into: &p, useScanned: useScanned, at: now)
            case .seminar: if p.seminar.value < 1 { p.setSeminar(1, at: now) }
            case .flyIn: if p.flyIn.value < 1 { p.setFlyIn(1, at: now) }
            }
        }
        guard mode == .overwrite else { return p }
        let places = Set(kept.map(\.place))
        for (kind, id) in stamped(pilot) where !places.contains(kind.place(id)) {
            p.setStamp(kind, id, stamped: false, at: now)
        }
        if !places.contains(.seminar) && p.seminar.value > 0 { p.setSeminar(0, at: now) }
        if !places.contains(.flyIn) && p.flyIn.value > 0 { p.setFlyIn(0, at: now) }
        return p
    }

    /// What `apply` did to each place kept from the scan, then each stamp it removed.
    public static func changes(from old: Pilot, to new: Pilot, kept: Kept) -> [ScanChange] {
        var out = kept.map { place, _ in
            let had = old.has(place)
            let day = new.day(place)
            let kind: ScanChange.Kind =
                if !had { .added } else if old.day(place) != day { .redated(from: old.day(place)) } else { .unchanged }
            return ScanChange(place: place, kind: kind, day: day)
        }
        let removed = stamped(old).map { $0.place($1) } + [PassportPlace.seminar, .flyIn].filter { old.has($0) }
        for place in removed where !new.has(place) {
            out.append(ScanChange(place: place, kind: .removed, day: old.day(place)))
        }
        return out
    }

    /// Whether any kept stamp the pilot already has carries a different date in the passport.
    public static func datesDiffer(_ kept: Kept, from pilot: Pilot) -> Bool {
        kept.contains { place, day in
            guard let day, pilot.has(place), let mine = pilot.day(place) else { return false }
            return mine != day
        }
    }

    private static func put(
        _ kind: StampKind, _ id: String, _ day: CalendarDay?, into p: inout Pilot, useScanned: Bool, at now: Date
    ) {
        if !p.has(kind, id) {
            p.setStamp(kind, id, stamped: true, day: day, at: now)
        } else if let day, p.day(kind, id) != day, useScanned || p.day(kind, id) == nil {
            p.setStamp(kind, id, stamped: true, day: day, at: now)
        }
    }

    /// Every airport and museum the pilot has stamped, in a steady order.
    private static func stamped(_ p: Pilot) -> [(StampKind, String)] {
        StampKind.allCases.flatMap { kind in
            p[keyPath: kind.stamps].keys.sorted().filter { p.has(kind, $0) }.map { (kind, $0) }
        }
    }
}

extension StampKind {
    func place(_ id: String) -> PassportPlace { self == .airport ? .airport(id) : .museum(id) }
}

extension Pilot {
    func has(_ place: PassportPlace) -> Bool {
        switch place {
        case .airport(let id): has(.airport, id)
        case .museum(let id): has(.museum, id)
        case .seminar: seminar.value > 0
        case .flyIn: flyIn.value > 0
        }
    }

    func day(_ place: PassportPlace) -> CalendarDay? {
        switch place {
        case .airport(let id): day(.airport, id)
        case .museum(let id): day(.museum, id)
        case .seminar, .flyIn: nil
        }
    }
}
