// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

struct MuseumsView: View {
    @Environment(AppModel.self) private var model
    @Environment(UnitSettings.self) private var units
    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var search = ""

    var body: some View {
        StampScreen(
            title: "Museums", mapTitle: "Museums Map", searchPrompt: "Museum, town, or field",
            search: $search, places: model.catalog.museums, order: matches.map(\.id)
        ) {
            if search.isEmpty { progress }
            Section {
                ForEach(matches) { MuseumRow(museum: $0) }
                if matches.isEmpty {
                    ContentUnavailableView.search.listRowBackground(Color.clear)
                }
            } header: {
                let needed = Text(
                    "\(min(model.status.museums, Level.requiredMuseums)) of \(Level.requiredMuseums) needed")
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text("Museums")
                        Spacer()
                        needed
                    }
                    VStack(alignment: .leading) {
                        Text("Museums")
                        needed
                    }
                }
            }
            if search.isEmpty { alsoNeeded }
        } callout: {
            MuseumRow(museum: $0)
        }
    }

    private var progress: some View {
        Section {
            PilotPicker()
            LevelRail(status: model.status)
        }.themedRow()
    }

    private var alsoNeeded: some View {
        Section("Also needed") {
            counter(
                "Safety seminar", id: "seminar", value: model.selected.seminar.value, set: model.setSeminar,
                done: model.status.hasSeminar, note: nil)
            counter(
                "Fly-in or event", id: "flyin", value: model.selected.flyIn.value, set: model.setFlyIn,
                done: model.status.hasFlyIn, note: flyInNote)
        }.themedRow()
    }

    private var matches: [Museum] {
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return model.catalog.museums }
        return model.catalog.museums.filter { m in
            [m.name, m.city, m.code, model.anchors[m.id]?.field.id ?? ""].contains {
                $0.localizedStandardContains(q)
            }
        }
    }

    /// A fifth museum stands in for the fly-in.
    private var flyInNote: LocalizedStringResource? {
        guard model.selected.flyIn.value == 0 else { return nil }
        return model.status.museums >= 5 ? "Covered by your 5th museum" : "Or visit a 5th museum"
    }

    private func counter(
        _ title: LocalizedStringResource, id: String, value: Int, set: @escaping (Int) -> Void, done: Bool,
        note: LocalizedStringResource?
    ) -> some View {
        // At accessibility text sizes the count and its buttons go under the title.
        let large = typeSize.isAccessibilitySize
        let layout =
            large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            HStack(spacing: 10) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.title3).foregroundStyle(palette.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    if let note { Text(note).font(.caption).foregroundStyle(palette.inkSecondary) }
                }
            }
            if !large { Spacer() }
            HStack(spacing: 10) {
                if value > 0 { Text("\(value)×").foregroundStyle(palette.accent).bold() }
                CountStepper(value: value, set: set)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue("\(value)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: if value < 99 { set(value + 1) }
            case .decrement: if value > 0 { set(value - 1) }
            @unknown default: break
            }
        }
        .accessibilityIdentifier(id)
    }
}

/// Minus and plus in the theme's accent; the system stepper's fill ignores the palette.
private struct CountStepper: View {
    @Environment(\.palette) private var palette
    let value: Int
    let set: (Int) -> Void

    var body: some View {
        HStack(spacing: 0) {
            step("minus", enabled: value > 0) { set(value - 1) }
            Rectangle().fill(palette.accent.opacity(0.25)).frame(width: 1, height: 18)
            step("plus", enabled: value < 99) { set(value + 1) }
        }
        .background(Capsule().fill(palette.accent.opacity(0.12)))
    }

    private func step(_ icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.body.weight(.semibold))
                .frame(width: 46, height: 44).contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(enabled ? palette.accent : palette.outline)
        .disabled(!enabled)
    }
}

struct MuseumRow: View {
    @Environment(AppModel.self) private var model
    @Environment(UnitSettings.self) private var units
    @Environment(\.palette) private var palette
    let museum: Museum

    var body: some View {
        let m = museum
        StampRow(place: m) {
            VStack(alignment: .leading, spacing: 3) {
                Text(m.name).font(.headline)
                Text(m.city).font(.subheadline).foregroundStyle(palette.inkSecondary)
                if let a = model.anchors[m.id] {
                    IconText(
                        a.isDrive
                            ? "Drive \(units.distance(statuteMiles: a.distanceSM)) from \(a.field.id)"
                            : "Fly to \(a.field.id) · \(a.hop(units))",
                        icon: a.isDrive ? "car.fill" : "airplane"
                    )
                    .font(.caption).foregroundStyle(a.isDrive ? palette.secondary : palette.inkSecondary)
                    ForEach(a.caveats, id: \.self) { Text($0).font(.caption).foregroundStyle(palette.inkSecondary) }
                }
            }
        } detail: {
            if let d = model.selected.day(.museum, m.id) {
                Text(d.display).font(.caption).foregroundStyle(palette.secondary)
            }
        }
    }
}

extension MuseumAnchor {
    /// "on the field", or the rounded ground distance.
    @MainActor func hop(_ units: UnitSettings) -> String {
        isOnField
            ? String(localized: "on the field")
            : String(localized: "\(units.distance(statuteMiles: distanceSM)) by ground")
    }
}
