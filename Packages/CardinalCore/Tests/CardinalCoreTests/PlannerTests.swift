// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation
import Testing

@testable import CardinalCore

/// Plans recorded from the reference web tracker, run on this catalog's positions. The Swift
/// planner must reproduce each one, including which of two equally near fields it picks.
struct PlannerTests {
    struct Fixture: Decodable, Sendable, CustomTestStringConvertible {
        struct Pilot: Decodable, Sendable {
            let name: String
            let airports: [String]
            let museums: [String]
        }
        struct Day: Decodable, Equatable, Sendable {
            let start: String
            let end: String
            let closing: Bool
            let stops: [String]
        }
        struct Expected: Decodable, Sendable {
            let days: [Day]
            let driveAirports: [String]
            let flyMuseums: [String]
            let driveMuseums: [String]
        }
        let name: String
        let base: String
        let controls: [String: String]
        let pilots: [Pilot]
        let expected: Expected

        var testDescription: String { name }

        /// The control `key`, read with `parse`.
        func control<T>(_ key: String, _ parse: (String) -> T?) throws -> T {
            let text = try #require(controls[key], "\(name) has no \(key)")
            return try #require(parse(text), "\(name): \(key) is \(text)")
        }
    }
    struct File: Decodable { let scenarios: [Fixture] }

    static func recorded() throws -> [Fixture] {
        try JSONDecoder().decode(File.self, from: try fixtureData("plans")).scenarios
    }

    /// The reference aims "next level" at the first pilot only. Cardinal takes every pilot on the
    /// trip to their own next level (nextLevelCoversEveryPilot), so those runs differ.
    static let comparable = ((try? recorded()) ?? []).filter {
        !($0.controls["target"] == "next" && $0.pilots.count > 1)
    }

    let catalog = Catalog.standard

    func planner(_ f: Fixture) throws -> Planner {
        let crew = f.pilots.enumerated().map { i, fp -> Pilot in
            var p = Pilot(id: "p\(i)", name: fp.name, at: t0)
            for a in fp.airports { p.setStamp(.airport, a, stamped: true, at: t0) }
            for m in fp.museums { p.setStamp(.museum, m, stamped: true, at: t0) }
            return p
        }
        var o = PlanOptions()
        o.mode = try f.control("mode", PlanMode.init(rawValue:))
        o.coverage = try f.control("cov", Coverage.init(rawValue:))
        o.target = try f.control("target", Target.init(rawValue:))
        o.museums = f.controls["mus"] == "on"
        o.tas = try f.control("tas") { Double($0) }
        o.groundMinutes = try f.control("gnd") { Double($0) }
        o.budgetHours = try f.control("budget") { Double($0) }
        o.gph = try f.control("gph") { Double($0) }
        return try #require(Planner(catalog: catalog, crew: crew, home: f.base, options: o))
    }

    @Test func theRecordedScenariosAreAllRead() throws {
        let recorded = try Self.recorded()
        #expect(recorded.count >= 50)
        #expect(Self.comparable.count >= 40, "most scenarios are compared")
    }

    @Test(arguments: comparable)
    func matchesTheReference(_ f: Fixture) throws {
        let p = try planner(f)
        let days = p.plan().map {
            Fixture.Day(
                start: $0.start.id, end: $0.end.id, closing: $0.closes && p.options.mode == .tour,
                stops: $0.stops.map(\.id))
        }
        #expect(days == f.expected.days)
        #expect(p.driveAirports.map(\.id) == f.expected.driveAirports)
        #expect(p.flyMuseums.map(\.museum.id) == f.expected.flyMuseums)
        #expect(p.driveMuseums.map(\.museum.id) == f.expected.driveMuseums)
    }

    @Test func nextLevelCoversEveryPilot() throws {
        let ids = catalog.airports.map(\.id).filter { !catalog.groundVisits().contains($0) && $0 != "KHEF" }
        var a = Pilot(id: "a", name: "A", at: t0)
        var b = Pilot(id: "b", name: "B", at: t0)
        for id in ids.prefix(23) { a.setStamp(.airport, id, stamped: true, at: t0) }  // 2 short of 25
        for id in ids.suffix(10) { b.setStamp(.airport, id, stamped: true, at: t0) }  // 15 short of 25
        var o = PlanOptions()
        o.target = .next
        o.coverage = .any
        for crew in [[a, b], [b, a]] {
            let planner = try #require(Planner(catalog: catalog, crew: crew, home: "KHEF", options: o))
            let gains = Dictionary(uniqueKeysWithValues: planner.report().gains.map { ($0.pilotID, $0.airportsAfter) })
            #expect(try #require(gains["a"]) >= 25)
            let bAfter = try #require(gains["b"])
            #expect(bAfter >= 25)
            #expect(bAfter < 30, "stops once both reach Bronze, not every field")
        }
    }

