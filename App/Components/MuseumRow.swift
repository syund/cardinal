// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

struct MuseumRow: View {
    @Environment(AppModel.self) private var model
    @Environment(UnitSettings.self) private var units
    @Environment(\.palette) private var palette
    let museum: Museum

    var body: some View {
        let m = museum
        StampRow(place: .museum(m)) {
            VStack(alignment: .leading, spacing: 3) {
                Text(m.name).font(.headline)
                Text(m.city).font(.subheadline).foregroundStyle(palette.inkSecondary)
                if let a = model.anchors[m.id] {
                    IconText(
                        a.isDrive
                            ? "Drive \(units.distance(statuteMiles: a.distanceSM)) from \(a.field.id)"
                            : "Fly to \(a.field.id) · \(a.hop(units))",
                        icon: a.isDrive ? "car.fill" : "airplane"
                    )
                    .font(.caption).foregroundStyle(a.isDrive ? palette.secondary : palette.inkSecondary)
                    ForEach(a.caveats, id: \.self) { Text($0).font(.caption).foregroundStyle(palette.inkSecondary) }
                }
            }
        } detail: {
            if let d = model.selected.day(.museum, m.id) {
                Text(d.display).font(.caption).foregroundStyle(palette.secondary)
            }
        }
    }
}

extension MuseumAnchor {
    /// "on the field", or the rounded ground distance.
    @MainActor func hop(_ units: UnitSettings) -> String {
        isOnField
            ? String(localized: "on the field")
            : String(localized: "\(units.distance(statuteMiles: distanceSM)) by ground")
    }
}
