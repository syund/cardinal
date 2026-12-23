// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// This device's pilots as they will be after the import.
struct ImportRosterSection: View {
    @Environment(\.palette) private var palette
    @Binding var plan: ImportPlan
    var focusedName: FocusState<String?>.Binding

    var body: some View {
        let needsMe = plan.issues.contains(.noMe)
        Section {
            ForEach(plan.roster) { ImportRosterRow(line: $0, plan: $plan, focusedName: focusedName) }
            if plan.roster.isEmpty { Text("No pilots").foregroundStyle(palette.inkSecondary) }
        } header: {
            Text("On this device after import")
        } footer: {
            Label(
                "Tap the circle by your name.", systemImage: needsMe ? "hand.point.up.left.fill" : "circle.inset.filled"
            )
            .foregroundStyle(needsMe ? palette.accent : palette.inkSecondary)
            .font(needsMe ? .footnote.weight(.semibold) : .footnote)
        }
        .themedRow()
    }
}
