// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation
import Testing

@testable import CardinalCore

/// Planning round restricted areas, MOAs, prohibited areas and the Washington FRZ.
struct AirspaceTests {
    /// A box on the map, in degrees.
    private func box(
        _ name: String, _ kind: AirspaceKind, lat: ClosedRange<Double>, lon: ClosedRange<Double>, floor: Double = 0,
        ceiling: Double = 99999
    ) -> AirspaceArea {
        AirspaceArea(
            name: name, kind: kind, floorFeet: floor, ceilingFeet: ceiling,
            ring: [
                Coordinate(lat: lat.lowerBound, lon: lon.lowerBound),
                Coordinate(lat: lat.lowerBound, lon: lon.upperBound),
                Coordinate(lat: lat.upperBound, lon: lon.upperBound),
                Coordinate(lat: lat.upperBound, lon: lon.lowerBound),
            ])
    }

    private func router(_ areas: [AirspaceArea], frz: FlightRestrictedZone? = nil) -> Router {
        Router(areas: areas, frz: frz, referenceLat: 38, referenceLon: -77.5)
    }

    private func point(_ id: String, _ lat: Double, _ lon: Double) -> RoutePoint {
        RoutePoint(id: id, lat: lat, lon: lon)
    }

    // MARK: Which areas count

    struct Case: CustomTestStringConvertible, Sendable {
        let rules: AirspaceRules
        let blocked: [String]
        var testDescription: String {
            "restricted \(rules.avoidRestricted), MOAs \(rules.avoidMOAs), altitude \(rules.cruise.map { "\($0.east) east, \($0.west) west" } ?? "blank")"
        }
    }

    static let cases = [
        Case(rules: AirspaceRules(), blocked: ["R-1", "MOA", "P-1"]),
        Case(rules: AirspaceRules(avoidRestricted: false), blocked: ["MOA", "P-1"]),
        Case(rules: AirspaceRules(avoidMOAs: false), blocked: ["R-1", "P-1"]),
        Case(rules: AirspaceRules(avoidRestricted: false, avoidMOAs: false), blocked: ["P-1"]),
        Case(rules: AirspaceRules(cruise: CruiseAltitudes(bothWays: 3000)), blocked: ["R-1", "P-1"]),
        Case(rules: AirspaceRules(cruise: CruiseAltitudes(bothWays: 6500)), blocked: ["P-1"]),
        Case(rules: AirspaceRules(cruise: CruiseAltitudes(bothWays: 9000)), blocked: ["MOA", "P-1"]),
        Case(rules: AirspaceRules(cruise: CruiseAltitudes(bothWays: 4500)), blocked: ["R-1", "P-1"]),
        // Open at either altitude, or anywhere between them, whichever way each is flown.
        Case(rules: AirspaceRules(cruise: CruiseAltitudes(east: 3500, west: 6500)), blocked: ["R-1", "P-1"]),
        Case(rules: AirspaceRules(cruise: CruiseAltitudes(east: 6500, west: 8500)), blocked: ["MOA", "P-1"]),
        Case(rules: AirspaceRules(cruise: CruiseAltitudes(east: 8500, west: 6500)), blocked: ["MOA", "P-1"]),
        Case(rules: AirspaceRules(cruise: CruiseAltitudes(east: 5500, west: 6500)), blocked: ["P-1"]),
        Case(rules: AirspaceRules(cruise: CruiseAltitudes(east: 3500, west: 18500)), blocked: ["R-1", "MOA", "P-1"]),
        Case(rules: AirspaceRules(cruise: CruiseAltitudes(east: 5500, west: 18500)), blocked: ["MOA", "P-1"]),
    ]

    @Test(arguments: cases)
    func theSwitchesAndTheAltitudeChooseTheAreas(_ c: Case) {
        let space = Airspace(areas: [
            box("R-1", .restricted, lat: 0...1, lon: 0...1, floor: 0, ceiling: 4500),
            box("MOA", .moa, lat: 0...1, lon: 0...1, floor: 8000, ceiling: 18000),
            box("P-1", .prohibited, lat: 0...1, lon: 0...1, floor: 0, ceiling: 1500),
        ])
        #expect(space.blocked(c.rules).map(\.name) == c.blocked)
    }

    @Test func aProhibitedAreaIsAvoidedWhateverTheAltitude() {
        let space = Airspace(areas: [box("P-1", .prohibited, lat: 0...1, lon: 0...1, floor: 0, ceiling: 1500)])
        #expect(space.blocked(AirspaceRules(cruise: CruiseAltitudes(bothWays: 9000))).count == 1)
    }

