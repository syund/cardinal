// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI

/// A number in the trip settings. The whole row takes a tap and opens the keyboard. The unit
/// stays beside the value. At accessibility text sizes the title sits above the value so neither
/// is cut off.
struct PlanNumberRow: View {
    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: LocalizedStringKey
    let unit: LocalizedStringKey
    let id: String
    @Binding var value: Double
    var focused: FocusState<String?>.Binding

    init(
        _ title: LocalizedStringKey, unit: LocalizedStringKey, id: String, value: Binding<Double>,
        focused: FocusState<String?>.Binding
    ) {
        self.title = title
        self.unit = unit
        self.id = id
        self._value = value
        self.focused = focused
    }

    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout())
        layout {
            Text(title)
            if !stacked { Spacer() }
            HStack {
                TextField(title, value: $value, format: .number.precision(.fractionLength(0...1)))
                    .keyboardType(.decimalPad).multilineTextAlignment(stacked ? .leading : .trailing)
                    .frame(maxWidth: stacked ? .infinity : 70)
                    .focused(focused, equals: id)
                    .accessibilityIdentifier("plan-\(id)")
                Text(unit).foregroundStyle(palette.inkSecondary).frame(minWidth: 34, alignment: .leading)
            }
        }
        .frame(minHeight: 44)
        .contentShape(.rect)
        .onTapGesture(perform: startEditing)
    }

    private func startEditing() { focused.wrappedValue = id }
}
