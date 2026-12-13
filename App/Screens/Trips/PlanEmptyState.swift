// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// Every field the plan covers is stamped already.
struct PlanEmptyState: View {
    @Environment(AppModel.self) private var model
    let report: PlanReport

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Nothing left to fly", systemImage: "checkmark.seal")
                .font(.headline)
            if model.planOptions.target == .next {
                Button("Plan every field left", action: planEveryField)
                    .buttonStyle(.bordered)
            }
            GroundNote(report: report)
        }
    }

    private func planEveryField() { model.planOptions.target = .all }
}
