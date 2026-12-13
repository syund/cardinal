// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI

/// Fields near the DC Flight Restricted Zone, each flown to or reached by car.
struct GroundVisitSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette

    var body: some View {
        @Bindable var model = model
        Section {
            ForEach(model.catalog.groundVisitChoices) { a in
                Toggle(isOn: $model[groundVisit: a.id]) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(a.id) — \(a.name)")
                        if a.groundVisit {
                            Text("Inside the DC Flight Restricted Zone").font(.caption).foregroundStyle(
                                palette.inkSecondary)
                        }
                    }
                }
                .accessibilityIdentifier("ground-\(a.id)")
            }
        } header: {
            Label("Go by car, not plane", systemImage: "car.fill")
        }.themedRow()
    }
}
