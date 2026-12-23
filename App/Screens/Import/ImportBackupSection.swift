// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// The backup's pilots, each with where it goes.
struct ImportBackupSection: View {
    @Environment(\.palette) private var palette
    @Binding var plan: ImportPlan
    let exportedAt: Date
    /// Menus beside the names when the sheet is wide, under them otherwise.
    let wide: Bool

    var body: some View {
        Section {
            ForEach($plan.choices) { $c in
                // Every row takes the same shape, so a row keeps its identity when the sheet resizes.
                let layout =
                    wide
                    ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                layout {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.pilot.name).font(.headline)
                        Text(ImportPlan.stats(c.pilot.airportCount, c.pilot.museumCount))
                            .font(.caption).foregroundStyle(palette.inkSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
                    if wide { Spacer(minLength: 8) }
                    ImportDestinationMenu(choice: $c, plan: plan)
                }
                .padding(.vertical, 2)
            }
        } header: {
            Text("In the backup from \(exportedAt.formatted(date: .abbreviated, time: .omitted))")
        }
        .themedRow()
    }
}
