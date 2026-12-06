// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// Pick the pilots to put in a backup file, then send it or save it. Starts with only "me".
struct ExportSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Set<String> = []
    @State private var saving = false

    var body: some View {
        let name = model.exportFilename(pilots: chosen)
        NavigationStack {
            ThemedList {
                Section {
                    ForEach(model.pilots) { row($0) }
                } header: {
                    Text("Pilots to include")
                }
                .themedRow()
                Section {
                    if !chosen.isEmpty {
                        ShareLink(
                            item: BackupFile(archive: model.backup(pilots: chosen), name: name),
                            preview: SharePreview("\(name).cardinal")
                        ) {
                            RowLabel(title: "Send", detail: "AirDrop, Messages, or Mail", icon: "square.and.arrow.up")
                        }
                        .accessibilityIdentifier("export-send")
                    } else {
                        RowLabel(title: "Send", detail: "AirDrop, Messages, or Mail", icon: "square.and.arrow.up")
                            .disabled(true)
                    }
                    Button {
                        saving = true
                    } label: {
                        RowLabel(title: "Save to Files", icon: "folder")
                    }
                    .disabled(chosen.isEmpty)
                    .accessibilityIdentifier("export-save")
                } header: {
                    if chosen.isEmpty {
                        Text("Choose at least one pilot.").foregroundStyle(palette.accent).font(
                            .subheadline.weight(.semibold)
                        )
                        .textCase(nil)
                    }
                }
                .themedRow()
            }
            .navigationTitle("Send or save pilots")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .fileExporter(
                isPresented: $saving,
                document: saving ? (try? model.exportData(pilots: chosen)).map(ExportFile.init) : nil,
                contentType: .cardinalBackup, defaultFilename: name
            ) { _ in }
        }
        .presentationDetents([.large])
        .onAppear { chosen = [model.meID] }
    }

    private func row(_ pilot: Pilot) -> some View {
        let on = chosen.contains(pilot.id)
        let s = pilot.status(in: model.catalog)
        return Button {
            if on { chosen.remove(pilot.id) } else { chosen.insert(pilot.id) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(palette.accent)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(pilot.name).font(.headline).foregroundStyle(palette.ink)
                        if pilot.id == model.meID { MeBadge() }
                    }
                    Text(
                        "\(s.airports)/\(s.totalAirports) airports · \(s.museums)/\(model.catalog.museums.count) museums"
                    )
                    .font(.caption).foregroundStyle(palette.inkSecondary)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("export-pilot-\(pilot.id)")
    }
}
