// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// What the import takes from a pilot already here, named: stamps and counts it removes, then dates
/// it changes.
struct ImportLossSections: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    let line: ImportPlan.Line

    var body: some View {
        let removed = line.losses.compactMap(removal)
        let dates = line.losses.compactMap(newDate)
        if !removed.isEmpty {
            Section {
                ForEach(removed, id: \.title) { LossRow(title: $0.title, detail: $0.detail) }
            } header: {
                Text("Removed from \(line.name) (\(removed.count))").foregroundStyle(palette.error)
            } footer: {
                Text("Overwrite removes what the backup doesn't have. To keep these, choose Merge.")
            }
            .themedRow()
        }
        if !dates.isEmpty {
            Section("New Dates for \(line.name) (\(dates.count))") {
                ForEach(dates, id: \.title) { LossRow(title: $0.title, detail: $0.detail, keepsStamp: true) }
            }
            .themedRow()
        }
    }

    private func removal(_ loss: ImportPlan.Loss) -> (title: String, detail: String?)? {
        switch loss {
        case .stamp(let place, let day): (model.catalog.title(place), day.map(text))
        case .count(let place, let from, let to): (model.catalog.title(place), "\(from) → \(to)")
        case .date: nil
        }
    }

    private func newDate(_ loss: ImportPlan.Loss) -> (title: String, detail: String?)? {
        guard case .date(let place, let from, let to) = loss else { return nil }
        return (model.catalog.title(place), "\(text(from)) → \(to.map(text) ?? String(localized: "No date"))")
    }

    private func text(_ day: CalendarDay) -> String {
        day.date()?.formatted(date: .abbreviated, time: .omitted) ?? day.rawValue
    }
}
