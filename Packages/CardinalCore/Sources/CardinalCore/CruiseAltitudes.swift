// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

/// The altitudes a pilot cruises at, feet MSL: one for legs flown east and one for legs flown west.
public struct CruiseAltitudes: Hashable, Sendable {
    public let east: Double
    public let west: Double

    public init(east: Double, west: Double) {
        self.east = east
        self.west = west
    }

    public init(bothWays feet: Double) { self.init(east: feet, west: feet) }

    /// From the lower of the two to the higher.
    public var band: ClosedRange<Double> { min(east, west)...max(east, west) }

    /// Pilots tell east from west by magnetic course, which in Virginia is about 10° more than the
    /// true one. That decides only legs flown nearly north or south, which are flown in Virginia
    /// wherever the home field is.
    private static let magneticFromTrue = 10.0

    /// The altitude for a whole leg, from the true course between its ends.
    func feet(trueCourse: Double) -> Double {
        (trueCourse + Self.magneticFromTrue).truncatingRemainder(dividingBy: 360) < 180 ? east : west
    }
}

extension PlanOptions {
    /// Nil when both are blank. One left blank takes the other's.
    public var cruise: CruiseAltitudes? {
        guard let east = eastAltitudeFeet ?? westAltitudeFeet, let west = westAltitudeFeet ?? eastAltitudeFeet
        else { return nil }
        return CruiseAltitudes(east: east, west: west)
    }
}
