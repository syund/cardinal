// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI
import UIKit

/// The backup's pilots on top, each with where it goes; below, this device's roster as it will
/// be. Names are edited and "me" is picked on the roster itself.
struct ImportSheet: View {
    let pending: PendingImport
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var plan: ImportPlan
    @FocusState private var focusedName: String?
    @State private var width: CGFloat = 0
    private let device = UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"

    init(pending: PendingImport) {
        self.pending = pending
        _plan = State(initialValue: pending.plan)
    }

    var body: some View {
        NavigationStack {
            ThemedList {
                backupSection
                resultSection
                if settingsDiffer { settingsSection }
                importSection
            }
            .onGeometryChange(for: CGFloat.self) {
                $0.size.width
            } action: {
                width = $0
            }
            .navigationTitle("Import backup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .presentationDetents([.large])
    }

    // MARK: The backup's pilots

    private var backupSection: some View {
        Section {
            // Every row takes the same shape: menus beside the names when the sheet is wide,
            // under them otherwise.
            ForEach(plan.choices) { c in
                Group {
                    if width >= 540 {
                        HStack(spacing: 10) {
                            pilotLabel(c)
                            Spacer(minLength: 8)
                            destinationMenu(c)
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            pilotLabel(c)
                            destinationMenu(c)
                        }
                    }
                }
                .padding(.vertical, 2)
            }
        } header: {
            Text("In the backup from \(pending.exportedAt.formatted(date: .abbreviated, time: .omitted))")
        }
        .themedRow()
    }

    private func pilotLabel(_ c: ImportPlan.Choice) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(c.pilot.name).font(.headline)
            Text(stats(c.pilot.airportCount, c.pilot.museumCount)).font(.caption).foregroundStyle(.secondary)
        }
        .fixedSize()
    }

    private func destinationMenu(_ c: ImportPlan.Choice) -> some View {
        let skip = c.destination == .skip
        // Every menu is as wide as the longest choice in any row, so picking another doesn't
        // resize it and the menus line up. The sizing sits outside the Menu, which flattens its label.
        return ZStack {
            ForEach(allTitles, id: \.self) { menuLabel($0, icon: "plus") }.hidden()
            Menu {
                Picker(
                    "Goes to",
                    selection: Binding(
                        get: { c.destination },
                        set: { d in
                            if let i = plan.choices.firstIndex(where: { $0.id == c.id }) {
                                plan.choices[i].destination = d
                            }
                        })
                ) {
                    ForEach(plan.destinations(for: c.id), id: \.self) { d in
                        Label(title(d, c), systemImage: icon(d, c)).tag(d)
                    }
                }
            } label: {
                menuLabel(title(c.destination, c), icon: icon(c.destination, c))
            }
            .frame(maxWidth: .infinity)
            .accessibilityLabel("\(c.pilot.name): \(title(c.destination, c))")
            .accessibilityIdentifier("import-dest-\(c.id)")
        }
        .fixedSize()
        .foregroundStyle(skip ? palette.inkSecondary : palette.accent)
        .background(Capsule().fill((skip ? palette.inkSecondary : palette.accent).opacity(0.14)))
    }

