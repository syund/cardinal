// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI
import UniformTypeIdentifiers

/// Everyone on this device. The "Me" badge marks whose device it is; "This Is Me" in a pilot's menu sets it.
struct CrewView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @State private var adding = false
    @State private var newName = ""
    @State private var removing: Pilot?
    @State private var resetting: Pilot?
    @State private var importing = false
    @State private var exporting = false

    /// A fresh install's lone pilot with nothing stamped takes the scan, as with a backup;
    /// otherwise the scan is a new pilot.
    private var scanDestination: ImportPlan.Destination {
        model.pilots.count == 1 && model.pilots[0].isEmpty ? .merge(model.pilots[0].id) : .new
    }

    var body: some View {
        NavigationStack {
            ThemedList {
                Section {
                    ForEach(model.pilots) {
                        CrewRow(pilot: $0, onRemove: { removing = $0 }, onReset: { resetting = $0 })
                    }
                } header: {
                    HStack {
                        Text("Pilots")
                        Spacer()
                        Text("\(model.pilots.count)")
                    }
                }
                Section {
                    Button {
                        newName = ""
                        adding = true
                    } label: {
                        RowLabel(title: "Add Pilot", icon: "person.badge.plus")
                    }
                    .accessibilityIdentifier("add-pilot")
                    ScanPassportRow(title: "Scan a Paper Passport", identifier: "scan-passport") { scanDestination }
                    Button {
                        exporting = true
                    } label: {
                        RowLabel(title: "Send or Save Pilots", icon: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("crew-export")
                    Button {
                        importing = true
                    } label: {
                        RowLabel(title: "Import Backup", icon: "square.and.arrow.down")
                    }
                    .accessibilityIdentifier("crew-import")
                }.themedRow()
            }
            .navigationTitle("Crew")
            .toolbar { UndoMenu() }
            .sheet(isPresented: $exporting) { ExportSheet() }
            .fileImporter(isPresented: $importing, allowedContentTypes: UTType.importable) { result in
                switch result {
                case .success(let url): model.startImport(from: url)
                case .failure(let e): model.importFailure = e.localizedDescription
                }
            }
            .alert("New Pilot", isPresented: $adding) {
                TextField("Name", text: $newName).textInputAutocapitalization(.words)
                Button("Add") { model.addPilot(named: newName) }
                Button("Cancel", role: .cancel) {}
            }
            .confirmationDialog(
                "Remove \(removing?.name ?? "")?", isPresented: Binding(whileSet: $removing), titleVisibility: .visible,
                presenting: removing
            ) { pilot in
                Button("Remove Pilot and Stamps", role: .destructive) { model.removePilot(pilot.id) }
            }
            .confirmationDialog(
                "Clear \(resetting?.name ?? "")'s name and stamps?", isPresented: Binding(whileSet: $resetting),
                titleVisibility: .visible,
                presenting: resetting
            ) { pilot in
                Button("Clear Name and Stamps", role: .destructive) { model.resetPilot(pilot.id) }
            }
        }
    }
}

private struct CrewRow: View {
    let pilot: Pilot
    let onRemove: (Pilot) -> Void
    let onReset: (Pilot) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var name = ""
    @FocusState private var editing: Bool

    var body: some View {
        let isMe = pilot.id == model.meID
        // At accessibility text sizes the text gets the full width and the menu goes under it.
        VStack(alignment: .leading, spacing: 8) {
            if typeSize.isAccessibilitySize {
                details(isMe: isMe)
                HStack {
                    Spacer()
                    menu(isMe: isMe)
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    details(isMe: isMe)
                    menu(isMe: isMe)
                }
            }
        }
        .themedRow()
        .onAppear { name = pilot.name }
        .onChange(of: pilot.name) { name = $1 }
        .onChange(of: editing) { if !$1 { commit() } }
    }

    /// Return ends editing rather than starting a new line.
    private var nameField: some View {
        TextField("Name", text: $name, axis: .vertical)
            .font(.headline)
            .textInputAutocapitalization(.words)
            .autocorrectionDisabled()
            .submitLabel(.done)
            .focused($editing)
            .onChange(of: name) {
                guard $1.contains("\n") else { return }
                name = $1.replacing("\n", with: "")
                editing = false
            }
            .accessibilityIdentifier("name-\(pilot.id)")
    }

    private func details(isMe: Bool) -> some View {
        let s = pilot.status(in: model.catalog)
        let taken = model.logbook.isNameTaken(name, except: pilot.id)
        return VStack(alignment: .leading, spacing: 3) {
            FlowLayout(spacing: 6, lineSpacing: 3) {
                // A wrapping field has no width of its own, so the name in hidden text sizes it
                // and the badge can follow a short name on the same line.
                Text(name.isEmpty ? "Name" : name).font(.headline).hidden().overlay(alignment: .topLeading) {
                    nameField
                }
                if isMe { MeBadge().accessibilityIdentifier("me-badge-\(pilot.id)") }
            }
            Group {
                if let level = s.level {
                    Text(
                        "\(s.airports)/\(s.totalAirports) airports · \(s.museums)/\(model.catalog.museums.count) museums · \(level.title)"
                    )
                } else {
                    Text(
                        "\(s.airports)/\(s.totalAirports) airports · \(s.museums)/\(model.catalog.museums.count) museums"
                    )
                }
            }
            .font(.caption).foregroundStyle(palette.inkSecondary)
            if taken {
                IconText("Name already used", icon: "exclamationmark.circle.fill")
                    .font(.caption.weight(.semibold)).foregroundStyle(palette.error)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func menu(isMe: Bool) -> some View {
        Menu {
            Button("This Is Me", systemImage: isMe ? "checkmark" : "person.crop.circle") { model.setMe(pilot.id) }
                .accessibilityIdentifier("me-\(pilot.id)")
            Button("Rename", systemImage: "pencil") { editing = true }
            if model.pilots.count > 1 {
                Button("Remove…", systemImage: "trash", role: .destructive) { onRemove(pilot) }
            } else {
                Button("Clear Name and Stamps…", systemImage: "arrow.counterclockwise", role: .destructive) {
                    onReset(pilot)
                }
            }
        } label: {
            Image(systemName: "ellipsis.circle").font(.title3).foregroundStyle(palette.accent)
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel("More for \(pilot.name)")
        .accessibilityIdentifier("more-\(pilot.id)")
    }

    /// A blank name, or one another pilot has, goes back to the old one.
    private func commit() {
        model.rename(pilot.id, to: name)
        name = model.pilots.first { $0.id == pilot.id }?.name ?? pilot.name
    }
}
