// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation

/// A position without a name: a corner of an airspace or a waypoint on a detour.
public struct Coordinate: Hashable, Codable, Located, Sendable {
    public let lat: Double
    public let lon: Double

    public init(lat: Double, lon: Double) {
        self.lat = lat
        self.lon = lon
    }
}

public enum AirspaceKind: String, Codable, Sendable {
    /// Military operations area. Legal to fly through; pilots often choose not to.
    case moa
    case restricted
    /// P-56 over Washington and the like. Never entered, whatever the switches say.
    case prohibited
}

/// One piece of Special Use Airspace: its outline and the altitudes it covers.
public struct AirspaceArea: Equatable, Sendable {
    public let name: String
    public let kind: AirspaceKind
    /// Feet. A floor given above ground level is kept as if it were above sea level, so the
    /// planner avoids more than it must, never less.
    public let floorFeet: Double
    public let ceilingFeet: Double
    /// The floor is measured from the ground rather than from sea level.
    public let floorAboveGround: Bool
    public let ring: [Coordinate]

    public init(
        name: String, kind: AirspaceKind, floorFeet: Double, ceilingFeet: Double, ring: [Coordinate],
        floorAboveGround: Bool = false
    ) {
        self.name = name
        self.kind = kind
        self.floorFeet = floorFeet
        self.ceilingFeet = ceilingFeet
        self.ring = ring
        self.floorAboveGround = floorAboveGround
    }

    /// Whether a place is inside the outline, whatever the altitude.
    public func contains(_ c: some Located) -> Bool { Geo.ring(ring, contains: c) }

    /// Whether any of the area lies between these altitudes, counting both ends.
    public func overlaps(_ band: ClosedRange<Double>) -> Bool {
        floorFeet <= band.upperBound && ceilingFeet >= band.lowerBound
    }

    /// How a pilot says it: "R-6601" for R-6601A, B and C, and "Vance 1A MOA" for a MOA.
    public var displayName: String {
        switch kind {
        case .restricted, .prohibited:
            var s = Substring(name)
            while let last = s.last, last.isLetter, s.dropLast().last?.isNumber == true { s = s.dropLast() }
            return String(s)
        case .moa:
            let words = name.split(separator: " ").map { w -> String in
                let lower = w.lowercased()
                if lower == "moa" { return "MOA" }
                return w.contains(where: \.isNumber) ? String(w) : lower.capitalized
            }
            let text = words.joined(separator: " ")
            return text.hasSuffix("MOA") ? text : text + " MOA"
        }
    }
}

/// What the planner avoids this time: the switches and the altitudes.
public struct AirspaceRules: Equatable, Sendable {
    public var avoidRestricted: Bool
    public var avoidMOAs: Bool
    /// Nil counts every area, at any altitude.
    public var cruise: CruiseAltitudes?

    public init(avoidRestricted: Bool = true, avoidMOAs: Bool = true, cruise: CruiseAltitudes? = nil) {
        self.avoidRestricted = avoidRestricted
        self.avoidMOAs = avoidMOAs
        self.cruise = cruise
    }

    /// Whether an area is open anywhere from the lower cruising altitude to the higher. It is then
    /// avoided both ways, so a leg takes the same route there and back.
    func meets(_ area: AirspaceArea) -> Bool {
        cruise.map { area.overlaps($0.band) } ?? true
    }
}

extension PlanOptions {
    /// The switches and altitudes as the planner and the map read them.
    public var airspaceRules: AirspaceRules {
        AirspaceRules(avoidRestricted: avoidRestricted, avoidMOAs: avoidMOAs, cruise: cruise)
    }
}

/// The FAA's Special Use Airspace, bundled with the app (`airspace.json`) and never refreshed by
/// it. Times of use are not kept: every area counts as always active.
public struct Airspace: Sendable {
    /// Nautical miles a route tries to keep from a MOA, restricted or prohibited area.
    public static let bufferNM = 5.0
    /// Names this data set, so routes worked out for it are kept for it alone.
    let id = UUID()
    public let areas: [AirspaceArea]
    /// When the FAA last edited the data it came from, as `yyyy-MM-dd`.
    public let dataEdited: String?
    public let frz: FlightRestrictedZone?
    /// Whether each area, in the order of `areas`, touches Virginia.
    private let touchesVirginia: [Bool]
    /// Whether the FRZ touches Virginia, which it does: it reaches Arlington and Fairfax.
    public let frzTouchesVirginia: Bool

