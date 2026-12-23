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
    @Environment(UnitSettings.self) private var units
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
            Toggle("Museum stops", isOn: $model.planOptions.museums)
                .accessibilityIdentifier("plan-museums")
            AirspaceToggle(
                "Avoid restricted areas", isOn: $model.planOptions.avoidRestricted, id: "plan-avoid-restricted",
                cruise: options.cruise)
            AirspaceToggle(
                "Avoid MOAs", isOn: $model.planOptions.avoidMOAs, id: "plan-avoid-moas", cruise: options.cruise)
            AlwaysAvoidedNote()
        }.themedRow()
        Section {
            DisclosureGroup(isExpanded: $paceOpen) {
                PlanNumberRow(
                    "Airspeed", unit: LocalizedStringKey(units.speed.symbol), id: "tas",
                    value: converted(\.tas, units.speed.from(knots:), units.speed.knots(from:)), focused: focused)
                PlanNumberRow(
                    "Fuel burn", unit: LocalizedStringKey(units.fuel.rateSymbol), id: "gph",
                    value: converted(\.gph, units.fuel.from(gallons:), units.fuel.gallons(from:)), focused: focused)
                PlanNumberRow(
                    "Time on the ground per stop", unit: "min", id: "gnd",
                    value: $model.planOptions.groundMinutes, focused: focused)
                PlanNumberRow(
                    "Length of a flying day", unit: "h", id: "budget",
                    value: $model.planOptions.budgetHours, focused: focused)
                let east = altitude(\.eastAltitudeFeet)
                let west = altitude(\.westAltitudeFeet)
                PlanAltitudeRow(
                    "Eastbound altitude", unit: units.altitude, id: "altitude-east", value: east,
                    other: west.wrappedValue, focused: focused)
                PlanAltitudeRow(
                    "Westbound altitude", unit: units.altitude, id: "altitude-west", value: west,
                    other: east.wrappedValue, focused: focused)
                DepartureRow()
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Speed, fuel, altitude, and timing")
                    Text(paceSummary(options))
                        .font(.caption).foregroundStyle(palette.inkSecondary)
                }
            }
            .accessibilityIdentifier("plan-pace")
            WindStatusRow()
        }
        .themedRow()
    }

    /// A number the logbook keeps in the planner's unit, shown and typed in the pilot's. A field left
    /// as it was hands back the number it showed, rounded, which is not a change.
    private func converted(
        _ key: WritableKeyPath<PlanOptions, Double>, _ show: @escaping (Double) -> Double,
        _ store: @escaping (Double) -> Double
    ) -> Binding<Double> {
        Binding(
            get: { show(model.planOptions[keyPath: key]) },
            set: { typed in
                if oneDecimal(typed) == oneDecimal(show(model.planOptions[keyPath: key])) { return }
                model.planOptions[keyPath: key] = store(typed)
            })
    }

    /// An altitude the logbook keeps in feet, shown and typed in the pilot's unit. Zero is blank.
    private func altitude(_ key: WritableKeyPath<PlanOptions, Double?>) -> Binding<Double?> {
        Binding(
            get: { model.planOptions[keyPath: key].map(units.altitude.from(feet:)) },
            set: { typed in
                let shown = model.planOptions[keyPath: key].map(units.altitude.from(feet:))
                if typed?.rounded() == shown?.rounded() { return }
                model.planOptions[keyPath: key] = typed.flatMap { $0 > 0 ? units.altitude.feet(from: $0) : nil }
            })
    }

    private func paceSummary(_ o: PlanOptions) -> String {
        var parts = [
            units.speed(knots: o.tas), units.fuelRate(gph: o.gph),
            String(localized: "\(oneDecimal(o.groundMinutes)) min per stop"),
            String(localized: "\(oneDecimal(o.budgetHours)) h a day"),
        ]
        if let cruise = o.cruise { parts.append(units.altitudes(cruise)) }
        if let d = model.departure {
            parts.append(String(localized: "leaves \(d.formatted(.dateTime.weekday(.abbreviated).hour().minute()))"))
        }
        return parts.joined(separator: " · ")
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
