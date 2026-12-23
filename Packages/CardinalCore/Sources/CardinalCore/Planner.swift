// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation

/// A place the planner can land. Museum fields such as 42VA are stops that earn no airport stamp.
public struct Stop: Hashable, Identifiable, Located, Sendable {
    public let id: String
    public let name: String
    public let lat: Double
    public let lon: Double
    public let stamps: Bool

    public init(_ a: Airport) { self.init(id: a.id, name: a.name, lat: a.lat, lon: a.lon, stamps: true) }
    public init(_ f: MuseumField) { self.init(id: f.id, name: f.name, lat: f.lat, lon: f.lon, stamps: f.stamps) }
    public init(id: String, name: String, lat: Double, lon: Double, stamps: Bool) {
        self.id = id
        self.name = name
        self.lat = lat
        self.lon = lon
        self.stamps = stamps
    }
}

/// One flying day: the stops in order, where it starts and where it ends.
public struct PlanDay: Equatable, Sendable {
    public let start: Stop
    public let stops: [Stop]
    public let end: Stop
    /// The route ends back at the home field.
    public let closes: Bool
}

/// The last few routers, kept so that changing the airspeed or the fuel burn does not route the
/// whole trip again.
final class RouterCache: @unchecked Sendable {
    static let shared = RouterCache()
    private let lock = NSLock()
    private var entries: [(key: String, router: Router)] = []

    func router(for key: String, make: () -> Router) -> Router {
        lock.lock()
        defer { lock.unlock() }
        if let hit = entries.first(where: { $0.key == key }) { return hit.router }
        let r = make()
        entries.append((key, r))
        if entries.count > 4 { entries.removeFirst() }
        return r
    }
}

/// Trip builder: nearest-neighbour ordering, 2-opt improvement, cut into days by an elapsed
/// budget. Tie-breaks follow the reference tracker: the first nearest field in pool order wins.
public struct Planner: Sendable {
    public let catalog: Catalog
    public let anchors: [String: MuseumAnchor]
    /// The pilots this trip is for. Coverage rules and "next level" count across all of them.
    public let crew: [Pilot]
    public let home: Airport
    public let options: PlanOptions
    /// Fields reached on the ground. They stay off the legs and are listed as drives.
    public let groundVisits: Set<String>
    /// The airspace to route around. Nil plans straight lines, the way the reference tracker does.
    public let airspace: Airspace?
    /// The forecast wind, when the pilot gave a departure and an altitude. Nil plans with no wind.
    public let winds: WindContext?

    private let stopsByID: [String: Stop]
    private let router: Router?

    public init?(
        catalog: Catalog, crew: [Pilot], home: String, options: PlanOptions,
        groundVisits: Set<String>? = nil, anchors: [String: MuseumAnchor]? = nil,
        airspace: Airspace? = nil, winds: WindContext? = nil
    ) {
        guard let h = catalog.homeField(home), !crew.isEmpty else { return nil }
        self.catalog = catalog
        let ground = groundVisits ?? catalog.groundVisits()
        self.groundVisits = ground
        self.anchors = anchors ?? MuseumAnchors.compute(catalog, groundVisits: ground)
        self.crew = crew
        self.home = h
        let options = options.usable
        self.options = options
        self.stopsByID = Dictionary(uniqueKeysWithValues: catalog.airports.map { ($0.id, Stop($0)) })
        self.airspace = airspace
        self.winds = winds
        if let airspace {
            let rules = options.airspaceRules
            // The flat map is centered between the home field and Virginia, where the trip is flown.
            let count = Double(catalog.airports.count)
            let middle = Coordinate(
                lat: catalog.airports.map(\.lat).reduce(0, +) / count,
                lon: catalog.airports.map(\.lon).reduce(0, +) / count)
            let center = Geo.midpoint(h, middle)
            // Routes depend on the areas being avoided and the field flown from, not on speed or
            // fuel, so one set of routes serves every plan until one of those changes.
            let cruise = rules.cruise.map { "\($0.east),\($0.west)" } ?? "any"
            let key = "\(airspace.id)|\(rules.avoidRestricted)|\(rules.avoidMOAs)|\(cruise)|\(h.id)"
            let r = RouterCache.shared.router(for: key) {
                // Only the airspace near the trip: from the home field to Virginia and a little beyond.
                let box = Geo.bounds(from: h, to: catalog.airports)
                return Router(
                    areas: airspace.blocked(rules), frz: airspace.frz, referenceLat: center.lat,
                    referenceLon: center.lon,
                    region: (box.minLat - 1.5, box.maxLat + 1.5, box.minLon - 1.5, box.maxLon + 1.5))
            }
            self.router = r.isEmpty ? nil : r
        } else {
            self.router = nil
        }
    }

