// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// The units this device shows. The FAA's flight-planning units are the starting choice.
struct UnitsSection: View {
    @Environment(UnitSettings.self) private var units

    var body: some View {
        @Bindable var units = units
        Section {
            UnitPicker("Distance", selection: $units.distance, id: "unit-distance", choices: DistanceUnit.allCases) {
                "\($0.title) (\($0.symbol))"
            }
            UnitPicker("Speed", selection: $units.speed, id: "unit-speed", choices: SpeedUnit.allCases) {
                "\($0.title) (\($0.symbol))"
            }
            UnitPicker("Fuel", selection: $units.fuel, id: "unit-fuel", choices: FuelUnit.allCases) {
                "\($0.title) (\($0.symbol))"
            }
            UnitPicker("Altitude", selection: $units.altitude, id: "unit-altitude", choices: AltitudeUnit.allCases) {
                "\($0.title) (\($0.symbol))"
            }
            if !units.isStandard {
                Button("Use FAA Units", action: units.reset).accessibilityIdentifier("unit-reset")
            }
        } header: {
            Text("Units")
        } footer: {
            Text("Used on every screen of this device. Backups and other devices are not affected.")
        }.themedRow()
    }
}

private struct UnitPicker<Value: Hashable>: View {
    let title: LocalizedStringKey
    @Binding var selection: Value
    let id: String
    let choices: [Value]
    let label: (Value) -> String

    init(
        _ title: LocalizedStringKey, selection: Binding<Value>, id: String, choices: [Value],
        label: @escaping (Value) -> String
    ) {
        self.title = title
        self._selection = selection
        self.id = id
        self.choices = choices
        self.label = label
    }

    var body: some View {
        MenuPicker(title, selection: $selection, value: Text(label(selection))) {
            ForEach(choices, id: \.self) { Text(label($0)).tag($0) }
        }
        .accessibilityIdentifier(id)
    }
}
