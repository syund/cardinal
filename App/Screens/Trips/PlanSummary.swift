// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// The whole trip at a glance, and what each pilot gains from it.
struct PlanSummary: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    let report: PlanReport

    var body: some View {
        let r = report
        VStack(alignment: .leading, spacing: 6) {
            Text("\(r.days.count) flying days · \(r.stopCount) stops · \(Int(r.distanceNM.rounded())) nm")
                .font(.headline)
            Text("\(PlanFormat.hoursMinutes(r.airborneMinutes)) airborne · ~\(Int(r.gallons.rounded())) gal")
                .foregroundStyle(palette.inkSecondary)
            ForEach(r.gains, id: \.pilotID) { g in
                if let p = model.pilots.first(where: { $0.id == g.pilotID }) {
                    Group {
                        if g.museums > 0 {
                            Text(
                                "\(p.name) +\(g.airports) → \(g.airportsAfter)/\(model.catalog.airports.count) · +\(g.museums) museums → \(g.museumsAfter)/\(model.catalog.museums.count)"
                            )
                        } else {
                            Text("\(p.name) +\(g.airports) → \(g.airportsAfter)/\(model.catalog.airports.count)")
                        }
                    }
                    .font(.subheadline)
                }
            }
            ForEach(r.atHome, id: \.museum.id) {
                IconText("\($0.museum.name): \($0.hop) from \(model.home.id)", icon: "building.columns")
                    .font(.caption).foregroundStyle(palette.inkSecondary)
            }
            GroundNote(report: r)
        }
        .accessibilityIdentifier("trip-summary")
    }
}
