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

    private let stopsByID: [String: Stop]

    public init?(
        catalog: Catalog, crew: [Pilot], home: String, options: PlanOptions,
        groundVisits: Set<String>? = nil, anchors: [String: MuseumAnchor]? = nil
    ) {
        guard let h = catalog.airport(home), !crew.isEmpty else { return nil }
        self.catalog = catalog
        let ground = groundVisits ?? catalog.groundVisits()
        self.groundVisits = ground
        self.anchors = anchors ?? MuseumAnchors.compute(catalog, groundVisits: ground)
        self.crew = crew
        self.home = h
        self.options = options
        self.stopsByID = Dictionary(uniqueKeysWithValues: catalog.airports.map { ($0.id, Stop($0)) })
    }

    // MARK: Resolved controls (a blank or zero field falls back to its default)

    var tas: Double { max(40, options.tas == 0 ? 110 : options.tas) }
    var groundMinutes: Double { options.groundMinutes == 0 ? 25 : options.groundMinutes }
    var budgetMinutes: Double {
        ((options.budgetHours == 0 ? 5 : min(24, max(1, options.budgetHours))) * 60).rounded()
    }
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
                let best = Planner.nearest(to: cur, in: helps)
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

    static func nearest(to cur: some Located, in pool: [Stop]) -> Stop {
        var best = pool[0]
        var bd = Double.infinity
        for a in pool {
            let d = Geo.nm(cur, a)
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
                let best = Planner.nearest(to: cur, in: p)
                let bd = Geo.nm(cur, best)
                let legMin = bd / tas * 60
                let backMin = Geo.nm(best, base) / tas * 60
                if !stops.isEmpty && mins + legMin + groundMinutes + backMin > budgetMinutes { break }
                mins += legMin + groundMinutes
                stops.append(best)
                cur = best
                p.removeAll { $0 == best }
            }
            if stops.isEmpty { break }
            trips.append(PlanDay(start: base, stops: Planner.twoOpt(base, stops), end: base, closes: true))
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
            let best = Planner.nearest(to: cur, in: p)
            order.append(best)
            p.removeAll { $0 == best }
            cur = best
        }
        order = Planner.twoOpt(base, order)
        var days: [PlanDay] = []
        var start = base
        var stops: [Stop] = []
        var mins = 0.0
        cur = base
        for s in order {
            let leg = Geo.nm(cur, s) / tas * 60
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

    static func twoOpt(_ base: Stop, _ stops: [Stop]) -> [Stop] {
        if stops.count < 3 { return stops }
        var path = [base] + stops + [base]
        var improved = true
        var guardCount = 0
        while improved && guardCount < 60 {
            guardCount += 1
            improved = false
            for i in 1..<(path.count - 2) {
                for j in (i + 1)..<(path.count - 1) {
                    let d0 = Geo.nm(path[i - 1], path[i]) + Geo.nm(path[j], path[j + 1])
                    let d1 = Geo.nm(path[i - 1], path[j]) + Geo.nm(path[i], path[j + 1])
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
