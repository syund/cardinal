// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI
import UniformTypeIdentifiers

/// Everyone on this device. The filled circle marks whose device it is, as on the import screen.
struct CrewView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @State private var adding = false
    @State private var newName = ""
    @State private var removing: Pilot?
    @State private var resetting: Pilot?
    @State private var importing = false
    @State private var exporting = false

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
                        Text("\(model.pilots.count) of \(Logbook.maxPilots)")
                    }
                } footer: {
                    if model.pilots.count > 1 {
                        Label("Tap the circle by your name.", systemImage: "circle.inset.filled")
                    }
                }
                Section {
                    Button {
                        newName = ""
                        adding = true
                    } label: {
                        RowLabel(title: "Add pilot", icon: "person.badge.plus")
                    }
                    .disabled(!model.logbook.canAddPilot)
                    .accessibilityIdentifier("add-pilot")
                    Button {
                        exporting = true
                    } label: {
                        RowLabel(title: "Send or save pilots", icon: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("crew-export")
                    Button {
                        importing = true
                    } label: {
                        RowLabel(title: "Import from a backup file", icon: "square.and.arrow.down")
                    }
                    .accessibilityIdentifier("crew-import")
                }.themedRow()
            }
            .navigationTitle("Crew")
            .sheet(isPresented: $exporting) { ExportSheet() }
            .fileImporter(isPresented: $importing, allowedContentTypes: UTType.importable) { result in
                switch result {
                case .success(let url): model.startImport(from: url)
                case .failure(let e): model.importFailure = e.localizedDescription
                }
            }
            .alert("New pilot", isPresented: $adding) {
                TextField("Name", text: $newName).textInputAutocapitalization(.words)
                Button("Add") { model.addPilot(named: newName) }
                Button("Cancel", role: .cancel) {}
            }
            .confirmationDialog(
                "Remove \(removing?.name ?? "")?",
                isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                titleVisibility: .visible
            ) {
                Button("Remove pilot and stamps", role: .destructive) {
                    if let r = removing { model.removePilot(r.id) }
                }
            }
            .confirmationDialog(
                "Clear \(resetting?.name ?? "")'s name and stamps?",
                isPresented: Binding(get: { resetting != nil }, set: { if !$0 { resetting = nil } }),
                titleVisibility: .visible
            ) {
                Button("Clear name and stamps", role: .destructive) { if let r = resetting { model.resetPilot(r.id) } }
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
        // At accessibility text sizes the text gets the full width and the buttons go under it.
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    details(isMe: isMe)
                    HStack {
                        meButton(isMe: isMe)
                        Spacer()
                        menu
                    }
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    meButton(isMe: isMe)
                    details(isMe: isMe)
                    menu
                }
            }
        }
        .themedRow()
        .onAppear { name = pilot.name }
        .onChange(of: pilot.name) { name = $1 }
        .onChange(of: editing) { if !$1 { commit() } }
    }

    private func meButton(isMe: Bool) -> some View {
        Button {
            model.setMe(pilot.id)
        } label: {
            Image(systemName: isMe ? "largecircle.fill.circle" : "circle").font(.title3).foregroundStyle(palette.accent)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(isMe ? "\(pilot.name), you" : "Mark \(pilot.name) as you")
        .accessibilityIdentifier("me-\(pilot.id)")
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
                name = $1.replacingOccurrences(of: "\n", with: "")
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
                if isMe { MeBadge() }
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
                    .font(.caption.weight(.semibold)).foregroundStyle(.red)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var menu: some View {
        Menu {
            Button("Rename", systemImage: "pencil") { editing = true }
            if model.pilots.count > 1 {
                Button("Remove…", systemImage: "trash", role: .destructive) { onRemove(pilot) }
            } else {
                Button("Clear name and stamps…", systemImage: "arrow.counterclockwise", role: .destructive) {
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
