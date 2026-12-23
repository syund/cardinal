// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation
import Testing

@testable import CardinalCore

/// One altitude for legs flown east and one for legs flown west.
struct CruiseAltitudesTests {
    /// Magnetic courses in Virginia are about 10° more than true ones.
    @Test(arguments: [
        (0.0, 5500.0), (90, 5500), (169, 5500), (171, 6500), (180, 6500), (270, 6500), (349, 6500), (351, 5500),
        (359.9, 5500),
    ])
    func aLegTakesTheAltitudeForItsMagneticCourse(trueCourse: Double, feet: Double) {
        #expect(CruiseAltitudes(east: 5500, west: 6500).feet(trueCourse: trueCourse) == feet)
    }

    struct Entry: Sendable {
        let east: Double?
        let west: Double?
        let cruise: CruiseAltitudes?
    }

    @Test(arguments: [
        Entry(east: nil, west: nil, cruise: nil),
        Entry(east: 5500, west: nil, cruise: CruiseAltitudes(bothWays: 5500)),
        Entry(east: nil, west: 6500, cruise: CruiseAltitudes(bothWays: 6500)),
        Entry(east: 5500, west: 6500, cruise: CruiseAltitudes(east: 5500, west: 6500)),
    ])
    func oneLeftBlankTakesTheOthers(_ entry: Entry) {
        var options = PlanOptions()
        options.eastAltitudeFeet = entry.east
        options.westAltitudeFeet = entry.west
        #expect(options.cruise == entry.cruise)
    }

    @Test func aForecastIsAskedForAroundBothAltitudes() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let request = try #require(
            WindRequest.make(
                minLat: 37, maxLat: 38, minLon: -78, maxLon: -77, cruise: CruiseAltitudes(east: 3000, west: 6000),
                departure: now, now: now))
        #expect(request.levels == [950, 925, 900, 850, 800, 700])
    }

    /// Calm at the eastbound altitude and a 30-knot west wind at the westbound one, so only the way
    /// west is slowed. A plan that read one altitude for both ways would also speed up the way east.
    @Test func eachWayReadsTheWindAtItsOwnAltitude() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        func level(_ hPa: Int, feet: Double, knots: Double) -> WindField.Level {
            WindField.Level(
                hPa: hPa, heightMeters: Array(repeating: feet * 0.3048, count: 48),
                speedKnots: Array(repeating: knots, count: 48), fromDegrees: Array(repeating: 270, count: 48))
        }
        let column = WindField.Column(levels: [level(850, feet: 5000, knots: 0), level(800, feet: 6000, knots: 30)])
        let field = WindField(
            fetchedAt: start, firstHour: start, hourCount: 48, latitudes: [36, 40], longitudes: [-84, -75],
            columns: Array(repeating: column, count: 4))
        let planner = try #require(
            Planner(
                catalog: .standard, crew: [Pilot(name: "Me", at: start)], home: "KHEF", options: PlanOptions(),
                winds: WindContext(
                    field: field, departure: start.addingTimeInterval(3600),
                    cruise: CruiseAltitudes(east: 5000, west: 6000))))
        let west = Stop(id: "W", name: "West", lat: 38, lon: -79, stamps: false)
        let east = Stop(id: "E", name: "East", lat: 38, lon: -77, stamps: false)
        let out = try #require(planner.flight(west, east, day: 0, elapsed: 0).headwind)
        let back = try #require(planner.flight(east, west, day: 0, elapsed: 0).headwind)
        #expect(abs(out) < 0.1)
        #expect(abs(back - 30) < 0.1)
    }
}
