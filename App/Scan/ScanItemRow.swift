// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// One box found: the keep circle, the photo of the box, and what was read.
struct ScanItemRow: View {
    @Binding var item: PassportScanModel.Item
    let photo: UIImage?
    let title: String
    /// What adding it does to the pilot it goes into; nil for a new pilot.
    let change: ScanChange?
    let open: () -> Void
    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At accessibility text sizes the photo sits above the text, which gets the full width.
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        HStack(alignment: typeSize.isAccessibilitySize ? .top : .center, spacing: 12) {
            Button {
                item.kept.toggle()
            } label: {
                Image(systemName: item.kept ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(item.kept ? palette.accent : palette.inkSecondary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Keep \(title)")
            .accessibilityAddTraits(item.kept ? .isSelected : [])
            Button(action: open) {
                HStack(spacing: 12) {
                    layout {
                        ScanPhoto(image: photo).frame(width: 72, height: 54)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title).foregroundStyle(palette.ink)
                            if item.id.isDated {
                                Text(dateLine).font(.subheadline).foregroundStyle(palette.inkSecondary)
                            }
                            if let effect { Text(effect).font(.caption).foregroundStyle(palette.inkSecondary) }
                            if let check { Text(check).font(.caption).foregroundStyle(palette.warning) }
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(palette.inkSecondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var dateLine: String {
        guard let date = item.day?.date() else { return String(localized: "No date") }
        return date.formatted(date: .abbreviated, time: .omitted)
    }

    /// What happens to this stamp on the pilot: "New", "Already stamped", "Replaces May 1, 2022".
    private var effect: String? {
        guard let change else { return nil }
        switch change.kind {
        case .added: return String(localized: "New")
        case .removed: return nil
        case .unchanged:
            if let kept = change.day, kept != item.day, let date = kept.date() {
                return String(
                    localized: "Already stamped · keeps \(date.formatted(date: .abbreviated, time: .omitted))")
            }
            return String(localized: "Already stamped")
        case .redated(let from):
            guard let date = from?.date() else { return String(localized: "Already stamped · adds the date") }
            return String(localized: "Already stamped · replaces \(date.formatted(date: .abbreviated, time: .omitted))")
        }
    }

    private var check: String? {
        switch item.doubt {
        case .faint: String(localized: "Faint: check the photo")
        case .date: item.id.isDated ? String(localized: "Check the date") : nil
        case .unclear(let text): item.id.isDated ? String(localized: "Date unclear: \(text)") : nil
        case nil: nil
        }
    }
}

extension PassportPlace {
    /// The logbook counts seminars and fly-ins and keeps no date for them.
    var isDated: Bool {
        switch self {
        case .airport, .museum: true
        case .seminar, .flyIn: false
        }
    }
}
