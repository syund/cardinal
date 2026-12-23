// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Testing

@testable import CardinalCore

struct VirginiaTests {
    private func ring(_ s: Double, _ w: Double, _ n: Double, _ e: Double) -> [Coordinate] {
        [
            Coordinate(lat: s, lon: w), Coordinate(lat: s, lon: e), Coordinate(lat: n, lon: e),
            Coordinate(lat: n, lon: w),
        ]
    }

    @Test(arguments: [
        ("Richmond", 37.54, -77.43, true), ("Roanoke", 37.27, -79.94, true), ("Norfolk", 36.85, -76.29, true),
        ("the Chesapeake Bay off Reedville", 37.8, -76.1, true), ("Chincoteague", 37.93, -75.38, true),
        ("Raleigh", 35.78, -78.64, false), ("Baltimore", 39.29, -76.61, false), ("Washington", 38.89, -77.03, false),
        ("Charleston, West Virginia", 38.35, -81.63, false), ("the ocean, 60 nm out", 37.0, -74.5, false),
    ])
    func theOutlineHoldsVirginiaAndNothingElse(_ name: String, _ lat: Double, _ lon: Double, _ inside: Bool) {
        #expect(Virginia.contains(Coordinate(lat: lat, lon: lon)) == inside, "\(name)")
    }

    @Test func anAreaTouchesVirginiaWhenAnyPartIsInside() {
        #expect(Virginia.touches(ring(37.4, -77.6, 37.6, -77.3)), "a corner inside")
        #expect(Virginia.touches(ring(30, -90, 45, -60)), "Virginia inside it")
        #expect(Virginia.touches(ring(35, -79.5, 40, -79.4)), "a strip across the state with every corner outside")
        #expect(Virginia.touches(ring(36.2, -80.2, 36.8, -79.8)), "across the North Carolina line")
        #expect(!Virginia.touches(ring(35.5, -79, 36.2, -78)), "wholly in North Carolina")
        #expect(!Virginia.touches(ring(39, -77, 39.6, -76)), "wholly in Maryland")
        #expect(!Virginia.touches(ring(37, -75, 37.4, -74.4)), "out at sea")
    }

    @Test func tripMapsKeepTheVirginiaAirspaceAndDropTheRest() {
        let space = Airspace.standard
        let all = space.blocked(AirspaceRules())
        let named = Set(space.blocked(AirspaceRules(), inVirginia: true).map(\.displayName))
        #expect(named.contains("R-6608"), "Quantico")
        #expect(named.contains("Barfoot 1 MOA"))
        #expect(all.contains { $0.displayName == "R-5314" }, "the data holds Dare County, North Carolina")
        #expect(!named.contains("R-5314"))
        #expect(named.count < all.count / 10)
    }

    @Test func theFlightRestrictedZoneReachesVirginia() {
        #expect(Airspace.standard.frzTouchesVirginia)
        #expect(!Airspace(areas: []).frzTouchesVirginia)
    }

    @Test func switchesStillApplyInVirginia() {
        let space = Airspace.standard
        let both = space.blocked(AirspaceRules(), inVirginia: true)
        let noMOAs = space.blocked(AirspaceRules(avoidMOAs: false), inVirginia: true)
        let neither = space.blocked(AirspaceRules(avoidRestricted: false, avoidMOAs: false), inVirginia: true)
        #expect(both.contains { $0.kind == .moa } && !noMOAs.contains { $0.kind == .moa })
        #expect(noMOAs.contains { $0.kind == .restricted } && !neither.contains { $0.kind == .restricted })
        #expect(neither.allSatisfy { $0.kind == .prohibited })
    }
}
