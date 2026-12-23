// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// One pilot on the roster after import. A pilot from the backup can be renamed here, and any
/// pilot can be marked as the one this device belongs to.
struct ImportRosterRow: View {
    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize
    let line: ImportPlan.Line
    @Binding var plan: ImportPlan
    var focusedName: FocusState<String?>.Binding

    var body: some View {
        let isMe = plan.resolvedMe == line.entry
        let editable = if case .backup = line.entry { true } else { false }
        let clash = editable && plan.hasClash(line.entry)
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Button(action: markMe) {
                Image(systemName: isMe ? "largecircle.fill.circle" : "circle")
                    .font(.title3).foregroundStyle(palette.accent)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(isMe ? "\(line.name), you" : "Mark \(line.name) as you")
            .accessibilityIdentifier("import-me-\(entryID)")
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    if case .backup(let id) = line.entry, let i = plan.choices.firstIndex(where: { $0.id == id }) {
                        TextField("Name", text: $plan.choices[i].name)
                            .font(.headline)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .focused(focusedName, equals: id)
                            .accessibilityIdentifier("import-name-\(id)")
                            .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: true)
                        Image(systemName: "pencil").font(.caption).foregroundStyle(.secondary)
                            .onTapGesture { focusedName.wrappedValue = id }
                            .accessibilityHidden(true)
                    } else {
                        Text(line.name).font(.headline).foregroundStyle(palette.ink)
                    }
                    if isMe { MeBadge() }
                }
                let removes = line.airportsRemoved + line.museumsRemoved > 0
                Text(plan.caption(line)).font(.caption)
                    .foregroundStyle(removes ? palette.warning : palette.inkSecondary)
                if clash { ImportProblem(text: "Name already used") }
                if line.name.isEmpty { ImportProblem(text: "Needs a name") }
            }
        }
        .padding(.vertical, 2)
    }

    private var entryID: String {
        switch line.entry {
        case .device(let id), .backup(let id): id
        }
    }

    private func markMe() { plan.me = line.entry }
}

/// Why the import can't go ahead yet, under the row it concerns.
private struct ImportProblem: View {
    let text: LocalizedStringKey
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "exclamationmark.circle.fill")
            Text(text)
        }
        .font(.caption.weight(.semibold)).foregroundStyle(palette.error)
    }
}