    // MARK: Distance and time. Both read the same route, so the plan and its report agree.

    /// The route for one leg: straight, or round the airspace being avoided.
    func leg(_ a: Stop, _ b: Stop) -> RoutedLeg {
        router?.route(from: RoutePoint(a), to: RoutePoint(b))
            ?? RoutedLeg(nm: Geo.nm(a, b), via: [], avoids: [], crosses: [])
    }

    /// Nautical miles flown between two stops, detours included.
    func nm(_ a: Stop, _ b: Stop) -> Double { router == nil ? Geo.nm(a, b) : leg(a, b).nm }

    /// The wind and the course are read this often along a leg, so a long one gets the wind where and
    /// when the aircraft is there, and one the forecast ends on gets it as far as it reaches.
    private static let windStepNM = 50.0

    /// One leg flown on a given day, `elapsed` minutes after that day's departure.
    struct Flight {
        let leg: RoutedLeg
        let minutes: Double
        /// Nil when the plan has no wind.
        let groundSpeed: Double?
        /// Positive against the aircraft. Nil when the leg has no wind.
        let headwind: Double?
        /// The forecast did not reach some of this leg's time.
        let windMissing: Bool
        /// The first wind along the leg, for the day's summary.
        let wind: Wind?
    }

    func flight(_ a: Stop, _ b: Stop, day: Int, elapsed: Double) -> Flight {
        let l = leg(a, b)
        guard let winds else {
            return Flight(
                leg: l, minutes: l.nm / tas * 60, groundSpeed: nil, headwind: nil, windMissing: false, wind: nil)
        }
        let points = [Coordinate(lat: a.lat, lon: a.lon)] + l.via + [Coordinate(lat: b.lat, lon: b.lon)]
        // One altitude for the leg, whatever way it bends round airspace.
        let altitude = winds.cruise.feet(trueCourse: Geo.course(from: a, to: b))
        var time = winds.departure.addingTimeInterval(Double(day) * 86400 + elapsed * 60)
        var minutes = 0.0
        var head = 0.0
        var missing = false
        var first: Wind?
        for (p, q) in Geo.pieces(points, atMost: Planner.windStepNM) {
            let d = Geo.nm(p, q)
            if d <= 0 { continue }
            let course = Geo.course(from: p, to: q)
            let mid = Geo.midpoint(p, q)
            let w = winds.field.wind(lat: mid.lat, lon: mid.lon, altitudeFeet: altitude, at: time)
            if w == nil { missing = true }
            if first == nil { first = w }
            let gs = w?.groundSpeed(trueAirspeed: tas, course: course) ?? tas
            let m = d / gs * 60
            minutes += m
            head += (w?.headwind(course: course) ?? 0) * d
            time = time.addingTimeInterval(m * 60)
        }
        let total = max(l.nm, 1e-9)
        return Flight(
            leg: l, minutes: minutes, groundSpeed: l.nm > 0 ? l.nm / minutes * 60 : tas,
            headwind: first == nil ? nil : head / total,
            windMissing: missing, wind: first)
    }

    var tas: Double { options.tas }
    var groundMinutes: Double { options.groundMinutes }
    var budgetMinutes: Double { (options.budgetHours * 60).rounded() }
    var homeStop: Stop { Stop(home) }

    // MARK: Who needs what

    var coverage: Coverage { crew.count > 1 ? options.coverage : .any }

    func needers(_ id: String) -> [Pilot] { crew.filter { !$0.has(.airport, id) } }

    private func wanted(_ airportID: String) -> Bool {
        let n = needers(airportID).count
        return coverage == .all ? n == crew.count : n > 0
    }

    /// Museums the plan chases, under the same coverage rule as fields. Empty when the option is off.
    public var museumsWanted: [MuseumAnchor] {
        guard options.museums else { return [] }
        return catalog.museums.compactMap { anchors[$0.id] }.filter { a in
            coverage == .all
                ? crew.allSatisfy { !$0.has(.museum, a.museum.id) }
                : crew.contains { !$0.has(.museum, a.museum.id) }
        }
    }
    public var flyMuseums: [MuseumAnchor] { museumsWanted.filter { !$0.isDrive } }
    public var driveMuseums: [MuseumAnchor] { museumsWanted.filter(\.isDrive) }

    /// Ground-visit fields someone still needs.
    public var driveAirports: [Airport] {
        catalog.airports.filter { groundVisits.contains($0.id) && wanted($0.id) }
    }

    // MARK: Pool

