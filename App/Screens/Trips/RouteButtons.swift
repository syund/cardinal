// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI
import UIKit

/// Open a day's route in ForeFlight, or copy it.
struct RouteButtons: View {
    let day: DayReport
    let hasForeFlight: Bool
    @State private var copied = false

    var body: some View {
        if hasForeFlight, let url = ForeFlight.url(route: day.flownRoute) {
            Link(destination: url) { RouteButtonLabel(title: "ForeFlight", icon: "arrow.up.forward.app") }
                .buttonStyle(.bordered).accessibilityLabel("Open day \(day.number)'s route in ForeFlight")
                .accessibilityIdentifier("foreflight-\(day.number)")
        }
        Button(action: copy) {
            RouteButtonLabel(title: copied ? "Copied" : "Copy", icon: copied ? "checkmark" : "doc.on.doc")
        }
        .buttonStyle(.bordered)
        .accessibilityLabel(copied ? "Copied" : "Copy day \(day.number)'s route")
        .accessibilityIdentifier("copy-\(day.number)")
        .sensoryFeedback(.success, trigger: copied) { _, new in new }
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1.8))
            copied = false
        }
    }

    private func copy() {
        UIPasteboard.general.string = ForeFlight.text(route: day.flownRoute)
        copied = true
    }
}

/// An icon and its title at a fixed spacing, with every icon in the same square, so the route
/// buttons line up and match.
private struct RouteButtonLabel: View {
    let title: LocalizedStringKey
    let icon: String
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.subheadline.weight(.semibold)).frame(width: 18, height: 18)
            Text(title)
        }
        // With the button's own edges around it, a full-size target.
        .frame(minHeight: 30)
    }
}