    @Test(arguments: [("R-6601A", "R-6601"), ("R-6604", "R-6604"), ("P-56", "P-56")])
    func restrictedAreasLoseTheirLayerLetter(_ name: String, _ shown: String) {
        let kind: AirspaceKind = name.hasPrefix("P") ? .prohibited : .restricted
        #expect(AirspaceArea(name: name, kind: kind, floorFeet: 0, ceilingFeet: 1, ring: []).displayName == shown)
    }

    @Test func aMOAIsNamedLikeAPilotSaysIt() {
        #expect(
            AirspaceArea(name: "VANCE 1A MOA", kind: .moa, floorFeet: 0, ceilingFeet: 1, ring: []).displayName
                == "Vance 1A MOA")
        #expect(
            AirspaceArea(name: "WALKER", kind: .moa, floorFeet: 0, ceilingFeet: 1, ring: []).displayName
                == "Walker MOA")
    }

    // MARK: Fields under airspace

    struct Overhead: CustomTestStringConvertible, Sendable {
        let kind: AirspaceKind
        let altitude: Double?
        let caution: Bool
        var testDescription: String { "\(kind) at \(altitude.map { "\($0)" } ?? "blank")" }
    }

    @Test(arguments: [
        Overhead(kind: .moa, altitude: nil, caution: false),
        Overhead(kind: .moa, altitude: 3000, caution: false),
        Overhead(kind: .moa, altitude: 4000, caution: true),
        Overhead(kind: .restricted, altitude: nil, caution: true),
        Overhead(kind: .restricted, altitude: 3000, caution: false),
    ])
    func aFieldUnderAnAreaSaysHowLowToStay(_ c: Overhead) {
        let space = Airspace(areas: [
            box("AREA", c.kind, lat: 36.9...37.1, lon: -78.1 ... -77.9, floor: 4000, ceiling: 10000)
        ])
        let under = space.overhead(
            [point("A", 37, -78), point("B", 37, -77)], AirspaceRules(), altitudeFeet: c.altitude)
        #expect(under.map(\.floorFeet) == [4000])
        #expect(under.map(\.isCaution) == [c.caution])
    }

    @Test func aFieldUnderAnAreaThatIsNotAvoidedSaysNothing() {
        let space = Airspace(areas: [box("MOA", .moa, lat: 36.9...37.1, lon: -78.1 ... -77.9, floor: 4000)])
        #expect(space.overhead([point("A", 37, -78)], AirspaceRules(avoidMOAs: false), altitudeFeet: nil).isEmpty)
        #expect(space.overhead([point("B", 37, -77)], AirspaceRules(), altitudeFeet: nil).isEmpty)
    }

    @Test(arguments: [("KBKT", "Barfoot 3 MOA", 4000.0), ("KTGI", "R-4006", 3500.0)])
    func theRealFieldsUnderAirspaceAreFound(_ id: String, _ name: String, _ floor: Double) throws {
        let field = try #require(Catalog.standard.airport(id))
        let under = Airspace.standard.overhead([field], AirspaceRules(), altitudeFeet: nil)
        #expect(under.map(\.name) == [name])
        #expect(under.first?.floorFeet == floor)
        #expect(under.first?.floorAboveGround == false)
    }

    // MARK: Routing

    @Test func aLegAroundABoxIsBentAndLongerButNotMuch() {
        let r = router([box("R-9", .restricted, lat: 36.9...37.1, lon: -77.55 ... -77.45)])
        let a = point("A", 37.0, -78.0)
        let b = point("B", 37.0, -77.0)
        let straight = Geo.nm(a, b)
        let leg = r.route(from: a, to: b)
        #expect(leg.nm > straight)
        #expect(leg.nm < straight * 1.25)
        #expect(leg.via.count >= 2)
        #expect(leg.avoids == ["R-9"])
        #expect(leg.crosses.isEmpty)
    }

    @Test func aRouteKeepsFiveMilesFromAnAreaItHasRoomToClear() {
        let r = router([box("R-9", .restricted, lat: 36.9...37.1, lon: -77.55 ... -77.45)])
        let leg = r.route(from: point("A", 37.0, -78.0), to: point("B", 37.0, -77.0))
        #expect(leg.near.isEmpty)
        // Five nautical miles is a twelfth of a degree of latitude.
        #expect(leg.via.allSatisfy { $0.lat > 37.18 || $0.lat < 36.82 })
    }

    @Test func aStraightLegThatPassesTooCloseIsBentClear() {
        // The area's south edge is 1.8 nm north of the straight line.
        let r = router([box("R-9", .restricted, lat: 37.03...37.2, lon: -77.55 ... -77.45)])
        let leg = r.route(from: point("A", 37.0, -78.0), to: point("B", 37.0, -77.0))
        #expect(!leg.via.isEmpty)
        #expect(leg.near.isEmpty)
    }

    @Test func aFieldCloseToAnAreaIsStillReachedAndSaysHowClose() {
        // The field is 2.4 nm east of the area.
        let r = router([box("R-9", .restricted, lat: 36.9...37.1, lon: -77.65 ... -77.55)])
        let leg = r.route(from: point("A", 37.0, -77.5), to: point("B", 37.0, -77.0))
        #expect(leg.crosses.isEmpty)
        #expect(leg.near.map(\.name) == ["R-9"])
        #expect(abs((leg.near.first?.nm ?? 0) - 2.4) < 0.1)
    }

    /// The map is centered far from Virginia for a home field across the country, and stretches here.
    @Test(arguments: [-78.0, -98, -118])
    func theDistanceIsInTrueMilesHoweverFarTheMapReaches(_ referenceLon: Double) {
        let r = Router(
            areas: [box("R-9", .restricted, lat: 36.9...37.1, lon: -77.65 ... -77.55)], frz: nil, referenceLat: 37,
            referenceLon: referenceLon)
        let close = r.route(from: point("A", 37.0, -77.5), to: point("B", 37.0, -77.0))
        #expect(abs((close.near.first?.nm ?? 0) - 2.4) < 0.1)
        let around = r.route(from: point("C", 37.0, -78.0), to: point("B", 37.0, -77.0))
        #expect(!around.via.isEmpty && around.near.isEmpty)
    }

    @Test func aGapNarrowerThanTheBufferIsFlownWhenTheWayRoundIsLong() {
        // Two areas with about 4 nm between them, each reaching 60 nm away from the gap.
        let r = router([
            box("R-1", .restricted, lat: 36.0...36.967, lon: -77.55 ... -77.45),
            box("R-2", .restricted, lat: 37.033...38.0, lon: -77.55 ... -77.45),
        ])
        let a = point("A", 37.0, -78.0)
        let b = point("B", 37.0, -77.0)
        let leg = r.route(from: a, to: b)
        #expect(leg.nm < Geo.nm(a, b) * 1.01)
        #expect(leg.near.map(\.name) == ["R-1", "R-2"])
        #expect(leg.crosses.isEmpty)
    }

    @Test func theWayBackIsTheSameLegTheOtherWay() {
        let r = router([box("R-9", .restricted, lat: 36.9...37.1, lon: -77.55 ... -77.45)])
        let a = point("A", 37.0, -78.0)
        let b = point("B", 37.0, -77.0)
        let there = r.route(from: a, to: b)
        let back = r.route(from: b, to: a)
        #expect(back.nm == there.nm)
        #expect(back.via == there.via.reversed())
    }

    @Test func aLegThatMissesEveryAreaIsStraight() {
        let r = router([box("R-9", .restricted, lat: 37.4...37.6, lon: -77.55 ... -77.45)])
        let a = point("A", 37.0, -78.0)
        let b = point("B", 37.0, -77.0)
        let leg = r.route(from: a, to: b)
        #expect(leg.nm == Geo.nm(a, b))
        #expect(leg.via.isEmpty)
        #expect(leg.avoids.isEmpty)
    }

    @Test func aFieldInsideAnAreaMayLeaveIt() {
        let r = router([box("R-9", .restricted, lat: 36.9...37.1, lon: -78.1 ... -77.9)])
        let a = point("A", 37.0, -78.0)
        let b = point("B", 37.0, -77.0)
        let leg = r.route(from: a, to: b)
        #expect(leg.nm == Geo.nm(a, b), "the field it starts on is exempt from the area around it")
        #expect(leg.crosses.isEmpty)
    }

    @Test func aDetourMeetsTheNextAreaAndGoesRoundThatToo() {
        let r = router([
            box("R-1", .restricted, lat: 36.2...37.05, lon: -77.55 ... -77.45),
            box("R-2", .restricted, lat: 37.052...37.35, lon: -77.7 ... -77.3),
        ])
        let a = point("A", 37.0, -78.0)
        let b = point("B", 37.0, -77.0)
        let leg = r.route(from: a, to: b)
        #expect(Set(leg.avoids) == ["R-1", "R-2"])
        #expect(leg.crosses.isEmpty)
        #expect(r.crossed(from: a, via: leg.via, to: b).isEmpty, "the bent path touches no area")
    }

    @Test func aFieldShutInByAreasIsReachedStraightAndTheLegSaysSo() {
        let r = router([
            box("R-3", .restricted, lat: 37.04...37.1, lon: -77.1 ... -76.9),
            box("R-4", .restricted, lat: 36.9...36.96, lon: -77.1 ... -76.9),
            box("R-5", .restricted, lat: 36.9...37.1, lon: -77.1 ... -77.04),
            box("R-6", .restricted, lat: 36.9...37.1, lon: -76.96 ... -76.9),
        ])
        let a = point("A", 37.0, -78.0)
        let b = point("B", 37.0, -77.0)
        let leg = r.route(from: a, to: b)
        #expect(leg.nm == Geo.nm(a, b))
        #expect(leg.via.isEmpty)
        #expect(!leg.crosses.isEmpty)
    }

    @Test func aHollowInAnAreaIsLeftByItsOpenSide() {
        // The field stands in a U open to the west, deep enough that no corner of the area's
        // convex hull is in sight.
        let u = AirspaceArea(
            name: "R-7", kind: .restricted, floorFeet: 0, ceilingFeet: 99999,
            ring: [
                (36.7, -77.6), (36.7, -76.8), (37.3, -76.8), (37.3, -77.6), (37.2, -77.6), (37.2, -77.3),
                (37.25, -77.3), (37.25, -76.9), (36.75, -76.9), (36.75, -77.3), (36.8, -77.3), (36.8, -77.6),
            ].map { Coordinate(lat: $0.0, lon: $0.1) })
        let r = router([u])
        let a = point("A", 37.0, -77.0)
        let b = point("B", 37.0, -76.0)
        let leg = r.route(from: a, to: b)
        #expect(leg.crosses.isEmpty)
        #expect(leg.via.contains { $0.lon < -77.3 }, "out of the open side")
        #expect(r.crossed(from: a, via: leg.via, to: b).isEmpty)
    }

    /// Four sides round the field at B, the east one of the given kind.
    private func pen(east: AirspaceKind) -> [AirspaceArea] {
        [
            box("R-3", .restricted, lat: 37.04...37.1, lon: -77.1 ... -76.9),
            box("R-4", .restricted, lat: 36.9...36.96, lon: -77.1 ... -76.9),
            box("R-5", .restricted, lat: 36.9...37.1, lon: -77.1 ... -77.04),
            box("GATE MOA", east, lat: 36.9...37.1, lon: -76.96 ... -76.9),
        ]
    }

    @Test func aFieldShutInCrossesAMOABeforeARestrictedArea() {
        let r = router(pen(east: .moa))
        let leg = r.route(from: point("A", 37.0, -78.0), to: point("B", 37.0, -77.0))
        #expect(leg.crosses == ["Gate MOA"])
        #expect(leg.via.contains { $0.lon > -76.9 }, "round to the far side, where the MOA is")
        #expect(!leg.avoids.contains("Gate MOA"))
    }

    @Test func aFieldShutInByAProhibitedAreaIsLeftAnotherWay() {
        let r = router(pen(east: .prohibited))
        let leg = r.route(from: point("A", 37.0, -76.0), to: point("B", 37.0, -77.0))
        #expect(leg.crosses.count == 1)
        #expect(leg.crosses.first?.hasPrefix("R-") == true)
    }

    // MARK: Real routes, checked against the FAA's outlines

    /// The areas a leg goes into, found by walking the great circle of each part of it. Areas over
    /// either end don't count, nor the FRZ for a field inside it.
    private func entered(_ leg: RoutedLeg, from a: Stop, to b: Stop, in space: Airspace) -> Set<String> {
        func areas(at c: some Located) -> Set<String> {
            var names = Set(space.blocked(AirspaceRules()).filter { $0.contains(c) }.map(\.displayName))
            if space.frz?.contains(c) == true { names.insert("DC FRZ") }
            return names
        }
        let points = [Coordinate(lat: a.lat, lon: a.lon)] + leg.via + [Coordinate(lat: b.lat, lon: b.lon)]
        func walk(_ p: Coordinate, _ q: Coordinate) -> Set<String> {
            let mid = Geo.midpoint(p, q)
            return Geo.nm(p, q) < 0.5 ? areas(at: mid) : walk(p, mid).union(walk(mid, q))
        }
        var found = Set<String>()
        for (p, q) in zip(points, points.dropFirst()) { found.formUnion(walk(p, q)) }
        return found.subtracting(areas(at: a)).subtracting(areas(at: b))
    }

    /// Far homes, whose long legs bow away from a straight line on a flat map, and homes in a pocket
    /// between areas.
    @Test(arguments: [
        "KTEB KMTV", "KTEB KTGI", "KMEM KEZF", "KDAL KOKV", "1E8 KOFP", "1E8 KGVE", "KJES KCHO", "5W4 KTGI",
        "82C KCHO",
    ])
    func aLegGoesIntoOnlyTheAreasItNames(_ ends: String) throws {
        let ids = ends.split(separator: " ").map(String.init)
        let planner = try planner(home: ids[0], needing: [], airspace: .standard)
        let field = Stop(try #require(Catalog.standard.airport(ids[1])))
        let leg = planner.leg(planner.homeStop, field)
        let real = entered(leg, from: planner.homeStop, to: field, in: .standard)
        #expect(real.subtracting(leg.crosses).isEmpty, "hides \(real)")
        #expect(!real.contains("DC FRZ") && !real.contains { $0.hasPrefix("P-") })
    }

    /// Mauston-New Lisbon stands in a hollow whose open side leads out clear of every area.
    @Test func aFieldWithAWayOutTakesIt() throws {
        let planner = try planner(home: "82C", needing: [], airspace: .standard)
        let leg = planner.leg(planner.homeStop, Stop(try #require(Catalog.standard.airport("KCHO"))))
        #expect(leg.crosses.isEmpty)
    }

    /// Raeford has a MOA in every direction, and restricted areas in some.
    @Test func aFieldOnlyAMOAShutsInKeepsOutOfRestrictedAreas() throws {
        let planner = try planner(home: "5W4", needing: [], airspace: .standard)
        for id in ["KCHO", "KTGI", "KOFP"] {
            let leg = planner.leg(planner.homeStop, Stop(try #require(Catalog.standard.airport(id))))
            #expect(!leg.crosses.isEmpty)
            #expect(leg.crosses.allSatisfy { $0.hasSuffix("MOA") }, "to \(id): \(leg.crosses)")
        }
    }

    @Test(arguments: [(38.0, -77.5, 41.0, -120.0), (38.0, -77.5, 25.0, -80.0), (52.0, 170.0, 60.0, -150.0)])
    func theMapGivesBackThePlaceItWasGiven(_ lat0: Double, _ lon0: Double, _ lat: Double, _ lon: Double) throws {
        let map = Gnomonic(lat: lat0, lon: lon0)
        let p = try #require(map.point(lat: lat, lon: lon))
        let c = map.coordinate(x: p.x, y: p.y)
        #expect(abs(c.lat - lat) < 1e-9)
        #expect(abs(c.lon - lon) < 1e-9)
    }

    // MARK: The Washington FRZ

    /// The DCA VOR's radials read 9° more than true bearings.
    private static func radial(of c: Coordinate) -> Double {
        (Geo.course(from: FlightRestrictedZone.standard.center, to: c) + 9).truncatingRemainder(dividingBy: 360)
    }

    struct Corner: CustomTestStringConvertible, Sendable {
        let radial: Double
        let nm: Double
        /// Degrees, minutes and seconds north and west, as published.
        let north: [Double]
        let west: [Double]
        var testDescription: String { "\(Int(radial)) radial at \(Int(nm)) nm" }

        static func degrees(_ dms: [Double]) -> Double { dms[0] + dms[1] / 60 + dms[2] / 3600 }
        var place: Coordinate { Coordinate(lat: Self.degrees(north), lon: -Self.degrees(west)) }
    }

    /// 14 CFR 93.335 gives each corner's coordinates as well as its radial and distance.
    @Test(arguments: [
        Corner(radial: 311, nm: 15, north: [38, 59, 31], west: [77, 18, 30]),
        Corner(radial: 2, nm: 15, north: [39, 6, 28], west: [77, 4, 32]),
        Corner(radial: 49, nm: 14, north: [39, 2, 18], west: [76, 50, 38]),
        Corner(radial: 64, nm: 13, north: [38, 59, 1], west: [76, 48, 32]),
        Corner(radial: 276, nm: 13, north: [38, 50, 53], west: [77, 18, 48]),
    ])
    func theFRZHasTheCornersOfTheRegulation(_ corner: Corner) {
        let zone = FlightRestrictedZone.standard
        #expect(abs(Self.radial(of: corner.place) - corner.radial) < 0.5)
        #expect(abs(Geo.nm(zone.center, corner.place) - corner.nm) < 0.1)
        #expect(zone.ring.contains { Geo.nm($0, corner.place) < 0.05 })
    }

    @Test func theFRZIsGoneRoundEvenWithNoSwitchOn() {
        let r = router([], frz: .standard)
        let a = point("W", 38.86, -77.7)
        let b = point("E", 38.86, -76.3)
        let leg = r.route(from: a, to: b)
        #expect(leg.avoids == ["DC FRZ"])
        #expect(leg.nm > Geo.nm(a, b) + 5)
    }

    @Test func collegeParkLeavesByTheSectorTheNOTAMAllows() throws {
        let r = router([], frz: .standard)
        let home = point("KCGS", 38.9805, -76.9222)
        let jyo = point("KJYO", 39.0779, -77.5575)
        let leg = r.route(from: home, to: jyo)
        #expect(leg.frz == .leaves)
        let exit = try #require(leg.via.first)
        let center = FlightRestrictedZone.standard.center
        let radial = Self.radial(of: exit)
        #expect(radial >= 345 || radial <= 105, "between the 345 and 105 radials, got \(radial)")
        #expect(Geo.nm(center, exit) > 12.5)
        #expect(leg.nm < Geo.nm(home, jyo) * 1.8)
    }

    @Test func collegeParkArrivalsRouteByFreeway() throws {
        let r = router([], frz: .standard)
        let home = point("KCGS", 38.9805, -76.9222)
        let jyo = point("KJYO", 39.0779, -77.5575)
        let back = r.route(from: jyo, to: home)
        #expect(back.frz == .enters)
        #expect(back.via.last == FlightRestrictedZone.standard.arrivals["KCGS"])
        #expect(back.via != r.route(from: home, to: jyo).via.reversed(), "arrives a different way than it leaves")
        // Up to the arrival point, which is outside the zone, the route stays out of it.
        let arrival = try #require(back.via.last)
        let freeway = point("W00", arrival.lat, arrival.lon)
        #expect(r.crossed(from: jyo, via: Array(back.via.dropLast()), to: freeway).isEmpty)
        #expect(!back.avoids.contains("DC FRZ"))
    }

    @Test func potomacAirfieldLeavesBySouth() throws {
        let r = router([], frz: .standard)
        let home = point("KVKX", 38.7486, -76.9559)
        let far = point("KFAR", 38.2, -77.45)
        let leg = r.route(from: home, to: far)
        #expect(leg.frz == .leaves)
        let exit = try #require(leg.via.first)
        let radial = Self.radial(of: exit)
        #expect(radial >= 123 && radial <= 202, "between the 123 and 202 radials, got \(radial)")
        let back = r.route(from: far, to: home)
        #expect(back.via.last == FlightRestrictedZone.standard.arrivals["KVKX"])
    }

    @Test func aHomeInsideTheFRZButWithoutAnExitLeavesStraight() {
        let r = router([], frz: .standard)
        let home = point("XXXX", 38.9, -77.0)
        let far = point("KFAR", 38.2, -77.45)
        let leg = r.route(from: home, to: far)
        #expect(leg.via.isEmpty)
        #expect(leg.nm == Geo.nm(home, far))
        #expect(leg.frz == .leaves && leg.sfra == .leaves)
    }

    // MARK: The DC SFRA, flown through and reported

    struct SFRAField: CustomTestStringConvertible, Sendable {
        let id: String
        let lat: Double
        let lon: Double
        let inside: Bool
        var testDescription: String { id }
    }

    /// The 30 nm is nautical: Leesburg, at 27.6 nm, is inside.
    @Test(arguments: [
        SFRAField(id: "KJYO", lat: 39.0779, lon: -77.5575, inside: true),
        SFRAField(id: "KHEF", lat: 38.7214, lon: -77.5152, inside: true),
        SFRAField(id: "KIAD", lat: 38.9445, lon: -77.4558, inside: true),
        SFRAField(id: "KRMN", lat: 38.3983, lon: -77.4553, inside: false),
        SFRAField(id: "KHWY", lat: 38.5864, lon: -77.7106, inside: false),
    ])
    func whichFieldsAreInTheSFRA(_ f: SFRAField) {
        #expect(FlightRestrictedZone.standard.sfraContains(Coordinate(lat: f.lat, lon: f.lon)) == f.inside)
    }

    struct SFRALeg: CustomTestStringConvertible, Sendable {
        let name: String
        let from: (String, Double, Double)
        let to: (String, Double, Double)
        let frz: AirspacePassage?
        let sfra: AirspacePassage?
        var testDescription: String { name }
    }

    @Test(arguments: [
        SFRALeg(
            name: "College Park to Leesburg", from: ("KCGS", 38.9805, -76.9222), to: ("KJYO", 39.0779, -77.5575),
            frz: .leaves, sfra: .stays),
        SFRALeg(
            name: "College Park to Reagan", from: ("KCGS", 38.9805, -76.9222), to: ("KDCA", 38.8521, -77.0377),
            frz: .stays, sfra: .stays),
        SFRALeg(
            name: "College Park to Culpeper", from: ("KCGS", 38.9805, -76.9222), to: ("KCJR", 38.5267, -77.8592),
            frz: .leaves, sfra: .leaves),
        SFRALeg(
            name: "Culpeper to College Park", from: ("KCJR", 38.5267, -77.8592), to: ("KCGS", 38.9805, -76.9222),
            frz: .enters, sfra: .enters),
        SFRALeg(
            name: "Leesburg to Warrenton", from: ("KJYO", 39.0779, -77.5575), to: ("KHWY", 38.5864, -77.7106),
            frz: nil, sfra: .leaves),
        SFRALeg(
            name: "Stafford to Manassas", from: ("KRMN", 38.3983, -77.4553), to: ("KHEF", 38.7214, -77.5152),
            frz: nil, sfra: .enters),
        SFRALeg(
            name: "West to east past DC", from: ("W", 38.86, -77.7), to: ("E", 38.86, -76.3), frz: nil,
            sfra: .crosses),
        SFRALeg(
            name: "Dulles to Manassas", from: ("KIAD", 38.9445, -77.4558), to: ("KHEF", 38.7214, -77.5152), frz: nil,
            sfra: .stays),
        SFRALeg(
            name: "Warrenton to Culpeper", from: ("KHWY", 38.5864, -77.7106), to: ("KCJR", 38.5267, -77.8592),
            frz: nil, sfra: nil),
        SFRALeg(
            name: "Edgewater to Crewe, past the edge", from: ("N87", 40.1867, -74.6217), to: ("W81", 37.1810, -78.0982),
            frz: nil, sfra: .crosses),
    ])
    func eachLegSaysHowItMeetsTheFRZAndSFRA(_ c: SFRALeg) {
        let r = router([], frz: .standard)
        let leg = r.route(from: point(c.from.0, c.from.1, c.from.2), to: point(c.to.0, c.to.1, c.to.2))
        #expect(leg.frz == c.frz)
        #expect(leg.sfra == c.sfra)
    }

    // MARK: In a plan

    private func crew(needing airports: Set<String>) -> [Pilot] {
        var p = Pilot(id: "p0", name: "Riley", at: t0)
        for a in Catalog.standard.airports where !airports.contains(a.id) {
            p.setStamp(.airport, a.id, stamped: true, at: t0)
        }
        return [p]
    }

    private func planner(
        home: String, needing: Set<String>, airspace: Airspace?, tweak: (inout PlanOptions) -> Void = { _ in }
    ) throws -> Planner {
        var o = PlanOptions()
        o.mode = .home
        tweak(&o)
        return try #require(
            Planner(catalog: .standard, crew: crew(needing: needing), home: home, options: o, airspace: airspace))
    }

    /// Between Manassas and Leesburg, across the direct line.
    private let wall = Airspace(areas: [
        AirspaceArea(
            name: "R-9999A", kind: .restricted, floorFeet: 0, ceilingFeet: 4500,
            ring: [
                Coordinate(lat: 38.85, lon: -77.7), Coordinate(lat: 38.85, lon: -77.4),
                Coordinate(lat: 38.95, lon: -77.4), Coordinate(lat: 38.95, lon: -77.7),
            ])
    ])

    @Test func theReportShowsTheBentLegAndTheAreaItGoesRound() throws {
        let straight = try planner(home: "KHEF", needing: ["KJYO"], airspace: nil).report()
        let routed = try planner(home: "KHEF", needing: ["KJYO"], airspace: wall).report()
        let leg = try #require(routed.days.first?.legs.first)
        #expect(leg.avoids == ["R-9999"])
        #expect(!leg.via.isEmpty)
        let direct = try #require(straight.days.first?.legs.first)
        #expect(leg.nm > direct.nm)
        #expect(routed.avoided == ["R-9999"])
        let day = try #require(routed.days.first)
        #expect(!leg.via.isEmpty)
        #expect(day.route.first == "KHEF" && !day.route.contains { $0.contains("/") })
        let out = ["KHEF"] + leg.via.map(ForeFlight.waypoint) + ["KJYO"]
        #expect(Array(day.flownRoute.prefix(out.count)) == out)
        #expect(day.flownRoute.filter { !$0.contains("/") } == day.route)
        #expect(routed.days[0].airborneMinutes > straight.days[0].airborneMinutes)
        #expect(routed.days[0].distanceNM == routed.days[0].legs.map(\.nm).reduce(0, +))
    }

    /// Leesburg is north of Manassas, so the way out is flown at the eastbound altitude, under the
    /// area, and the way back at the westbound one, inside it.
    @Test func eachLegIsWarnedAtItsOwnAltitude() throws {
        let overLeesburg = Airspace(areas: [
            box("MOA", .moa, lat: 39.0...39.2, lon: -77.7 ... -77.4, floor: 4000, ceiling: 10000)
        ])
        let report = try planner(home: "KHEF", needing: ["KJYO"], airspace: overLeesburg) {
            $0.eastAltitudeFeet = 3500
            $0.westAltitudeFeet = 4500
        }.report()
        let legs = try #require(report.days.first?.legs)
        #expect(legs.map { $0.under.map(\.isCaution) } == [[false], [true]])
    }

    @Test func switchingTheAreaOffPlansTheStraightLeg() throws {
        let off = try planner(home: "KHEF", needing: ["KJYO"], airspace: wall) { $0.avoidRestricted = false }.report()
        let none = try planner(home: "KHEF", needing: ["KJYO"], airspace: nil).report()
        #expect(off.days[0].legs.map(\.nm) == none.days[0].legs.map(\.nm))
        #expect(off.avoided.isEmpty)
    }

    @Test func anAltitudeAboveTheAreaPlansTheStraightLeg() throws {
        let above = try planner(home: "KHEF", needing: ["KJYO"], airspace: wall) { $0.eastAltitudeFeet = 6500 }.report()
        #expect(above.avoided.isEmpty)
        let below = try planner(home: "KHEF", needing: ["KJYO"], airspace: wall) { $0.eastAltitudeFeet = 3500 }.report()
        #expect(below.avoided == ["R-9999"])
    }

    @Test func aPilotBasedAtCollegeParkPlansFromThere() throws {
        let p = try planner(home: "KCGS", needing: ["KJYO"], airspace: .standard)
        #expect(p.home.id == "KCGS")
        let leg = try #require(p.report().days.first?.legs.first)
        #expect(leg.frz == .leaves)
        #expect(leg.from.id == "KCGS" && leg.to.id == "KJYO")
    }

    @Test func aFieldOutsideTheCatalogEarnsNothingAndIsNeverAStop() throws {
        let p = try planner(home: "KCGS", needing: ["KJYO", "KHEF"], airspace: nil)
        #expect(p.plan().flatMap(\.stops).allSatisfy { $0.id != "KCGS" })
        #expect(Catalog.standard.airport("KCGS") == nil)
    }

    @Test func aWholeTripOverTheRealAirspaceReachesEveryStop() throws {
        let everything = Set(Catalog.standard.airports.map(\.id))
        let routed = try planner(home: "0V4", needing: everything, airspace: .standard) { $0.mode = .tour }
        let report = routed.report()
        let straight = try planner(home: "0V4", needing: everything, airspace: nil) { $0.mode = .tour }.report()
        #expect(report.stopCount == straight.stopCount)
        #expect(report.distanceNM >= straight.distanceNM * 0.98)
        #expect(report.days.flatMap(\.legs).allSatisfy { $0.nm.isFinite && $0.nm > 0 })
    }

    @Test func noLegOfARealPlanCrossesTheFRZ() throws {
        let everything = Set(Catalog.standard.airports.map(\.id))
        let report = try planner(home: "KJYO", needing: everything, airspace: .standard) { $0.mode = .tour }.report()
        #expect(!report.crossed.contains("DC FRZ"))
    }
}
