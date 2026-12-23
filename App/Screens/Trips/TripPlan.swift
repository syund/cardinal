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
    @Binding var legsShown: Set<Int>
    @Binding var mapDay: MapDay?

    var body: some View {
        if model.flying.isEmpty {
            Section("Plan") {
                Label("Pick who's flying", systemImage: "person.2").font(.headline)
            }.themedRow()
        } else if let report = model.planReport {
            if report.days.isEmpty {
                Section {
                    PlanEmptyState(report: report)
                } header: {
                    PlanHeader()
                }.themedRow()
            } else {
                Section {
                    PlanSummary(report: report).tracked("summary", in: onScreen)
                } header: {
                    PlanHeader()
                }.themedRow()
                ForEach(report.days, id: \.number) {
                    DayPlanSection(
                        day: $0, hasForeFlight: hasForeFlight, onScreen: onScreen, legsShown: $legsShown,
                        mapDay: $mapDay)
                }
            }
        } else {
            Section("Plan") {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Planning your trip…")
                }
            }.themedRow()
        }
    }
}

/// The plan's title. When a new plan takes longer than a moment to make, it says that the one below
/// is about to change.
private struct PlanHeader: View {
    @Environment(AppModel.self) private var model
    @State private var isSlow = false

    var body: some View {
        HStack {
            Text("Plan")
            Spacer()
            if isSlow, model.isPlanning {
                ProgressView().controlSize(.small)
                Text("Updating…")
            }
        }
        .task(id: model.isPlanning) {
            isSlow = false
            guard model.isPlanning else { return }
            try? await Task.sleep(for: .milliseconds(500))
            if !Task.isCancelled { isSlow = true }
        }
    }
}
