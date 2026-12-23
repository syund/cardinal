// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import MapKit

/// A piece of airspace the plan avoids, as the map draws it.
struct MapZone: Identifiable {
    /// Made from the area's name and outline, so an area keeps its identity when a switch adds or
    /// takes away others. The map reuses what it drew for an identity it has seen.
    let id: String
    /// "R-6601", "Quantico MOA", "DC FRZ".
    let name: String
    let kind: Kind
    let ring: [CLLocationCoordinate2D]
    let center: CLLocationCoordinate2D
    /// The box round the outline, to tell whether a map shows any of it.
    let bounds: MKMapRect

    enum Kind {
        case moa, restricted, prohibited, frz
    }

    /// A MOA is drawn dashed; restricted, prohibited and the FRZ are solid.
    var isMOA: Bool { kind == .moa }
}

/// The DC SFRA, which plans fly through: a light gray tint inside a broad band, unlike the colored
/// areas the plan avoids. The tint stops at the FRZ, which the map shades as avoided.
struct MapSFRA {
    let center: CLLocationCoordinate2D
    let radiusMeters: CLLocationDistance
    /// The circle as a ring of points, for the tint.
    let outline: [CLLocationCoordinate2D]
    /// The FRZ, left out of the tint.
    let hole: [CLLocationCoordinate2D]
    /// Where its name goes: on the north edge, clear of the FRZ's name at the center.
    let labelPoint: CLLocationCoordinate2D
}
