// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI

/// What Cardinal is not. Shown full screen until accepted once, then kept in About. The button is
/// the list's last row, so a pilot reaches it only by scrolling past every point.
struct UseNotice: View {
    /// The number goes up when the notice says something new, so every pilot sees it once more.
    static let acknowledgedKey = "acknowledgedUseNotice.v2"
    static let title: LocalizedStringKey = "Not for Flight Planning"

    var onAcknowledge: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        ThemedList {
            Section { UseNoticePoints() }.themedRow()
            Section {
                Button(action: onAcknowledge) {
                    Text("I Understand").font(.headline).frame(maxWidth: Metrics.readableWidth).padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(palette.onAccent)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("acknowledge-use-notice")
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
        }
        .navigationTitle(Self.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The notice's rows, shared by the first-launch notice and the About page.
struct UseNoticePoints: View {
    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    private let points: [(icon: String, text: LocalizedStringKey)] = [
        (
            "map",
            "Cardinal is not a flight planning tool. Plans are rough guides for choosing stamps. Routes, distances, times, fuel, and winds are estimates, and they leave out taxi time and reserves."
        ),
        (
            "location.slash",
            "Cardinal is not an official source of navigational data. Airport positions, airspace, and other details are approximate and can be out of date, and Cardinal does not show NOTAMs or TFRs."
        ),
        (
            "building.columns",
            "Cardinal is not endorsed by or associated with the Virginia Aviation Ambassadors Program or the Virginia Department of Aviation. Your printed passport is the program's record, not this app."
        ),
        (
            "checkmark.seal",
            "Plan every flight with the chart supplement or other approved sources."
        ),
    ]

    var body: some View {
        // At accessibility text sizes the icon sits above its text, which then gets the full width.
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
        ForEach(points.indices, id: \.self) { i in
            layout {
                Image(systemName: points[i].icon).font(.title3).foregroundStyle(palette.accent).frame(minWidth: 28)
                    .accessibilityHidden(true)
                Text(points[i].text).foregroundStyle(palette.ink).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 4)
        }
    }
}
