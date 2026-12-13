// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation
import Testing

@testable import CardinalCore

struct CatalogTests {
    let catalog = Catalog.standard

    @Test func sizes() {
        #expect(catalog.airports.count == 66)
        #expect(catalog.museums.count == 9)
        #expect(catalog.regions.count == 7)
        #expect(Set(catalog.airports.map(\.id)).count == 66)
    }

    @Test func airportsAToZHasEveryAirportInIdentifierOrder() {
        #expect(catalog.airportsAToZ.map(\.id) == catalog.airports.map(\.id).sorted())
    }

    @Test(arguments: Catalog.standard.airports)
    func everyAirportHasARegion(_ airport: Airport) {
        #expect(catalog.region(airport.region) != nil)
    }

    @Test func onlyDCAIsAGroundVisit() {
        #expect(catalog.airports.filter(\.groundVisit).map(\.id) == ["KDCA"])
    }

    @Test func museumAnchors() throws {
        let anchors = MuseumAnchors.compute(catalog)
        #expect(anchors.count == 9)
        let milav = try #require(anchors["milav"])
        #expect(milav.field.id == "42VA")
        #expect(milav.field.stamps == false)
        #expect(milav.isDrive == false)
        #expect(try #require(anchors["udvar"]).field.id == "KIAD")
        #expect(try #require(anchors["udvar"]).isOnField == false)
        // No museum anchors to the FRZ field.
        #expect(anchors.values.contains { $0.field.id == "KDCA" } == false)
    }

    @Test func groundVisitsStartWithNationalAndCanBeChangedIndependently() {
        #expect(catalog.groundVisits() == ["KDCA"])
        #expect(catalog.groundVisits(overrides: ["KIAD": true]) == ["KDCA", "KIAD"])
        #expect(catalog.groundVisits(overrides: ["KDCA": false]) == [])
        #expect(catalog.groundVisits(overrides: ["KIAD": true, "KDCA": false]) == ["KIAD"])
        // Only the two choices can change; any other override is ignored.
        #expect(catalog.groundVisits(overrides: ["KHEF": true]) == ["KDCA"])
    }

    @Test func dullesAsAGroundVisitMovesTheUdvarAnchor() throws {
        let anchors = MuseumAnchors.compute(catalog, groundVisits: ["KIAD", "KDCA"])
        #expect(try #require(anchors["udvar"]).field.id != "KIAD")
    }

    @Test func nationalCanBeFlownWhenNotAGroundVisit() throws {
        let p = Pilot(name: "T", at: t0)
        let planner = try #require(
            Planner(
                catalog: catalog, crew: [p], home: "KHEF",
                options: PlanOptions(), groundVisits: []))
        #expect(planner.driveAirports.isEmpty)
        #expect(planner.plan().flatMap(\.stops).contains { $0.id == "KDCA" })
    }

    @Test func dullesAsAGroundVisitLeavesTheLegsAndJoinsTheDrives() throws {
        let p = Pilot(name: "T", at: t0)
        let planner = try #require(
            Planner(
                catalog: catalog, crew: [p], home: "KHEF",
                options: PlanOptions(), groundVisits: ["KIAD", "KDCA"]))
        #expect(Set(planner.driveAirports.map(\.id)) == ["KIAD", "KDCA"])
        #expect(planner.plan().flatMap(\.stops).contains { ["KIAD", "KDCA"].contains($0.id) } == false)
    }

    @Test func settingsFromBeforeGroundVisitsStillLoad() throws {
        let old =
            #"{"home":"KRIC","updatedAt":"2026-11-02T00:00:00Z","plan":{"mode":"tour","coverage":"all","target":"all","museums":false,"tas":110,"groundMinutes":25,"budgetHours":5,"gph":9.5}}"#
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        let s = try d.decode(Settings.self, from: Data(old.utf8))
        #expect(s.groundVisits == [:])
        #expect(s.home == "KRIC")
        #expect(Settings().home == "0V4")
    }
}

extension Airport: CustomTestStringConvertible {
    public var testDescription: String { id }
}