    public init(areas: [AirspaceArea], dataEdited: String? = nil, frz: FlightRestrictedZone? = nil) {
        self.areas = areas
        self.dataEdited = dataEdited
        self.frz = frz
        self.touchesVirginia = areas.map { Virginia.touches($0.ring) }
        self.frzTouchesVirginia = frz.map { Virginia.touches($0.ring) } ?? false
    }

    /// The areas to avoid under these rules. Prohibited areas are always included. With
    /// `inVirginia`, only the ones that touch Virginia.
    public func blocked(_ rules: AirspaceRules, inVirginia: Bool = false) -> [AirspaceArea] {
        areas.indices.compactMap { i in
            let a = areas[i]
            if inVirginia && !touchesVirginia[i] { return nil }
            switch a.kind {
            case .prohibited: return a
            case .restricted: return rules.avoidRestricted && rules.meets(a) ? a : nil
            case .moa: return rules.avoidMOAs && rules.meets(a) ? a : nil
            }
        }
    }

    public static let standard: Airspace = {
        guard let url = Bundle.module.url(forResource: "airspace", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let file = try? JSONDecoder().decode(File.self, from: data)
        else { fatalError("airspace.json is missing or damaged") }
        return Airspace(areas: file.areas, dataEdited: file.dataEdited, frz: FlightRestrictedZone.standard)
    }()

    private struct File: Decodable {
        struct Row: Decodable {
            let n: String
            let k: AirspaceKind
            let lo: Double
            let hi: Double
            let ring: [Double]
            let agl: Bool?
        }
        let dataEdited: String?
        let areas: [AirspaceArea]

        enum CodingKeys: String, CodingKey { case dataEdited, areas }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            dataEdited = try c.decodeIfPresent(String.self, forKey: .dataEdited)
            areas = try c.decode([Row].self, forKey: .areas).map { r in
                AirspaceArea(
                    name: r.n, kind: r.k, floorFeet: r.lo, ceilingFeet: r.hi,
                    ring: stride(from: 0, to: r.ring.count - 1, by: 2).map {
                        Coordinate(lat: r.ring[$0], lon: r.ring[$0 + 1])
                    }, floorAboveGround: r.agl ?? false)
            }
        }
    }
}

/// Airspace over or around a field a leg starts or ends at. The leg cannot go round it.
public struct OverheadArea: Equatable, Hashable, Sendable {
    public let name: String
    /// The lowest floor of the area over that field, in feet. Zero reaches the ground.
    public let floorFeet: Double
    public let floorAboveGround: Bool
    /// The leg's altitude reaches the area, or nothing says a restricted area will be flown under.
    public let isCaution: Bool
}

extension Airspace {
    /// The areas these rules avoid that a field is inside the outline of, one per name, at the
    /// lowest floor. The altitude, the leg's own, does not choose them: a floor above the cruise is
    /// still worth knowing on the way in.
    func overhead(_ fields: [some Located], _ rules: AirspaceRules, altitudeFeet: Double?) -> [OverheadArea] {
        var everyAltitude = rules
        everyAltitude.cruise = nil
        var lowest: [String: AirspaceArea] = [:]
        for area in blocked(everyAltitude) where fields.contains(where: { area.contains($0) }) {
            if let kept = lowest[area.displayName], kept.floorFeet <= area.floorFeet { continue }
            lowest[area.displayName] = area
        }
        return lowest.sorted { $0.key < $1.key }.map { name, area in
            let caution = altitudeFeet.map { $0 >= area.floorFeet } ?? (area.kind != .moa)
            return OverheadArea(
                name: name, floorFeet: area.floorFeet, floorAboveGround: area.floorAboveGround, isCaution: caution)
        }
    }
}

/// How a leg meets an area it does not avoid: it starts inside and ends outside, the reverse,
/// starts and ends outside and passes through, or starts and ends inside.
public enum AirspacePassage: Equatable, Sendable {
    case stays
    case leaves
    case enters
    case crosses

    /// The same passage flown the other way.
    var reversed: AirspacePassage {
        switch self {
        case .leaves: .enters
        case .enters: .leaves
        case .crosses: .crosses
        case .stays: .stays
        }
    }
}

