// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI

/// What Cardinal is not. Shown full screen until accepted once, then kept in About.
struct UseNotice: View {
    static let acknowledgedKey = "acknowledgedUseNotice.v1"
    static let title: LocalizedStringKey = "Not for flight planning"

    var onAcknowledge: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        ThemedList {
            Section { UseNoticePoints() }.themedRow()
        }
        // The page color sits behind the button, so the notice never shows through under it.
        .safeAreaInset(edge: .bottom) {
            Button(action: onAcknowledge) {
                Text("I understand").font(.headline).frame(maxWidth: Metrics.readableWidth).padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .foregroundStyle(palette.onAccent)
            .padding(.horizontal, Metrics.gutter)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(palette.background)
            .accessibilityIdentifier("acknowledge-use-notice")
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
            "Cardinal is not a flight planning tool. Routes, distances, and times are rough guides for choosing stamps. They assume still air, with no taxi time or reserves."
        ),
        (
            "location.slash",
            "Cardinal is not an official source of navigational data. Airport positions and details are approximate and can be out of date."
        ),
        (
            "building.columns",
            "Cardinal is not endorsed by or associated with the Virginia Aviation Ambassadors Program or the Virginia Department of Aviation. Your printed passport is the program's record, not this app."
        ),
        ("checkmark.seal", "Before you fly, check everything against the chart supplement and other approved sources."),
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
                Text(points[i].text).foregroundStyle(palette.ink).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 4)
        }
    }
}
