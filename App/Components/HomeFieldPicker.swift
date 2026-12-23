// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// The field trips start from: one of the program's Virginia fields, or any other public-use airport
/// in the US, found by its code, name or city.
struct HomeFieldPicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette

    var body: some View {
        NavigationLink {
            HomeFieldList()
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("Home field")
                Text("\(model.home.id) — \(model.home.name)").font(.subheadline).foregroundStyle(palette.accent)
            }
        }
        .accessibilityIdentifier("home-field")
    }
}

private struct HomeFieldList: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    private static let mostShown = 60

    var body: some View {
        let found = HomeFields.standard.search(query)
        let shown = found.prefix(Self.mostShown)
        ThemedList {
            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                Section("Virginia fields") {
                    ForEach(model.catalog.airportsAToZ) { a in
                        row(id: a.id, title: a.name, detail: nil)
                    }
                }.themedRow()
                Section {
                    Label(
                        "Search for any other airport in the US by its code, name or city.",
                        systemImage: "magnifyingglass"
                    )
                    .font(.callout).foregroundStyle(palette.inkSecondary)
                }.themedRow()
            } else if found.isEmpty {
                Section {
                    Text("No airport matches “\(query)”.").foregroundStyle(palette.inkSecondary)
                }.themedRow()
            } else {
                Section {
                    ForEach(shown) { f in
                        row(id: f.id, title: f.name, detail: "\(f.city), \(f.state)")
                    }
                } header: {
                    Text("\(found.count) found")
                } footer: {
                    if shown.count < found.count {
                        Text("These are the first \(shown.count). Type more to narrow them down.")
                    }
                }.themedRow()
            }
        }
        .navigationTitle("Home Field")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Code, name or city")
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
    }

    private func row(id: String, title: String, detail: String?) -> some View {
        Button {
            model.homeID = id
            dismiss()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(id) — \(title)").foregroundStyle(palette.ink)
                    if let detail { Text(detail).font(.caption).foregroundStyle(palette.inkSecondary) }
                }
                Spacer()
                if id == model.home.id { Image(systemName: "checkmark").foregroundStyle(palette.accent) }
            }
            .contentShape(.rect)
        }
        .accessibilityIdentifier("home-\(id)")
        .accessibilityAddTraits(id == model.home.id ? .isSelected : [])
    }
}
