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
    @Environment(UnitSettings.self) private var units
    @Environment(\.palette) private var palette
    let report: PlanReport

    var body: some View {
        let r = report
        VStack(alignment: .leading, spacing: 6) {
            Text("\(r.days.count) flying days · \(r.stopCount) stops · \(units.distance(nm: r.distanceNM))")
                .font(.headline)
            Text(
                "\(PlanFormat.hoursMinutes(r.airborneMinutes)) airborne · ~\(units.fuel(gallons: r.gallons, digits: 0))"
            )
            .foregroundStyle(palette.inkSecondary)
            if !r.avoided.isEmpty {
                IconText(
                    "Goes around \(r.avoided.formatted(.list(type: .and)))",
                    icon: "arrow.triangle.turn.up.right.diamond"
                )
                .font(.caption).foregroundStyle(palette.inkSecondary)
                .accessibilityIdentifier("airspace-avoided")
            }
            if !r.crossed.isEmpty {
                IconText(AirspaceText.crosses(r.crossed), icon: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(palette.warning)
            }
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
                IconText("\($0.museum.name): \($0.hop(units)) from \($0.field.id)", icon: "building.columns")
                    .font(.caption).foregroundStyle(palette.inkSecondary)
            }
            GroundNote(report: r)
        }
        .accessibilityIdentifier("trip-summary")
    }
}
