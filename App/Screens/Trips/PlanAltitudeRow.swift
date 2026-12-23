// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// The cruising altitude one way, optional. Left blank, it shows and takes the other way's; with
/// both blank, areas are avoided at all altitudes.
struct PlanAltitudeRow: View {
    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: LocalizedStringKey
    let unit: AltitudeUnit
    let id: String
    @Binding var value: Double?
    /// The altitude the other way, in the same unit.
    let other: Double?
    var focused: FocusState<String?>.Binding

    init(
        _ title: LocalizedStringKey, unit: AltitudeUnit, id: String, value: Binding<Double?>, other: Double?,
        focused: FocusState<String?>.Binding
    ) {
        self.title = title
        self.unit = unit
        self.id = id
        self._value = value
        self.other = other
        self.focused = focused
    }

    private static let format = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0))

    var body: some View {
        // "Optional" and the unit need more room than the other fields, so this row stacks one size sooner.
        let stacked = typeSize >= .xxxLarge
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout())
        layout {
            Text(title)
            if !stacked { Spacer() }
            HStack {
                TextField(
                    title, value: $value, format: Self.format,
                    prompt: other.map { Text($0, format: Self.format) } ?? Text("Optional")
                )
                .keyboardType(.numberPad).multilineTextAlignment(stacked ? .leading : .trailing)
                .frame(maxWidth: stacked ? .infinity : 80)
                .focused(focused, equals: id)
                .accessibilityIdentifier("plan-\(id)")
                .accessibilityHint(
                    other == nil
                        ? "Above sea level. Leave blank to avoid areas at all altitudes."
                        : "Above sea level. Leave blank to use the same altitude both ways.")
                Text("\(unit.symbol) MSL").foregroundStyle(palette.inkSecondary).frame(
                    minWidth: 34, alignment: .leading)
            }
        }
        .frame(minHeight: 44)
        .contentShape(.rect)
        .onTapGesture(perform: startEditing)
    }

    private func startEditing() { focused.wrappedValue = id }
}
