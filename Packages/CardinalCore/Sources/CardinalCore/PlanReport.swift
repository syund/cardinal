// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation

public struct Leg: Equatable, Sendable {
    public let from: Stop
    public let to: Stop
    public let nm: Double
    public let minutes: Double
    /// The closing leg back to the home field.
    public let isReturn: Bool
    /// Landing here earns an airport stamp for someone (false for the return and for 42VA).
    public let earnsStamp: Bool
    /// Crew members who still need this field.
    public let neededBy: [String]
    /// For a trip with one pilot: their running stamp count after this landing, when it adds one.
    public let newStampNumber: Int?
}

public struct DayReport: Sendable {
    public let number: Int
    public let day: PlanDay
    public let legs: [Leg]
    public let route: [String]
    public let distanceNM: Double
    public let airborneMinutes: Double
    public let elapsedMinutes: Double
    public let gallons: Double
    /// Museums whose anchor field is a stop on this day.
    public let museums: [String: [MuseumAnchor]]
}

public struct PilotGain: Sendable {
    public let pilotID: String
    public let airports: Int
    public let airportsAfter: Int
    public let museums: Int
    public let museumsAfter: Int
}

public struct PlanReport: Sendable {
    public let days: [DayReport]
    public let stopCount: Int
    public let distanceNM: Double
    public let airborneMinutes: Double
    public let gallons: Double
    public let gains: [PilotGain]
    /// Museums that need no leg because they sit on the home field.
    public let atHome: [MuseumAnchor]
    public let driveAirports: [Airport]
    public let driveMuseums: [MuseumAnchor]
}

extension Planner {
    public func report() -> PlanReport {
        let days = plan()
        let base = homeStop
        let fly = flyMuseums
        let multi = crew.count > 1
        let solo = crew[0]
        var running = catalog.airports.filter { solo.has(.airport, $0.id) }.count
        var reports: [DayReport] = []

        for (i, d) in days.enumerated() {
            let path = [d.start] + d.stops + (d.closes ? [base] : [])
            var legs: [Leg] = []
            var air = 0.0
            var dist = 0.0
            for k in 1..<path.count {
                let nm = Geo.nm(path[k - 1], path[k])
                let minutes = nm / tas * 60
                air += minutes
                dist += nm
                let isReturn = d.closes && k == path.count - 1
                let earns = !isReturn && path[k].stamps
                let fresh = earns && !solo.has(.airport, path[k].id)
                if fresh { running += 1 }
                legs.append(
                    Leg(
                        from: path[k - 1], to: path[k], nm: nm, minutes: minutes, isReturn: isReturn,
                        earnsStamp: earns, neededBy: earns ? needers(path[k].id).map(\.id) : [],
                        newStampNumber: (!multi && fresh) ? running : nil))
            }
            var byStop: [String: [MuseumAnchor]] = [:]
            for leg in legs where !leg.isReturn {
                let here = fly.filter { $0.field.id == leg.to.id }
                if !here.isEmpty { byStop[leg.to.id] = here }
            }
            reports.append(
                DayReport(
                    number: i + 1, day: d, legs: legs, route: path.map(\.id), distanceNM: dist,
                    airborneMinutes: air, elapsedMinutes: air + groundMinutes * Double(d.stops.count),
                    gallons: air / 60 * options.gph, museums: byStop))
        }

        let stops = days.flatMap(\.stops)
        let onRoute = fly.filter { m in m.field.id == base.id || stops.contains { $0.id == m.field.id } }
        let drive = driveAirports
        let dmus = driveMuseums
        let gains = crew.map { p -> PilotGain in
            let g =
                stops.filter { $0.stamps && !p.has(.airport, $0.id) }.count
                + drive.filter { !p.has(.airport, $0.id) }.count
            let gm =
                onRoute.filter { !p.has(.museum, $0.museum.id) }.count
                + dmus.filter { !p.has(.museum, $0.museum.id) }.count
            return PilotGain(
                pilotID: p.id, airports: g,
                airportsAfter: catalog.airports.filter { p.has(.airport, $0.id) }.count + g,
                museums: gm,
                museumsAfter: catalog.museums.filter { p.has(.museum, $0.id) }.count + gm)
        }
        return PlanReport(
            days: reports, stopCount: stops.count,
            distanceNM: reports.reduce(0) { $0 + $1.distanceNM },
            airborneMinutes: reports.reduce(0) { $0 + $1.airborneMinutes },
            gallons: reports.reduce(0) { $0 + $1.gallons },
            gains: gains, atHome: onRoute.filter { $0.field.id == base.id },
            driveAirports: drive, driveMuseums: dmus)
    }
}
