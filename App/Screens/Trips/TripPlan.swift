// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// The plan: a summary, then a section for each flying day.
struct TripPlan: View {
    @Environment(AppModel.self) private var model
    let onScreen: OnScreenRows<String>
    let hasForeFlight: Bool

    var body: some View {
        if model.flying.isEmpty {
            Section("Plan") {
                Label("Pick who's flying", systemImage: "person.2").font(.headline)
            }.themedRow()
        } else if let report = model.planReport {
            if report.days.isEmpty {
                Section("Plan") { PlanEmptyState(report: report) }.themedRow()
            } else {
                Section("Plan") { PlanSummary(report: report).tracked("summary", in: onScreen) }.themedRow()
                ForEach(report.days, id: \.number) {
                    DayPlanSection(day: $0, hasForeFlight: hasForeFlight, onScreen: onScreen)
                }
            }
        }
    }
}
