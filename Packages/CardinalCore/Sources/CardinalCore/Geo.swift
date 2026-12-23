// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation

/// Anything with a position on the chart.
public protocol Located {
    var lat: Double { get }
    var lon: Double { get }
}

public enum Geo {
    static let earthRadiusNM = 3440.065
    /// Statute miles per nautical mile.
    public static let statutePerNautical = 1.15078

    /// Great-circle distance in nautical miles. The formula and constants match the reference
    /// tracker so that recorded plans stay comparable.
    public static func nm(_ a: some Located, _ b: some Located) -> Double {
        let dLat = rad(b.lat - a.lat)
        let dLon = rad(b.lon - a.lon)
        let s = pow(sin(dLat / 2), 2) + cos(rad(a.lat)) * cos(rad(b.lat)) * pow(sin(dLon / 2), 2)
        return 2 * earthRadiusNM * asin(s.squareRoot())
    }

    /// The true course at the start of the great circle from `a` to `b`, in degrees.
    static func course(from a: some Located, to b: some Located) -> Double {
        let dLon = rad(b.lon - a.lon)
        let y = sin(dLon) * cos(rad(b.lat))
        let x = cos(rad(a.lat)) * sin(rad(b.lat)) - sin(rad(a.lat)) * cos(rad(b.lat)) * cos(dLon)
        return (atan2(y, x) * 180 / Double.pi + 360).truncatingRemainder(dividingBy: 360)
    }

    /// The point halfway along the great circle from `a` to `b`.
    public static func midpoint(_ a: some Located, _ b: some Located) -> Coordinate {
        let dLon = rad(b.lon - a.lon)
        let bx = cos(rad(b.lat)) * cos(dLon)
        let by = cos(rad(b.lat)) * sin(dLon)
        let lat = atan2(
            sin(rad(a.lat)) + sin(rad(b.lat)), ((cos(rad(a.lat)) + bx) * (cos(rad(a.lat)) + bx) + by * by).squareRoot())
        let lon = rad(a.lon) + atan2(by, cos(rad(a.lat)) + bx)
        return Coordinate(lat: lat * 180 / Double.pi, lon: lon * 180 / Double.pi)
    }

    /// The path through `points` in pieces no longer than `most`, each a halved great circle.
    static func pieces(_ points: [Coordinate], atMost most: Double) -> [(Coordinate, Coordinate)] {
        func halve(_ p: Coordinate, _ q: Coordinate) -> [(Coordinate, Coordinate)] {
            guard nm(p, q) > most else { return [(p, q)] }
            let middle = midpoint(p, q)
            return halve(p, middle) + halve(middle, q)
        }
        return zip(points, points.dropFirst()).flatMap(halve)
    }

    /// The box, in degrees, that holds the great circles from one place to each of the others.
    public static func bounds(from a: some Located, to others: [some Located]) -> (
        minLat: Double, maxLat: Double, minLon: Double, maxLon: Double
    ) {
        var box = (minLat: a.lat, maxLat: a.lat, minLon: a.lon, maxLon: a.lon)
        for b in others {
            let mid = midpoint(a, b)
            for c in [Coordinate(lat: b.lat, lon: b.lon), mid, midpoint(a, mid), midpoint(mid, b)] {
                box = (
                    min(box.minLat, c.lat), max(box.maxLat, c.lat), min(box.minLon, c.lon), max(box.maxLon, c.lon)
                )
            }
        }
        return box
    }

    /// Whether a place is inside an outline, by counting the edges east of it.
    static func ring(_ ring: [Coordinate], contains c: some Located) -> Bool {
        var result = false
        var j = ring.count - 1
        for i in ring.indices {
            let a = ring[i]
            let b = ring[j]
            if (a.lat > c.lat) != (b.lat > c.lat),
                c.lon < (b.lon - a.lon) * (c.lat - a.lat) / (b.lat - a.lat) + a.lon
            {
                result.toggle()
            }
            j = i
        }
        return result
    }

    static func rad(_ d: Double) -> Double { d * Double.pi / 180 }
}
