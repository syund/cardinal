// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// A picker row that opens a menu. When the system row would cut the chosen value short, the row
/// shows the title above the whole value and lets it wrap.
struct MenuPicker<Value: Hashable, Options: View>: View {
    @Environment(\.palette) private var palette
    let title: LocalizedStringKey
    @Binding var selection: Value
    /// The chosen option as the menu lists it.
    let value: Text
    @ViewBuilder let options: () -> Options

    init(
        _ title: LocalizedStringKey, selection: Binding<Value>, value: Text,
        @ViewBuilder options: @escaping () -> Options
    ) {
        self.title = title
        self._selection = selection
        self.value = value
        self.options = options
    }

    var body: some View {
        let picker = Picker(title, selection: $selection, content: options)
        ViewThatFits(in: .horizontal) {
            picker
            Menu {
                picker
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).foregroundStyle(palette.ink)
                    HStack(alignment: .firstTextBaseline) {
                        value
                        Image(systemName: "chevron.up.chevron.down").imageScale(.small)
                    }
                    .foregroundStyle(palette.accent)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

/// The home field, used by Trips and Settings.
struct HomeFieldPicker: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        MenuPicker(
            "Home field", selection: Binding(get: { model.home.id }, set: { model.setHome($0) }),
            value: Text(Self.label(model.home))
        ) {
            ForEach(model.catalog.airports.sorted { $0.id < $1.id }) { Text(Self.label($0)).tag($0.id) }
        }
    }

    private static func label(_ a: Airport) -> String { "\(a.id) — \(a.name)" }
}
