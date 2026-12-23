// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// Where one of the backup's pilots goes: skipped, added, or merged into or over a pilot here.
struct ImportDestinationMenu: View {
    @Environment(\.palette) private var palette
    @Binding var choice: ImportPlan.Choice
    let plan: ImportPlan

    var body: some View {
        let skip = choice.destination == .skip
        // Every menu is as wide as the longest choice in any row, so picking another doesn't
        // resize it and the menus line up. The sizing sits outside the Menu, which flattens its label.
        // Where that is wider than the row, as at large text sizes, the choice wraps instead.
        ViewThatFits(in: .horizontal) {
            ZStack {
                ForEach(plan.allTitles, id: \.self) { DestinationMenuLabel(text: $0, icon: "plus") }.hidden()
                menu.frame(maxWidth: .infinity)
            }
            .fixedSize()
            menu
        }
        .foregroundStyle(skip ? palette.inkSecondary : palette.accent)
        .background(
            RoundedRectangle(cornerRadius: 16).fill((skip ? palette.inkSecondary : palette.accent).opacity(0.14)))
    }

    private var menu: some View {
        Menu {
            Picker("Goes to", selection: $choice.destination) {
                ForEach(plan.destinations(for: choice.id), id: \.self) { d in
                    Label(plan.title(d), systemImage: ImportPlan.icon(d)).tag(d)
                }
            }
        } label: {
            DestinationMenuLabel(text: plan.title(choice.destination), icon: ImportPlan.icon(choice.destination))
        }
        .accessibilityLabel("\(choice.pilot.name): \(plan.title(choice.destination))")
        .accessibilityIdentifier("import-dest-\(choice.id)")
    }
}

private struct DestinationMenuLabel: View {
    let text: String
    let icon: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.caption).bold().frame(width: 14)
            Text(text).multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(systemName: "chevron.up.chevron.down").font(.caption2).bold()
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 10).padding(.vertical, 6)
    }
}
