// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation

/// The field a museum is reached from, and how far the ground hop is.
public struct MuseumAnchor: Sendable {
    public let museum: Museum
    public let field: Stop
    public let distanceSM: Double
    public let isDrive: Bool

    /// Close enough to walk: the museum is on the field.
    public var isOnField: Bool { distanceSM < 1.5 }
    public var caveats: [String] {
        [museum.note, museum.field?.note].compactMap { $0 }
    }
}

public enum MuseumAnchors {
    /// Anchor each museum to the nearest field that stamps and can be flown into. Ground-visit
    /// fields are not eligible: a museum reachable only from an airport you cannot fly to is not
    /// airport-accessible either. A museum with its own field anchors there at any distance.
    public static func compute(_ catalog: Catalog, groundVisits: Set<String>? = nil) -> [String: MuseumAnchor] {
        let ground = groundVisits ?? catalog.groundVisits()
        var out: [String: MuseumAnchor] = [:]
        for m in catalog.museums {
            if let f = m.field {
                out[m.id] = MuseumAnchor(
                    museum: m, field: Stop(f),
                    distanceSM: Geo.nm(m, f) * Geo.statutePerNautical, isDrive: false)
                continue
            }
            var best: Airport?
            var bestD = Double.infinity
            for a in catalog.airports where !ground.contains(a.id) {
                let d = Geo.nm(m, a) * Geo.statutePerNautical
                if d < bestD {
                    bestD = d
                    best = a
                }
            }
            guard let best else { continue }
            out[m.id] = MuseumAnchor(
                museum: m, field: Stop(best), distanceSM: bestD,
                isDrive: bestD > catalog.museumNearSm)
        }
        return out
    }
}
