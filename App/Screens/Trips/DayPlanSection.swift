// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// One flying day: its totals and route, then a row for each leg.
struct DayPlanSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    let day: DayReport
    let hasForeFlight: Bool
    let onScreen: OnScreenRows<String>

    var body: some View {
        let d = day
        let multi = model.flying.count > 1
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Group {
                    if d.day.closes {
                        Text("Day \(d.number) · \(d.day.stops.count) stops · finishes at \(model.home.id)")
                    } else {
                        Text("Day \(d.number) · \(d.day.stops.count) stops · night stop \(d.day.end.id)")
                    }
                }
                .font(.headline)
                Text(
                    "\(Int(d.distanceNM.rounded())) nm · \(PlanFormat.hoursMinutes(d.airborneMinutes)) airborne · \(PlanFormat.hoursMinutes(d.elapsedMinutes)) elapsed · ~\(PlanFormat.gallons(d.gallons)) gal"
                )
                .font(.caption).foregroundStyle(palette.inkSecondary)
                Text(d.route.joined(separator: " ")).font(.callout.monospaced()).textSelection(.enabled)
                ViewThatFits(in: .horizontal) {
                    HStack { RouteButtons(day: d, hasForeFlight: hasForeFlight) }
                    VStack(alignment: .leading) { RouteButtons(day: d, hasForeFlight: hasForeFlight) }
                }
            }
            .tracked("day-\(d.number)", in: onScreen)
            .themedRow()
            ForEach(Array(d.legs.enumerated()), id: \.offset) { _, leg in
                VStack(alignment: .leading, spacing: 2) {
                    let route = Text("\(leg.from.id) → \(leg.to.id)").font(.subheadline.monospaced())
                    let time = Text("\(Int(leg.nm.rounded())) nm · \(PlanFormat.hoursMinutes(leg.minutes))")
                        .font(.caption).foregroundStyle(palette.inkSecondary)
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            route
                            Spacer()
                            time
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            route
                            time
                        }
                    }
                    Text(leg.isReturn ? "home" : leg.to.name).font(.caption).foregroundStyle(palette.inkSecondary)
                    if !leg.isReturn {
                        if multi {
                            if leg.earnsStamp {
                                let names = model.pilots.filter { leg.neededBy.contains($0.id) }.map(\.name)
                                Group {
                                    if names.isEmpty {
                                        Text("Counts for no one")
                                    } else {
                                        Text("Counts for \(names.formatted(.list(type: .and)))")
                                    }
                                }
                                .font(.caption).foregroundStyle(palette.secondary)
                            }
                        } else if let n = leg.newStampNumber {
                            Text("Stamp #\(n)").font(.caption).foregroundStyle(palette.secondary)
                        } else if leg.earnsStamp {
                            Text("Already stamped").font(.caption).foregroundStyle(palette.inkSecondary)
                        }
                        ForEach(d.museums[leg.to.id] ?? [], id: \.museum.id) { m in
                            Label(
                                "\(m.museum.name) — \(([m.hop] + m.caveats).joined(separator: " · "))",
                                systemImage: "building.columns"
                            )
                            .font(.caption).foregroundStyle(palette.accent)
                        }
                    }
                }.themedRow()
            }
        }
    }
}