    private func menuLabel(_ text: String, icon: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.caption.weight(.bold)).frame(width: 14)
            Text(text).lineLimit(1)
            Spacer(minLength: 0)
            Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.bold))
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 10).padding(.vertical, 6)
    }

    private var allTitles: [String] {
        var seen = Set<String>()
        return plan.choices.flatMap { c in plan.destinations(for: c.id).map { title($0, c) } }
            .filter { seen.insert($0).inserted }
    }

    private func devicePilot(_ id: String) -> Pilot? { plan.current.pilots.first { $0.id == id } }

    private func title(_ d: ImportPlan.Destination, _ c: ImportPlan.Choice) -> String {
        switch d {
        case .skip: String(localized: "Don't import")
        case .new: String(localized: "Add as new pilot")
        case .merge(let x): String(localized: "Merge with \(devicePilot(x)?.name ?? String(localized: "pilot"))")
        case .overwrite(let x): String(localized: "Overwrite \(devicePilot(x)?.name ?? String(localized: "pilot"))")
        }
    }

    private func icon(_ d: ImportPlan.Destination, _ c: ImportPlan.Choice) -> String {
        switch d {
        case .skip: "xmark"
        case .new: "plus"
        case .merge: "arrow.triangle.merge"
        case .overwrite: "arrow.down.doc"
        }
    }

    // MARK: The roster afterward

    private var resultSection: some View {
        let needsMe = plan.issues.contains(.noMe)
        let count = plan.roster.count
        return Section {
            ForEach(plan.roster) { resultRow($0) }
            if plan.roster.isEmpty { Text("No pilots").foregroundStyle(.secondary) }
        } header: {
            HStack {
                Text("On this \(device) after import")
                Spacer()
                if count > Logbook.maxPilots {
                    Text("\(count) of \(Logbook.maxPilots) pilots").foregroundStyle(.red)
                }
            }
        } footer: {
            Label(
                "Tap the circle by your name.", systemImage: needsMe ? "hand.point.up.left.fill" : "circle.inset.filled"
            )
            .foregroundStyle(needsMe ? palette.accent : palette.inkSecondary)
            .font(needsMe ? .footnote.weight(.semibold) : .footnote)
        }
        .themedRow()
    }

    private func resultRow(_ line: ImportPlan.Line) -> some View {
        let isMe = plan.resolvedMe == line.entry
        let editable = if case .backup = line.entry { true } else { false }
        let clash = editable && plan.hasClash(line.entry)
        let blank = line.name.isEmpty
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            Button {
                plan.me = line.entry
            } label: {
                Image(systemName: isMe ? "largecircle.fill.circle" : "circle")
                    .font(.title3).foregroundStyle(palette.accent)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(isMe ? "\(line.name), you" : "Mark \(line.name) as you")
            .accessibilityIdentifier("import-me-\(entryID(line.entry))")
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    nameView(line)
                    if isMe { MeBadge() }
                }
                Text(caption(line)).font(.caption).foregroundStyle(.secondary)
                if clash { problem("Name already used") }
                if blank { problem("Needs a name") }
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder private func nameView(_ line: ImportPlan.Line) -> some View {
        if case .backup(let id) = line.entry, let i = plan.choices.firstIndex(where: { $0.id == id }) {
            TextField("Name", text: $plan.choices[i].name)
                .font(.headline)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($focusedName, equals: id)
                .accessibilityIdentifier("import-name-\(id)")
                .fixedSize()
            Image(systemName: "pencil").font(.caption).foregroundStyle(.secondary)
                .onTapGesture { focusedName = id }
                .accessibilityHidden(true)
        } else {
            Text(line.name).font(.headline).foregroundStyle(palette.ink)
        }
    }

    private func problem(_ text: LocalizedStringKey) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "exclamationmark.circle.fill")
            Text(text)
        }
        .font(.caption.weight(.semibold)).foregroundStyle(.red)
    }

    private func entryID(_ e: ImportPlan.Entry) -> String {
        switch e {
        case .device(let id), .backup(let id): id
        }
    }

    private func caption(_ line: ImportPlan.Line) -> String {
        switch line.source {
        case .device: return String(localized: "Unchanged · \(stats(line.airports, line.museums))")
        case .backup: return String(localized: "New · \(stats(line.airports, line.museums))")
        case .merged where !line.changed: return String(localized: "Unchanged · \(stats(line.airports, line.museums))")
        case .merged:
            let airports = withChange(
                String(localized: "\(line.airports) airports"), added: line.airportsAdded, removed: line.airportsRemoved
            )
            let museums = withChange(
                String(localized: "\(line.museums) museums"), added: line.museumsAdded, removed: line.museumsRemoved)
            return String(localized: "After merge · \(airports) · \(museums)")
        case .overwritten: return String(localized: "After overwrite · \(stats(line.airports, line.museums))")
        }
    }

    /// "34 airports (+30)": the total after a merge, and what changes.
    private func withChange(_ total: String, added: Int, removed: Int) -> String {
        let change = [added > 0 ? "+\(added)" : nil, removed > 0 ? "−\(removed)" : nil].compactMap { $0 }
        return change.isEmpty ? total : "\(total) (\(change.joined(separator: ", ")))"
    }

    // MARK: Settings

    private var settingsDiffer: Bool {
        let a = plan.current.settings
        let b = plan.incoming.settings
        return a.home != b.home || a.plan != b.plan || a.groundVisits != b.groundVisits
    }

    private var settingsSection: some View {
        let here = plan.current.settings.home
        let there = plan.incoming.settings.home
        let homes = here != there
        return Section("Home field and trip settings") {
            Picker("Home field and trip settings", selection: $plan.useBackupSettings) {
                Text(homes ? "Keep \(here)" : "Keep current").tag(false)
                Text(homes ? "Use \(there)" : "Use backup's").tag(true)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("import-settings")
        }
        .themedRow()
    }

    // MARK: Import

    private var importSection: some View {
        let issues = plan.issues
        let count = plan.choices.filter(\.included).count
        return Section {
            Button {
                model.applyImport(plan)
                dismiss()
            } label: {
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
                Text(message(first)).foregroundStyle(palette.accent).font(.subheadline.weight(.semibold))
                    .textCase(nil)
            }
        }
    }

    private func message(_ issue: ImportPlan.Issue) -> String {
        switch issue {
        case .noPilots: String(localized: "Choose at least one pilot to import.")
        case .blankName: String(localized: "Give every pilot a name.")
        case .duplicateName(let n): String(localized: "Two pilots are named \(n). Rename one, or pick Merge with \(n).")
        case .tooManyPilots(let n): String(localized: "That's \(n) pilots. Cardinal holds \(Logbook.maxPilots).")
        case .noMe: String(localized: "Tap the circle by your name.")
        }
    }

    private func stats(_ airports: Int, _ museums: Int) -> String {
        String(localized: "\(airports) airports · \(museums) museums")
    }
}
