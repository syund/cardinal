// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI

/// The map's key: the kinds of airspace in view, each as the map draws it.
struct MapKey: Equatable {
    /// "Restricted", "FRZ" or both: the solid areas in view, named for what they are.
    let solid: String?
    /// MOAs in view.
    let dashed: Bool
    let sfra: Bool

    var isEmpty: Bool { solid == nil && !dashed && !sfra }
}

/// What the shading means, for the kinds of airspace in view.
struct MapKeyView: View {
    @Environment(\.palette) private var palette
    let key: MapKey

    var body: some View {
        if !key.isEmpty {
            HStack(spacing: 8) {
                if let solid = key.solid { entry(Text(solid), color: palette.accent, dash: []) }
                if key.dashed { entry(Text("MOA"), color: palette.secondary, dash: [3, 2]) }
                if key.sfra { sfraEntry }
            }
            .font(.caption2.weight(.semibold)).foregroundStyle(palette.ink)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(palette.card.opacity(0.9), in: .capsule)
            .padding(8)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("map-airspace-key")
        }
    }

    /// The SFRA's band and tint, as the map draws them.
    private var sfraEntry: some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 3).fill(DayMapStyle.sfraTint(palette))
                .overlay(
                    RoundedRectangle(cornerRadius: 3).stroke(DayMapStyle.sfraBand(palette), lineWidth: 3)
                )
                .frame(width: 14, height: 10)
            Text("SFRA")
        }
    }

    private func entry(_ title: Text, color: Color, dash: [CGFloat]) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2).fill(color.opacity(0.18))
                .overlay(
                    RoundedRectangle(cornerRadius: 2).stroke(
                        color, style: StrokeStyle(lineWidth: 1.5, dash: dash))
                )
                .frame(width: 14, height: 10)
            title
        }
    }
}
