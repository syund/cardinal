// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import Foundation
import Testing

@testable import Cardinal

@MainActor
struct UnitSettingsTests {
    private let scratch = Scratch()
    private let nbsp = "\u{00A0}"

    @Test func theStartingUnitsAreTheFAAsForFlightPlanning() {
        let u = UnitSettings(defaults: scratch.defaults())
        #expect(u.isStandard)
        #expect(u.distance(nm: 123.4) == "123\(nbsp)nm")
        #expect(u.speed(knots: 110) == "110\(nbsp)kt")
        #expect(u.fuel(gallons: 12.34) == "12.3\(nbsp)gal")
        #expect(u.fuelRate(gph: 9.5) == "9.5\(nbsp)gph")
        #expect(u.altitude(feet: 6500) == "6,500\(nbsp)ft" || u.altitude(feet: 6500) == "6500\(nbsp)ft")
    }

    @Test func eachChoiceIsKeptOnTheDevice() {
        let d = scratch.defaults()
        let u = UnitSettings(defaults: d)
        u.distance = .kilometers
        u.speed = .milesPerHour
        u.fuel = .liters
        u.altitude = .meters
        let again = UnitSettings(defaults: d)
        #expect(again.distance == .kilometers && again.speed == .milesPerHour)
        #expect(again.fuel == .liters && again.altitude == .meters)
        #expect(!again.isStandard)
        again.reset()
        #expect(again.isStandard && UnitSettings(defaults: d).isStandard)
    }

    @Test func figuresAreConvertedForDisplay() {
        let u = UnitSettings(defaults: scratch.defaults())
        u.distance = .kilometers
        u.speed = .kilometersPerHour
        u.fuel = .liters
        #expect(u.distance(nm: 100) == "185\(nbsp)km")
        #expect(u.speed(knots: 100) == "185.2\(nbsp)km/h")
        #expect(u.fuel(gallons: 10) == "37.9\(nbsp)L")
        #expect(u.fuelRate(gph: 10) == "37.9\(nbsp)L/h")
        u.distance = .statuteMiles
        #expect(u.distance(nm: 100) == "115\(nbsp)sm")
        #expect(u.distance(statuteMiles: 20) == "20\(nbsp)sm")
    }

    @Test func aWindIsAHeadwindOrATailwind() {
        let u = UnitSettings(defaults: scratch.defaults())
        #expect(u.headwind(knots: 12) == "12\(nbsp)kt headwind")
        #expect(u.headwind(knots: -9) == "9\(nbsp)kt tailwind")
    }
}
