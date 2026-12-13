// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI

/// Two named options side by side. The label is hidden on screen, where the options speak for
/// themselves, and read by VoiceOver. At accessibility text sizes it is a menu with its label.
struct PlanChoice<Value: Hashable>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let label: LocalizedStringKey
    @Binding var selection: Value
    let id: String
    let options: [(Value, LocalizedStringKey)]

    init(
        _ label: LocalizedStringKey, selection: Binding<Value>, id: String, options: [(Value, LocalizedStringKey)]
    ) {
        self.label = label
        self._selection = selection
        self.id = id
        self.options = options
    }

    var body: some View {
        // A segmented control keeps its small text at accessibility sizes; a menu's text grows.
        let value = Text(options.first { $0.0 == selection }?.1 ?? "")
        Group {
            if typeSize.isAccessibilitySize {
                MenuPicker(label, selection: $selection, value: value) {
                    ForEach(options, id: \.0) { Text($0.1).tag($0.0) }
                }
            } else {
                Picker(label, selection: $selection) {
                    ForEach(options, id: \.0) { Text($0.1).tag($0.0) }
                }
                .pickerStyle(.segmented).labelsHidden()
            }
        }
        .accessibilityIdentifier(id)
    }
}
