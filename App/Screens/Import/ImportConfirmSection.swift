// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// The import button, and the first thing stopping it.
struct ImportConfirmSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    let plan: ImportPlan

    var body: some View {
        let issues = plan.issues
        let count = plan.choices.count(where: \.included)
        Section {
            Button(action: importPilots) {
                Text("Import \(count) pilots")
                    .font(.headline)
                    .foregroundStyle(palette.onAccent)
                    .frame(maxWidth: .infinity, minHeight: 34)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!issues.isEmpty)
            .accessibilityIdentifier("import-confirm")
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        } header: {
            // "Who is you" is already asked under the roster.
            if let first = issues.first(where: { $0 != .noMe }) {
                Text(ImportPlan.message(first)).foregroundStyle(palette.accent).font(.subheadline.weight(.semibold))
                    .textCase(nil)
            }
        }
    }

    private func importPilots() {
        model.applyImport(plan)
        dismiss()
    }
}
