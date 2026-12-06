// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import XCTest

@testable import CardinalCore

final class CatalogTests: XCTestCase {
    let catalog = Catalog.standard

    func testSizes() {
        XCTAssertEqual(catalog.airports.count, 66)
        XCTAssertEqual(catalog.museums.count, 9)
        XCTAssertEqual(catalog.regions.count, 7)
        XCTAssertEqual(Set(catalog.airports.map(\.id)).count, 66)
    }

    func testEveryAirportHasARegion() {
        for a in catalog.airports { XCTAssertNotNil(catalog.region(a.region), a.id) }
    }

    func testOnlyDCAIsAGroundVisit() {
        XCTAssertEqual(catalog.airports.filter(\.groundVisit).map(\.id), ["KDCA"])
    }

    func testMuseumAnchors() throws {
        let anchors = MuseumAnchors.compute(catalog)
        XCTAssertEqual(anchors.count, 9)
        let milav = try XCTUnwrap(anchors["milav"])
        XCTAssertEqual(milav.field.id, "42VA")
        XCTAssertFalse(milav.field.stamps)
        XCTAssertFalse(milav.isDrive)
        XCTAssertEqual(try XCTUnwrap(anchors["udvar"]).field.id, "KIAD")
        XCTAssertFalse(try XCTUnwrap(anchors["udvar"]).isOnField)
        // No museum anchors to the FRZ field.
        XCTAssertFalse(anchors.values.contains { $0.field.id == "KDCA" })
    }

    func testGroundVisitsStartWithNationalAndCanBeChangedIndependently() {
        XCTAssertEqual(catalog.groundVisits(), ["KDCA"])
        XCTAssertEqual(catalog.groundVisits(overrides: ["KIAD": true]), ["KDCA", "KIAD"])
        XCTAssertEqual(catalog.groundVisits(overrides: ["KDCA": false]), [])
        XCTAssertEqual(catalog.groundVisits(overrides: ["KIAD": true, "KDCA": false]), ["KIAD"])
        // Only the two choices can change; any other override is ignored.
        XCTAssertEqual(catalog.groundVisits(overrides: ["KHEF": true]), ["KDCA"])
    }

    func testDullesAsAGroundVisitMovesTheUdvarAnchor() throws {
        let anchors = MuseumAnchors.compute(catalog, groundVisits: ["KIAD", "KDCA"])
        XCTAssertNotEqual(try XCTUnwrap(anchors["udvar"]).field.id, "KIAD")
    }

    func testNationalCanBeFlownWhenNotAGroundVisit() throws {
        let p = Pilot(name: "T", at: t0)
        let planner = try XCTUnwrap(
            Planner(
                catalog: catalog, crew: [p], home: "KHEF",
                options: PlanOptions(), groundVisits: []))
        XCTAssertTrue(planner.driveAirports.isEmpty)
        XCTAssertTrue(planner.plan().flatMap(\.stops).contains { $0.id == "KDCA" })
    }

    func testDullesAsAGroundVisitLeavesTheLegsAndJoinsTheDrives() throws {
        let p = Pilot(name: "T", at: t0)
        let planner = try XCTUnwrap(
            Planner(
                catalog: catalog, crew: [p], home: "KHEF",
                options: PlanOptions(), groundVisits: ["KIAD", "KDCA"]))
        XCTAssertEqual(Set(planner.driveAirports.map(\.id)), ["KIAD", "KDCA"])
        XCTAssertFalse(planner.plan().flatMap(\.stops).contains { ["KIAD", "KDCA"].contains($0.id) })
    }

    func testSettingsFromBeforeGroundVisitsStillLoad() throws {
        let old =
            #"{"home":"KRIC","updatedAt":"2026-11-02T00:00:00Z","plan":{"mode":"tour","coverage":"all","target":"all","museums":false,"tas":110,"groundMinutes":25,"budgetHours":5,"gph":9.5}}"#
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        let s = try d.decode(Settings.self, from: Data(old.utf8))
        XCTAssertEqual(s.groundVisits, [:])
        XCTAssertEqual(s.home, "KRIC")
        XCTAssertEqual(Settings().home, "0V4")
    }
}
