// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI

/// A number in the trip settings. The whole row takes a tap and opens the keyboard. The unit
/// stays beside the value.
struct PlanNumberRow: View {
    @Environment(\.palette) private var palette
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
        HStack {
            Text(title)
            Spacer()
            TextField(title, value: $value, format: .number)
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(maxWidth: 70)
                .focused(focused, equals: id)
                .accessibilityIdentifier("plan-\(id)")
            Text(unit).foregroundStyle(palette.inkSecondary).frame(minWidth: 34, alignment: .leading)
        }
        .frame(minHeight: 44)
        .contentShape(.rect)
        .onTapGesture(perform: startEditing)
    }

    private func startEditing() { focused.wrappedValue = id }
}
