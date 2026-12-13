// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI

/// One chip per pilot, on or off. The trip covers the pilots whose chips are on.
struct FlyingPicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    /// A capsule on one line; a long name that wraps keeps the same rounded ends.
    private let chip = RoundedRectangle(cornerRadius: 17)

    var body: some View {
        let flying = Set(model.flying.map(\.id))
        // Each chip is drawn 34 points tall inside a 44-point tap area, so the rows of chips
        // need no spacing of their own.
        FlowLayout(spacing: 8, lineSpacing: 0) {
            ForEach(model.pilots) { p in
                let on = flying.contains(p.id)
                Button {
                    model.setFlying(p.id, !on)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: on ? "checkmark" : "plus").font(.caption).bold()
                        Text(p.name)
                        if p.id == model.meID { Text("Me").font(.caption.weight(.semibold)).opacity(0.8) }
                    }
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 12).frame(minHeight: 26)
                    .foregroundStyle(on ? palette.onAccent : palette.ink)
                    .padding(.vertical, 4)
                    .background(on ? AnyShapeStyle(palette.accent) : AnyShapeStyle(.clear), in: chip)
                    .overlay { chip.strokeBorder(on ? Color.clear : palette.inkSecondary.opacity(0.5)) }
                    .padding(.vertical, 5)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isSelected] : [])
                .accessibilityLabel(p.name)
                .accessibilityValue(on ? "Flying" : "Not flying")
                .accessibilityIdentifier("flying-\(p.id)")
            }
        }
    }
}
