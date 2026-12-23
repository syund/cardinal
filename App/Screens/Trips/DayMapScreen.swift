// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// Which day's map fills the screen.
struct MapDay: Identifiable {
    let id: Int
}

/// A day's map as big as the screen, to move and zoom.
struct DayMapScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let day: Int

    var body: some View {
        let report = model.planReport?.days.first { $0.number == day }
        NavigationStack {
            Group {
                if let report {
                    DayMap(
                        plan: DayMapPlan(day: report, crew: report.crew, airspace: .standard, rules: report.rules),
                        isStill: false
                    )
                    // Sync can change the plan while the map is open. A new route gets a new map around it.
                    .id(report.route)
                } else {
                    Color.clear
                }
            }
            .ignoresSafeArea(.container, edges: .bottom)
            .themedBar()
            .navigationTitle("Day \(day)")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: report == nil, initial: true) { if report == nil { dismiss() } }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
