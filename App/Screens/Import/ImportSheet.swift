// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// The backup's pilots on top, each with where it goes; below, this device's roster as it will
/// be. Names are edited and "me" is picked on the roster itself.
struct ImportSheet: View {
    let pending: PendingImport
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var plan: ImportPlan
    @FocusState private var focusedName: String?
    @State private var width: CGFloat = 0
    /// The import has been made and the sheet is closing.
    @State private var isDone = false

    init(pending: PendingImport) {
        self.pending = pending
        _plan = State(initialValue: pending.plan)
    }

    var body: some View {
        NavigationStack {
            ThemedList {
                ImportBackupSection(plan: $plan, exportedAt: pending.exportedAt, wide: width >= 540)
                ImportRosterSection(plan: $plan, focusedName: $focusedName)
                ForEach(plan.roster) { ImportLossSections(line: $0) }
                if plan.settingsDiffer { ImportSettingsSection(plan: $plan) }
                ImportConfirmSection(plan: plan, importPilots: importPilots)
            }
            // iCloud can change this device's pilots while the sheet is open, or waiting to open.
            .onChange(of: model.logbook, initial: true) { _, latest in
                if !isDone { plan.update(current: latest) }
            }
            .onGeometryChange(for: CGFloat.self) {
                $0.size.width
            } action: {
                width = $0
            }
            .navigationTitle("Import Backup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: cancel) }
            }
        }
        .presentationDetents([.large])
    }

    private func cancel() { dismiss() }

    private func importPilots() {
        isDone = true
        model.applyImport(plan)
        dismiss()
    }
}
