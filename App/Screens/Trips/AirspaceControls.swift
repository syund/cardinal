// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// One switch for a kind of airspace. Its second line says at which altitudes the areas are avoided,
/// or that the plan takes no notice of them.
struct AirspaceToggle: View {
    @Environment(UnitSettings.self) private var units
    @Environment(\.palette) private var palette
    let title: LocalizedStringKey
    @Binding var isOn: Bool
    let id: String
    let cruise: CruiseAltitudes?

    init(_ title: LocalizedStringKey, isOn: Binding<Bool>, id: String, cruise: CruiseAltitudes?) {
        self.title = title
        self._isOn = isOn
        self.id = id
        self.cruise = cruise
    }

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(isOn ? altitudes : String(localized: "Legs can go through them"))
                    .font(.caption).foregroundStyle(palette.inkSecondary)
            }
        }
        .accessibilityIdentifier(id)
    }

    private var altitudes: String {
        guard let band = cruise?.band else { return String(localized: "At all altitudes") }
        let low = units.altitude(feet: band.lowerBound)
        let high = units.altitude(feet: band.upperBound)
        return low == high
            ? String(localized: "At \(low)") : String(localized: "Between \(low) and \(high)")
    }
}

/// What is avoided whatever the switches say.
struct AlwaysAvoidedNote: View {
    @Environment(\.palette) private var palette

    var body: some View {
        Text("Prohibited areas are always avoided. The DC FRZ is avoided unless a leg starts or ends inside it.")
            .font(.caption).foregroundStyle(palette.inkSecondary)
            .accessibilityIdentifier("airspace-note")
    }
}

/// When the FAA last edited the bundled airspace data, shown in About.
enum AirspaceData {
    static var edited: String {
        let date = Airspace.standard.dataEdited.flatMap { try? Date($0, strategy: .iso8601.year().month().day()) }
        return date?.formatted(.dateTime.month(.abbreviated).day().year()) ?? String(localized: "Unknown")
    }
}
