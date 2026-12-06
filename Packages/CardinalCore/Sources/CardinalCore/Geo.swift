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

    static func rad(_ d: Double) -> Double { d * Double.pi / 180 }
}