    func pool() -> [Stop] {
        var p = catalog.airports
            .filter { $0.id != home.id && !groundVisits.contains($0.id) && wanted($0.id) }
            .map(Stop.init)
        if options.target == .next {
            // Take the cheapest fields until every pilot reaches their next level. A field only
            // helps the pilots who lack it.
            var short: [String: Int] = [:]
            for c in crew {
                let n = catalog.airports.filter { c.has(.airport, $0.id) }.count
                let goal = n < 25 ? 25 : n < 50 ? 50 : catalog.airports.count
                if goal > n { short[c.id] = goal - n }
            }
            let trims = !short.isEmpty
            var cur: Stop = homeStop
            var picked: [Stop] = []
            var rest = p
            while !short.isEmpty {
                let helps = rest.filter { s in crew.contains { short[$0.id] != nil && !$0.has(.airport, s.id) } }
                if helps.isEmpty { break }
                let best = nearest(to: cur, in: helps)
                picked.append(best)
                rest.removeAll { $0 == best }
                cur = best
                for c in crew where !c.has(.airport, best.id) {
                    if let left = short[c.id] { short[c.id] = left > 1 ? left - 1 : nil }
                }
            }
            if trims && picked.count < p.count { p = picked }
        }
        // Museum anchors go in after the trim, or "next level only" would drop them. A stop can
        // earn nothing but the museum, because that field may already be stamped.
        var seen = Set(p.map(\.id))
        for m in flyMuseums {
            if m.field.id == home.id || seen.contains(m.field.id) { continue }
            seen.insert(m.field.id)
            p.append(m.field)
        }
        return p
    }

    func nearest(to cur: Stop, in pool: [Stop]) -> Stop {
        var best = pool[0]
        var bd = Double.infinity
        for a in pool {
            let d = nm(cur, a)
            if d < bd {
                bd = d
                best = a
            }
        }
        return best
    }

    // MARK: Plans

    public func plan() -> [PlanDay] { options.mode == .tour ? planTour() : planHome() }

    /// Day loops out of the home field, back every night.
    func planHome() -> [PlanDay] {
        let base = homeStop
        var p = pool()
        var trips: [PlanDay] = []
        var guardCount = 0
        while !p.isEmpty && guardCount < 200 {
            guardCount += 1
            var cur = base
            var stops: [Stop] = []
            var mins = 0.0
            while !p.isEmpty {
                let best = nearest(to: cur, in: p)
                let legMin = flight(cur, best, day: trips.count, elapsed: mins).minutes
                let backMin = flight(best, base, day: trips.count, elapsed: mins + legMin + groundMinutes).minutes
                if !stops.isEmpty && mins + legMin + groundMinutes + backMin > budgetMinutes { break }
                mins += legMin + groundMinutes
                stops.append(best)
                cur = best
                p.removeAll { $0 == best }
            }
            if stops.isEmpty { break }
            trips.append(PlanDay(start: base, stops: twoOpt(base, stops), end: base, closes: true))
        }
        return trips
    }

    /// One loop over everything, cut into days wherever the budget runs out.
    func planTour() -> [PlanDay] {
        let base = homeStop
        var p = pool()
        if p.isEmpty { return [] }
        var cur = base
        var order: [Stop] = []
        while !p.isEmpty {
            let best = nearest(to: cur, in: p)
            order.append(best)
            p.removeAll { $0 == best }
            cur = best
        }
        order = twoOpt(base, order)
        var days: [PlanDay] = []
        var start = base
        var stops: [Stop] = []
        var mins = 0.0
        cur = base
        for s in order {
            let leg = flight(cur, s, day: days.count, elapsed: mins).minutes
            if !stops.isEmpty && mins + leg + groundMinutes > budgetMinutes {
                days.append(PlanDay(start: start, stops: stops, end: cur, closes: false))
                start = cur
                stops = []
                mins = 0
            }
            mins += leg + groundMinutes
            stops.append(s)
            cur = s
        }
        if !stops.isEmpty { days.append(PlanDay(start: start, stops: stops, end: base, closes: true)) }
        return days
    }

    func twoOpt(_ base: Stop, _ stops: [Stop]) -> [Stop] {
        if stops.count < 3 { return stops }
        var path = [base] + stops + [base]
        var improved = true
        var guardCount = 0
        while improved && guardCount < 60 {
            guardCount += 1
            improved = false
            for i in 1..<(path.count - 2) {
                for j in (i + 1)..<(path.count - 1) {
                    let d0 = nm(path[i - 1], path[i]) + nm(path[j], path[j + 1])
                    let d1 = nm(path[i - 1], path[j]) + nm(path[i], path[j + 1])
                    if d1 < d0 - 1e-9 {
                        path[i...j].reverse()
                        improved = true
                    }
                }
            }
        }
        return Array(path[1..<(path.count - 1)])
    }
}
