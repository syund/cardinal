// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation

/// The outline of Virginia, land and the water the Census counts as its own (`virginia.json`,
/// made by `Tools/extract_virginia.py`). Trip maps show the airspace that touches it.
public enum Virginia {
    public static let outline: [Coordinate] = {
        guard let url = Bundle.module.url(forResource: "virginia", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let file = try? JSONDecoder().decode(File.self, from: data)
        else { fatalError("virginia.json is missing or damaged") }
        return stride(from: 0, to: file.ring.count - 1, by: 2).map {
            Coordinate(lat: file.ring[$0], lon: file.ring[$0 + 1])
        }
    }()

    private struct File: Decodable { let ring: [Double] }

    private static let box = bounds(of: outline)

    public static func contains(_ point: Coordinate) -> Bool {
        Self.contains(point, in: outline)
    }

    /// Whether any part of the ring lies inside Virginia, the ring's edge or its inside.
    public static func touches(_ ring: [Coordinate]) -> Bool {
        let b = bounds(of: ring)
        guard b.maxLat >= box.minLat, b.minLat <= box.maxLat, b.maxLon >= box.minLon, b.minLon <= box.maxLon else {
            return false
        }
        if ring.contains(where: contains) { return true }
        // Virginia inside the ring, or the two outlines crossing with no corner of the ring inside.
        if contains(outline[0], in: ring) { return true }
        for i in ring.indices {
            let a = ring[i]
            let b = ring[(i + 1) % ring.count]
            for j in outline.indices where crosses(a, b, outline[j], outline[(j + 1) % outline.count]) { return true }
        }
        return false
    }

    private static func bounds(of ring: [Coordinate]) -> (
        minLat: Double, maxLat: Double, minLon: Double, maxLon: Double
    ) {
        var r = (minLat: Double.infinity, maxLat: -Double.infinity, minLon: Double.infinity, maxLon: -Double.infinity)
        for c in ring {
            r.minLat = min(r.minLat, c.lat)
            r.maxLat = max(r.maxLat, c.lat)
            r.minLon = min(r.minLon, c.lon)
            r.maxLon = max(r.maxLon, c.lon)
        }
        return r
    }

    /// Even-odd test, on degrees: the outlines are small enough that a flat map is exact enough.
    private static func contains(_ p: Coordinate, in ring: [Coordinate]) -> Bool {
        var inside = false
        var j = ring.count - 1
        for i in ring.indices {
            let a = ring[i]
            let b = ring[j]
            if (a.lat > p.lat) != (b.lat > p.lat), p.lon < (b.lon - a.lon) * (p.lat - a.lat) / (b.lat - a.lat) + a.lon {
                inside.toggle()
            }
            j = i
        }
        return inside
    }

    /// Whether segment ab properly crosses segment cd.
    private static func crosses(_ a: Coordinate, _ b: Coordinate, _ c: Coordinate, _ d: Coordinate) -> Bool {
        func side(_ p: Coordinate, _ q: Coordinate, _ r: Coordinate) -> Double {
            (q.lon - p.lon) * (r.lat - p.lat) - (q.lat - p.lat) * (r.lon - p.lon)
        }
        let d1 = side(a, b, c)
        let d2 = side(a, b, d)
        let d3 = side(c, d, a)
        let d4 = side(c, d, b)
        return (d1 > 0) != (d2 > 0) && (d3 > 0) != (d4 > 0)
    }
}