/// The Washington DC Flight Restricted Zone: always avoided. A pilot based at an airport inside it
/// leaves by the stretch of the boundary the FRZ NOTAM allows for that airport and comes back by
/// the field 14 CFR 93.343(e) routes its arrivals by (`frz.json`). The zone sits inside the DC SFRA,
/// a circle round the same VOR/DME, which plans fly through and only report.
public struct FlightRestrictedZone: Sendable {
    public let ring: [Coordinate]
    /// The stretch of the boundary each airport based inside the zone leaves by, by airport id.
    public let exits: [String: [Coordinate]]
    /// The point each airport based inside the zone routes its arrivals by, by airport id.
    public let arrivals: [String: Coordinate]
    /// The DCA VOR/DME, the center of the zone's arcs and of the SFRA.
    public let center: Coordinate
    /// The SFRA's radius round `center` (14 CFR 93.335).
    public let sfraRadiusNM: Double

    public init(
        ring: [Coordinate], exits: [String: [Coordinate]], arrivals: [String: Coordinate], center: Coordinate,
        sfraRadiusNM: Double
    ) {
        self.ring = ring
        self.exits = exits
        self.arrivals = arrivals
        self.center = center
        self.sfraRadiusNM = sfraRadiusNM
    }

    public static let standard: FlightRestrictedZone = {
        guard let url = Bundle.module.url(forResource: "frz", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let file = try? JSONDecoder().decode(File.self, from: data)
        else { fatalError("frz.json is missing or damaged") }
        func point(_ row: [Double]) -> Coordinate { Coordinate(lat: row[0], lon: row[1]) }
        return FlightRestrictedZone(
            ring: file.ring.map(point), exits: file.exits.mapValues { $0.map(point) },
            arrivals: file.arrivals.mapValues(point), center: point(file.center), sfraRadiusNM: file.sfraRadiusNM)
    }()

    /// Whether a place is inside the zone.
    public func contains(_ c: some Located) -> Bool { Geo.ring(ring, contains: c) }

    /// Whether a place is inside the SFRA.
    public func sfraContains(_ c: some Located) -> Bool { Geo.nm(center, c) < sfraRadiusNM }

    /// How a path flown through `points`, first to last, meets the zone. A path that starts and ends
    /// outside never goes through it, since the zone is always avoided; one that has to anyway
    /// reports it as an area it crosses.
    public func passage(along points: [Coordinate]) -> AirspacePassage? {
        guard let first = points.first, let last = points.last else { return nil }
        switch (contains(first), contains(last)) {
        case (true, false): return .leaves
        case (false, true): return .enters
        case (true, true): return .stays
        case (false, false): return nil
        }
    }

    /// How a path flown through `points`, first to last, meets the SFRA. A path between two places
    /// inside it is in it the whole way, for this purpose.
    public func sfraPassage(along points: [Coordinate]) -> AirspacePassage? {
        guard let first = points.first, let last = points.last else { return nil }
        switch (sfraContains(first), sfraContains(last)) {
        case (true, false): return .leaves
        case (false, true): return .enters
        case (true, true): return .stays
        case (false, false):
            // On this map the great circles flown are straight lines. A place too far away to be on
            // it is on no leg of a trip through Virginia.
            let map = Gnomonic(lat: center.lat, lon: center.lon)
            for k in 1..<points.count {
                guard let p = map.point(lat: points[k - 1].lat, lon: points[k - 1].lon),
                    let q = map.point(lat: points[k].lat, lon: points[k].lon)
                else { continue }
                let dx = q.x - p.x
                let dy = q.y - p.y
                let length2 = dx * dx + dy * dy
                let t = length2 < 1e-12 ? 0 : max(0, min(1, -(p.x * dx + p.y * dy) / length2))
                let x = p.x + t * dx
                let y = p.y + t * dy
                if Geo.nm(center, map.coordinate(x: x, y: y)) < sfraRadiusNM { return .crosses }
            }
            return nil
        }
    }

    private struct File: Decodable {
        let center: [Double]
        let sfraRadiusNM: Double
        let ring: [[Double]]
        let exits: [String: [[Double]]]
        let arrivals: [String: [Double]]
    }
}
