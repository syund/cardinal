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
    /// Waypoints between the two fields when the leg goes round airspace, in flying order.
    public let via: [Coordinate]
    /// Airspace the leg goes round, as a pilot names it ("R-6601", "Vance 1A MOA").
    public let avoids: [String]
    /// Airspace the leg crosses because there is no way round.
    public let crosses: [String]
    /// Airspace over either of the leg's fields, which the leg goes into to get there.
    public let under: [OverheadArea]
    /// Airspace the leg stays out of but passes closer to than routes try to keep.
    public let near: [NearArea]
    /// Whether the leg leaves or enters the DC FRZ.
    public let frz: AirspacePassage?
    /// Whether the leg leaves, enters or crosses the DC SFRA.
    public let sfra: AirspacePassage?
    /// Knots over the ground. Nil when the plan has no wind.
    public let groundSpeed: Double?
    /// Knots of wind against the aircraft along the leg, negative for a tailwind. Nil when the leg
    /// was planned with no wind.
    public let headwind: Double?
}

/// What the plan did with wind on one day.
public enum WindNote: Equatable, Sendable {
    /// The plan has no wind: no departure, no altitude, or no forecast yet.
    case notPlanned
    /// The forecast covered the day. The wind is the one at the day's first leg.
    case used(Wind)
    /// The forecast covered only some of the day, and the rest was flown with no wind. The wind is
    /// the first one the day has.
    case partly(Wind)
    /// The forecast did not reach this day, so it was flown with no wind.
    case beyondForecast
}

public struct DayReport: Sendable {
    public let number: Int
    public let day: PlanDay
    public let legs: [Leg]
    /// The fields flown, in order, as the plan lists them.
    public let route: [String]
    public let distanceNM: Double
    public let airborneMinutes: Double
    public let elapsedMinutes: Double
    public let gallons: Double
    /// Museums whose anchor field is a stop on this day.
    public let museums: [String: [MuseumAnchor]]
    public let wind: WindNote
    /// Who flies and which airspace is avoided, as the plan was made. The settings can have changed
    /// since, while a new plan is being made.
    public let crew: [Pilot]
    public let rules: AirspaceRules

    /// The route as flown: the fields, with each leg's detour waypoints between them.
    public var flownRoute: [String] {
        Array(route.prefix(1)) + legs.flatMap { $0.via.map(ForeFlight.waypoint) + [$0.to.id] }
    }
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
    /// Airspace some leg goes round, by name, over the whole plan.
    public let avoided: [String]
    /// Airspace some leg crosses because there is no way round.
    public let crossed: [String]
    /// Days planned with wind, also in part, and days the forecast did not reach.
    public let windDays: Int
    public let unforecastDays: Int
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
            var dayWind: Wind?
            var windMissing = false
            for k in 1..<path.count {
                // The same call the plan made, so the report shows what was planned.
                let f = flight(path[k - 1], path[k], day: i, elapsed: air + groundMinutes * Double(k - 1))
                let nm = f.leg.nm
                let minutes = f.minutes
                if dayWind == nil { dayWind = f.wind }
                if f.windMissing { windMissing = true }
                air += minutes
                dist += nm
                let isReturn = d.closes && k == path.count - 1
                let earns = !isReturn && path[k].stamps
                let fresh = earns && !solo.has(.airport, path[k].id)
                if fresh { running += 1 }
                let altitude = options.cruise?.feet(trueCourse: Geo.course(from: path[k - 1], to: path[k]))
                let under =
                    airspace?.overhead([path[k - 1], path[k]], options.airspaceRules, altitudeFeet: altitude) ?? []
                // A field's own area is already named with the height to stay below.
                let near = f.leg.near.filter { close in !under.contains { $0.name == close.name } }
                legs.append(
                    Leg(
                        from: path[k - 1], to: path[k], nm: nm, minutes: minutes, isReturn: isReturn,
                        earnsStamp: earns, neededBy: earns ? needers(path[k].id).map(\.id) : [],
                        newStampNumber: (!multi && fresh) ? running : nil, via: f.leg.via, avoids: f.leg.avoids,
                        crosses: f.leg.crosses,
                        under: under, near: near, frz: f.leg.frz,
                        sfra: f.leg.sfra, groundSpeed: f.groundSpeed,
                        headwind: f.headwind))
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
                    gallons: air / 60 * options.gph, museums: byStop,
                    wind: winds == nil
                        ? .notPlanned : dayWind.map { windMissing ? .partly($0) : .used($0) } ?? .beyondForecast,
                    crew: crew, rules: options.airspaceRules))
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
            driveAirports: drive, driveMuseums: dmus,
            avoided: Array(Set(reports.flatMap(\.legs).flatMap(\.avoids))).sorted(),
            crossed: Array(Set(reports.flatMap(\.legs).flatMap(\.crosses))).sorted(),
            windDays: reports.filter { $0.wind != .notPlanned && $0.wind != .beyondForecast }.count,
            unforecastDays: reports.filter { $0.wind == .beyondForecast }.count)
    }
}
