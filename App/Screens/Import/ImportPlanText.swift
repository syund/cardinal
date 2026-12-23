// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import Foundation

/// The import sheet's wording for the plan's choices, rows and problems.
extension ImportPlan {
    func title(_ d: Destination) -> String {
        Self.title(d) { devicePilot($0)?.name }
    }

    /// The same words wherever pilots come in, from a backup or a scan.
    static func title(_ d: Destination, name: (String) -> String?) -> String {
        switch d {
        case .skip: String(localized: "Don't Import")
        case .new: String(localized: "Add as New Pilot")
        case .merge(let x): String(localized: "Merge into \(name(x) ?? String(localized: "pilot"))")
        case .overwrite(let x): String(localized: "Overwrite \(name(x) ?? String(localized: "pilot"))")
        }
    }

    static func icon(_ d: Destination) -> String {
        switch d {
        case .skip: "xmark"
        case .new: "plus"
        case .merge: "arrow.triangle.merge"
        case .overwrite: "arrow.down.doc"
        }
    }

    /// Every destination title any row offers, once each.
    var allTitles: [String] {
        var seen = Set<String>()
        return choices.flatMap { c in destinations(for: c.id).map(title) }.filter { seen.insert($0).inserted }
    }

    func caption(_ line: Line) -> String {
        switch line.source {
        case .device: return String(localized: "Unchanged · \(Self.stats(line.airports, line.museums))")
        case .backup: return String(localized: "New · \(Self.stats(line.airports, line.museums))")
        case .merged where !line.changed:
            return String(localized: "Unchanged · \(Self.stats(line.airports, line.museums))")
        case .merged, .overwritten:
            let airports = Self.withChange(
                String(localized: "\(line.airports) airports"), added: line.airportsAdded, removed: line.airportsRemoved
            )
            let museums = Self.withChange(
                String(localized: "\(line.museums) museums"), added: line.museumsAdded, removed: line.museumsRemoved)
            return line.source == .merged
                ? String(localized: "After merge · \(airports) · \(museums)")
                : String(localized: "After overwrite · \(airports) · \(museums)")
        }
    }

    static func message(_ issue: Issue) -> String {
        switch issue {
        case .noPilots: String(localized: "Choose at least one pilot to import.")
        case .blankName: String(localized: "Give every pilot a name.")
        case .duplicateName(let n): String(localized: "Two pilots are named \(n). Rename one, or pick Merge into \(n).")
        case .noMe: String(localized: "Tap the circle by your name.")
        }
    }

    static func stats(_ airports: Int, _ museums: Int) -> String {
        String(localized: "\(airports) airports · \(museums) museums")
    }

    /// Whether the backup's home field or trip settings differ from this device's.
    var settingsDiffer: Bool {
        let a = current.settings
        let b = incoming.settings
        return a.home != b.home || a.plan != b.plan || a.groundVisits != b.groundVisits
    }

    private func devicePilot(_ id: String) -> Pilot? { current.pilots.first { $0.id == id } }

    /// "34 airports (+30)": the total after a merge, and what changes.
    static func withChange(_ total: String, added: Int, removed: Int) -> String {
        let change = [added > 0 ? "+\(added)" : nil, removed > 0 ? "−\(removed)" : nil].compactMap { $0 }
        return change.isEmpty ? total : "\(total) (\(change.joined(separator: ", ")))"
    }
}