    @Test func onlyTheTripsPilotsCount() throws {
        var a = Pilot(id: "a", name: "A", at: t0)
        let b = Pilot(id: "b", name: "B", at: t0)
        for x in catalog.airports.dropFirst() { a.setStamp(.airport, x.id, stamped: true, at: t0) }
        let planner = try #require(Planner(catalog: catalog, crew: [a], home: "KHEF", options: PlanOptions()))
        #expect(planner.report().gains.map(\.pilotID) == ["a"])
        #expect(planner.report().stopCount <= 1, "B's missing fields stay out of A's trip")
        #expect(Planner(catalog: catalog, crew: [], home: "KHEF", options: PlanOptions()) == nil)
        _ = b
    }

    @Test func olderPlanOptionsDecodeWithEveryoneFlying() throws {
        var o = PlanOptions()
        o.sittingOut = ["x"]
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(o)) as? [String: Any])
        #expect(json["sittingOut"] as? [String] == ["x"])
        json["sittingOut"] = nil
        let old = try JSONDecoder().decode(PlanOptions.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.sittingOut == [])
    }

    @Test func nothingLeftGivesNoPlan() throws {
        var p = Pilot(name: "T", at: t0)
        for a in catalog.airports { p.setStamp(.airport, a.id, stamped: true, at: t0) }
        let planner = try #require(Planner(catalog: catalog, crew: [p], home: "KHEF", options: PlanOptions()))
        #expect(planner.plan().isEmpty)
    }

    @Test(arguments: [
        (Coordinate(lat: 37.05, lon: -77.9), "37.0500N/077.9000W"),
        (Coordinate(lat: 8.5, lon: -122.45678), "08.5000N/122.4568W"),
        (Coordinate(lat: -33.9, lon: 151.2), "33.9000S/151.2000E"),
    ])
    func foreFlightWaypoint(_ c: Coordinate, _ text: String) {
        #expect(ForeFlight.waypoint(c) == text)
    }

    @Test func foreFlightURLKeepsWaypointsReadable() {
        #expect(
            ForeFlight.url(route: ["KHEF", "37.0500N/077.9000W", "KRIC"])?.absoluteString
                == "foreflightmobile://maps/search?q=KHEF+37.0500N/077.9000W+KRIC")
    }

    @Test func foreFlightURL() {
        #expect(
            ForeFlight.url(route: ["KHEF", "8W2", "KRIC"])?.absoluteString
                == "foreflightmobile://maps/search?q=KHEF+8W2+KRIC")
        #expect(ForeFlight.text(route: ["KHEF", "KRIC"]) == "KHEF KRIC")
    }
}

struct PlanReportTests {
    @Test func reportAddsUp() throws {
        var p = Pilot(name: "T", at: t0)
        for a in Catalog.standard.airports.prefix(20) { p.setStamp(.airport, a.id, stamped: true, at: t0) }
        var o = PlanOptions()
        o.museums = true
        let planner = try #require(Planner(catalog: .standard, crew: [p], home: "KHEF", options: o))
        let r = planner.report()
        #expect(r.days.isEmpty == false)
        #expect(r.stopCount == r.days.reduce(0) { $0 + $1.day.stops.count })
        #expect(abs(r.distanceNM - r.days.flatMap(\.legs).reduce(0) { $0 + $1.nm }) < 1e-6)
        // Everything left is planned, so the gain takes the pilot to the full catalog (DCA by ground).
        #expect(r.gains[0].airportsAfter == 66)
        #expect(r.days.last?.legs.last?.isReturn == true)
        #expect(r.days.flatMap(\.legs).compactMap(\.newStampNumber).last == 66)
    }

    struct Numbers: Sendable, CustomTestStringConvertible {
        let typed: [Double]
        let used: [Double]
        var testDescription: String { "\(typed)" }
    }

    /// Airspeed, fuel burn, minutes per stop, hours a day and altitude, as typed and as planned with.
    @Test(arguments: [
        Numbers(typed: [110, 9.5, 25, 5, 6500], used: [110, 9.5, 25, 5, 6500]),
        Numbers(typed: [0, 0, 0, 0, 0], used: [110, 0, 25, 5, 0]),
        Numbers(typed: [-1, -1, -1, -1, -1], used: [40, 0, 25, 1, 0]),
        Numbers(
            typed: [.infinity, .infinity, .infinity, .infinity, .infinity], used: [1_000, 10_000, 1_440, 24, 60_000]),
        Numbers(typed: [.nan, .nan, .nan, .nan, .nan], used: [110, 0, 25, 5, 0]),
    ])
    func aPlanUsesOnlyNumbersItCanFly(_ n: Numbers) throws {
        var o = PlanOptions()
        (o.tas, o.gph, o.groundMinutes) = (n.typed[0], n.typed[1], n.typed[2])
        (o.budgetHours, o.eastAltitudeFeet) = (n.typed[3], n.typed[4])
        let u = o.usable
        #expect([u.tas, u.gph, u.groundMinutes, u.budgetHours, u.eastAltitudeFeet] == n.used)
        #expect(u.usable == u)
        let planner = try #require(
            Planner(catalog: .standard, crew: [Pilot(name: "Riley", at: t0)], home: "0V4", options: o))
        #expect(planner.options == u)
        #expect(planner.report().airborneMinutes.isFinite)
    }
}
