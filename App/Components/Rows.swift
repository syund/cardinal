// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI

extension View {
    func themedRow() -> some View { modifier(ThemedRow()) }
}

private struct ThemedRow: ViewModifier {
    @Environment(\.palette) private var palette
    func body(content: Content) -> some View {
        content.listRowBackground(palette.card)
    }
}

/// An action row's label: an accent icon, the title in ink, and an optional detail line.
/// Every tappable list row uses it, so icons are the same color everywhere. A disabled row fades,
/// except its note, which says why it is disabled and stays readable.
struct RowLabel: View {
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var enabled
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: LocalizedStringKey
    var detail: LocalizedStringKey? = nil
    var note: LocalizedStringKey? = nil
    let icon: String

    private var fade: Double { enabled ? 1 : 0.4 }

    var body: some View {
        Group {
            // At accessibility text sizes the icon sits above the text, which gets the full width.
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    image
                    text
                }
            } else {
                Label {
                    text
                } icon: {
                    image
                }
            }
        }
    }

    private var image: some View { Image(systemName: icon).foregroundStyle(palette.accent).opacity(fade) }

    private var text: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).foregroundStyle(palette.ink).opacity(fade)
            if let detail { Text(detail).font(.caption).foregroundStyle(palette.inkSecondary).opacity(fade) }
            if let note { Text(note).font(.caption).foregroundStyle(palette.inkSecondary) }
        }
    }
}

/// A small icon and its text, kept together. `Label` in a list row pads the icon into a column.
struct IconText: View {
    let text: LocalizedStringKey
    let icon: String
    init(_ text: LocalizedStringKey, icon: String) {
        self.text = text
        self.icon = icon
    }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: icon).imageScale(.small)
            Text(text)
        }
    }
}

/// Something a pilot has that an import or a scan takes away, shown before it does.
struct LossRow: View {
    @Environment(\.palette) private var palette
    let title: String
    var detail: String?
    var note: LocalizedStringKey?
    /// Only the stamp's date changes; the stamp stays.
    var keepsStamp = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: keepsStamp ? "calendar" : "minus.circle.fill")
                .foregroundStyle(keepsStamp ? palette.warning : palette.error)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(palette.ink)
                if let detail { Text(detail).font(.subheadline).foregroundStyle(palette.inkSecondary) }
                if let note { Text(note).font(.caption).foregroundStyle(palette.warning) }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The tag next to the pilot this device belongs to.
struct MeBadge: View {
    @Environment(\.palette) private var palette
    var body: some View {
        Text("Me").font(.caption.weight(.semibold)).foregroundStyle(palette.accent)
            .padding(.horizontal, 6).padding(.vertical, 1)
            .overlay { Capsule().stroke(palette.accent) }
    }
}
