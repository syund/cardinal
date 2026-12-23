// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// Send or save a backup, open one, or export the stamps as a spreadsheet.
struct BackupSection: View {
    @Environment(AppModel.self) private var model
    @Binding var exporting: SettingsExport?
    @Binding var importing: Bool

    var body: some View {
        Section {
            ShareLink(
                item: BackupFile(archive: model.backup(), name: model.exportFilename),
                preview: SharePreview("\(model.exportFilename).cardinal")
            ) {
                RowLabel(title: "Send Backup", detail: "AirDrop, Messages, or Mail", icon: "square.and.arrow.up")
            }
            Button(action: saveBackup) {
                RowLabel(title: "Save Backup to Files", icon: "folder")
            }
            .accessibilityIdentifier("export-json")
            Button(action: openBackup) {
                RowLabel(title: "Import Backup", detail: "Open a backup file", icon: "square.and.arrow.down")
            }
            .accessibilityIdentifier("import")
            Button(action: exportStamps) {
                RowLabel(title: "Export Stamps as CSV", detail: "For Numbers or Excel", icon: "tablecells")
            }
        } header: {
            Text("Backup")
        } footer: {
            Text("A backup holds every pilot and stamp, your home field, and your trip settings.")
        }
        .themedRow()
    }

    private func saveBackup() {
        do {
            exporting = SettingsExport(file: ExportFile(data: try model.exportData()), contentType: .cardinalBackup)
        } catch { model.exportFailure = error.localizedDescription }
    }
    private func openBackup() { importing = true }
    private func exportStamps() {
        exporting = SettingsExport(
            file: ExportFile(data: Data(model.exportCSV().utf8)), contentType: .commaSeparatedText)
    }
}
