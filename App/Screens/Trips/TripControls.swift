// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// The trip's settings: who flies, the kind of trip, what to plan for, and speed and fuel.
struct TripControls: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Binding var paceOpen: Bool
    var focused: FocusState<String?>.Binding

    var body: some View {
        @Bindable var model = model
        let options = model.planOptions
        if model.pilots.count > 1 {
            Section {
                FlyingPicker()
            } header: {
                let count = Text("\(model.flying.count) of \(model.pilots.count)")
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text("Who's flying")
                        Spacer()
                        count
                    }
                    VStack(alignment: .leading) {
                        Text("Who's flying")
                        count
                    }
                }
            }.themedRow()
        }
        Section("Trip") {
            HomeFieldPicker()
            PlanChoice(
                "Trip style", selection: $model.planOptions.mode, id: "plan-mode",
                options: [(.home, "Home each night"), (.tour, "Overnight tour")])
        }.themedRow()
        Section("Plan for") {
            PlanChoice(
                "Plan for", selection: $model.planOptions.target, id: "plan-target",
                options: [(.all, "Every field left"), (.next, nextLevelLabel)])
            if model.flying.count > 1 {
                PlanChoice(
                    "Fields to visit", selection: $model.planOptions.coverage, id: "plan-coverage",
                    options: [(.all, "Fields none of us have"), (.any, "Fields any of us need")])
            }
            Toggle(isOn: $model.planOptions.museums) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Museum stops")
                    Text("By crew car from the field").font(.caption).foregroundStyle(palette.inkSecondary)
                }
            }
            .accessibilityIdentifier("plan-museums")
        }.themedRow()
        Section {
            DisclosureGroup(isExpanded: $paceOpen) {
                PlanNumberRow(
                    "Airspeed", unit: "kt", id: "tas", value: $model.planOptions.tas, focused: focused)
                PlanNumberRow(
                    "Fuel burn", unit: "gph", id: "gph", value: $model.planOptions.gph, focused: focused)
                PlanNumberRow(
                    "Time on the ground per stop", unit: "min", id: "gnd",
                    value: $model.planOptions.groundMinutes, focused: focused)
                PlanNumberRow(
                    "Length of a flying day", unit: "hours", id: "budget",
                    value: $model.planOptions.budgetHours, focused: focused)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Speed, fuel, and timing")
                    Text(
                        "\(oneDecimal(options.tas)) kt · \(oneDecimal(options.gph)) gph · \(oneDecimal(options.groundMinutes)) min per stop · \(oneDecimal(options.budgetHours)) h a day"
                    )
                    .font(.caption).foregroundStyle(palette.inkSecondary)
                }
            }
            .accessibilityIdentifier("plan-pace")
        }.themedRow()
    }

    /// One pilot: the level they'd reach. Several: each reaches their own next level.
    private var nextLevelLabel: LocalizedStringKey {
        let f = model.flying
        if f.count > 1 { return "Everyone's next level" }
        guard let next = f.first.flatMap({ $0.status(in: model.catalog).next }) else { return "Next level" }
        return "Reach \(next.title)"
    }

    private func oneDecimal(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(0...1))) }
}
