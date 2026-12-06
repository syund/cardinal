// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import XCTest

@testable import CardinalCore

/// Plans recorded from the reference web tracker, run on this catalog's positions. The Swift
/// planner must reproduce each one, including which of two equally near fields it picks.
final class PlannerTests: XCTestCase {
    struct Fixture: Decodable {
        struct Pilot: Decodable {
            let name: String
            let airports: [String]
            let museums: [String]
        }
        struct Day: Decodable, Equatable {
            let start: String
            let end: String
            let closing: Bool
            let stops: [String]
        }
        struct Expected: Decodable {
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
    }
    struct File: Decodable { let scenarios: [Fixture] }

    let catalog = Catalog.standard

    func planner(_ f: Fixture) throws -> Planner {
        let crew = f.pilots.enumerated().map { i, fp -> Pilot in
            var p = Pilot(id: "p\(i)", name: fp.name, at: t0)
            for a in fp.airports { p.setStamp(.airport, a, stamped: true, at: t0) }
            for m in fp.museums { p.setStamp(.museum, m, stamped: true, at: t0) }
            return p
        }
        var o = PlanOptions()
        let c = f.controls
        o.mode = PlanMode(rawValue: c["mode"]!)!
        o.coverage = Coverage(rawValue: c["cov"]!)!
        o.target = Target(rawValue: c["target"]!)!
        o.museums = c["mus"] == "on"
        o.tas = Double(c["tas"]!)!
        o.groundMinutes = Double(c["gnd"]!)!
        o.budgetHours = Double(c["budget"]!)!
        o.gph = Double(c["gph"]!)!
        return try XCTUnwrap(Planner(catalog: catalog, crew: crew, home: f.base, options: o))
    }

    func testMatchesTheReference() throws {
        let file = try JSONDecoder().decode(File.self, from: try fixtureData("plans"))
        XCTAssertGreaterThanOrEqual(file.scenarios.count, 50)
        // The reference aims "next level" at the first pilot only. Cardinal takes every pilot on
        // the trip to their own next level (testNextLevelCoversEveryPilot), so those runs differ.
        for f in file.scenarios where !(f.controls["target"] == "next" && f.pilots.count > 1) {
            let p = try planner(f)
            let days = p.plan().map {
                Fixture.Day(
                    start: $0.start.id, end: $0.end.id, closing: $0.closes && p.options.mode == .tour,
                    stops: $0.stops.map(\.id))
            }
            XCTAssertEqual(days, f.expected.days, f.name)
            XCTAssertEqual(p.driveAirports.map(\.id), f.expected.driveAirports, f.name)
            XCTAssertEqual(p.flyMuseums.map(\.museum.id), f.expected.flyMuseums, f.name)
            XCTAssertEqual(p.driveMuseums.map(\.museum.id), f.expected.driveMuseums, f.name)
        }
    }

    func testNextLevelCoversEveryPilot() throws {
        let ids = catalog.airports.map(\.id).filter { !catalog.groundVisits().contains($0) && $0 != "KHEF" }
        var a = Pilot(id: "a", name: "A", at: t0)
        var b = Pilot(id: "b", name: "B", at: t0)
        for id in ids.prefix(23) { a.setStamp(.airport, id, stamped: true, at: t0) }  // 2 short of 25
        for id in ids.suffix(10) { b.setStamp(.airport, id, stamped: true, at: t0) }  // 15 short of 25
        var o = PlanOptions()
        o.target = .next
        o.coverage = .any
        for crew in [[a, b], [b, a]] {
            let planner = try XCTUnwrap(Planner(catalog: catalog, crew: crew, home: "KHEF", options: o))
            let gains = Dictionary(uniqueKeysWithValues: planner.report().gains.map { ($0.pilotID, $0.airportsAfter) })
            XCTAssertGreaterThanOrEqual(gains["a"]!, 25)
            XCTAssertGreaterThanOrEqual(gains["b"]!, 25)
            XCTAssertLessThan(gains["b"]!, 30, "stops once both reach Bronze, not every field")
        }
    }

    func testOnlyTheTripsPilotsCount() throws {
        var a = Pilot(id: "a", name: "A", at: t0)
        let b = Pilot(id: "b", name: "B", at: t0)
        for x in catalog.airports.dropFirst() { a.setStamp(.airport, x.id, stamped: true, at: t0) }
        let planner = try XCTUnwrap(Planner(catalog: catalog, crew: [a], home: "KHEF", options: PlanOptions()))
        XCTAssertEqual(planner.report().gains.map(\.pilotID), ["a"])
        XCTAssertLessThanOrEqual(planner.report().stopCount, 1, "B's missing fields stay out of A's trip")
        XCTAssertNil(Planner(catalog: catalog, crew: [], home: "KHEF", options: PlanOptions()))
        _ = b
    }

    func testOlderPlanOptionsDecodeWithEveryoneFlying() throws {
        var o = PlanOptions()
        o.sittingOut = ["x"]
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(o)) as! [String: Any]
        XCTAssertEqual(json["sittingOut"] as? [String], ["x"])
        json["sittingOut"] = nil
        let old = try JSONDecoder().decode(PlanOptions.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(old.sittingOut, [])
    }

    func testNothingLeftGivesNoPlan() throws {
        var p = Pilot(name: "T", at: t0)
        for a in catalog.airports { p.setStamp(.airport, a.id, stamped: true, at: t0) }
        let planner = try XCTUnwrap(Planner(catalog: catalog, crew: [p], home: "KHEF", options: PlanOptions()))
        XCTAssertTrue(planner.plan().isEmpty)
    }

    func testForeFlightURL() {
        XCTAssertEqual(
            ForeFlight.url(route: ["KHEF", "8W2", "KRIC"])?.absoluteString,
            "foreflightmobile://maps/search?q=KHEF+8W2+KRIC")
        XCTAssertEqual(ForeFlight.text(route: ["KHEF", "KRIC"]), "KHEF KRIC")
    }
}

final class PlanReportTests: XCTestCase {
    func testReportAddsUp() throws {
        var p = Pilot(name: "T", at: t0)
        for a in Catalog.standard.airports.prefix(20) { p.setStamp(.airport, a.id, stamped: true, at: t0) }
        var o = PlanOptions()
        o.museums = true
        let planner = try XCTUnwrap(Planner(catalog: .standard, crew: [p], home: "KHEF", options: o))
        let r = planner.report()
        XCTAssertFalse(r.days.isEmpty)
        XCTAssertEqual(r.stopCount, r.days.reduce(0) { $0 + $1.day.stops.count })
        XCTAssertEqual(r.distanceNM, r.days.flatMap(\.legs).reduce(0) { $0 + $1.nm }, accuracy: 1e-6)
        // Everything left is planned, so the gain takes the pilot to the full catalog (DCA by ground).
        XCTAssertEqual(r.gains[0].airportsAfter, 66)
        XCTAssertEqual(r.days.last?.legs.last?.isReturn, true)
        XCTAssertEqual(r.days.flatMap(\.legs).compactMap(\.newStampNumber).last, 66)
    }
}
