// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI

/// Line widths and colors both kinds of day map share.
struct DayMapStyle {
    /// Outlines and a MOA's dashes, in screen points: fine when the map takes in a lot, so a
    /// narrow area keeps its shading and a clear dashed edge, and a little heavier close in.
    let outlineWidth: CGFloat
    let dash: Double
    let gap: Double

    /// For a map that takes in `span` degrees of latitude.
    init(span: Double) {
        outlineWidth = span > 2.5 ? 1.25 : span > 1.2 ? 1.5 : 2
        (dash, gap) = span > 2.5 ? (3, 2) : span > 1.2 ? (4, 2.5) : (5, 3)
    }

    /// The SFRA's band and tint, in the theme's secondary ink: neutral beside the colored areas the
    /// plan avoids, the dashed MOAs and the route.
    static func sfraBand(_ palette: Palette) -> Color { palette.inkSecondary.opacity(0.4) }
    static func sfraTint(_ palette: Palette) -> Color { palette.inkSecondary.opacity(0.22) }
}
