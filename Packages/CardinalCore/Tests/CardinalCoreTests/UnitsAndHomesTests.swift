// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation
import Testing

@testable import CardinalCore

/// The units a pilot chooses, the home fields they choose from, and the plan settings that carry
/// the airspace switches.
struct UnitsAndHomesTests {
    @Test func theStartingUnitsAreTheFAAsForFlightPlanning() {
        let u = UnitPreferences()
        #expect(u.distance == .nauticalMiles && u.speed == .knots && u.fuel == .usGallons && u.altitude == .feet)
    }

    @Test(arguments: DistanceUnit.allCases) func distanceConvertsBothWays(_ unit: DistanceUnit) {
        #expect(abs(unit.nauticalMiles(from: unit.from(nauticalMiles: 123.4)) - 123.4) < 1e-9)
    }

    @Test(arguments: SpeedUnit.allCases) func speedConvertsBothWays(_ unit: SpeedUnit) {
        #expect(abs(unit.knots(from: unit.from(knots: 110)) - 110) < 1e-9)
    }

    @Test(arguments: FuelUnit.allCases) func fuelConvertsBothWays(_ unit: FuelUnit) {
        #expect(abs(unit.gallons(from: unit.from(gallons: 9.5)) - 9.5) < 1e-9)
    }

    @Test(arguments: AltitudeUnit.allCases) func altitudeConvertsBothWays(_ unit: AltitudeUnit) {
        #expect(abs(unit.feet(from: unit.from(feet: 6500)) - 6500) < 1e-9)
    }

    @Test func familiarFiguresComeOut() {
        #expect(abs(DistanceUnit.kilometers.from(nauticalMiles: 100) - 185.2) < 1e-9)
        #expect(abs(DistanceUnit.statuteMiles.from(nauticalMiles: 100) - 115.078) < 1e-9)
        #expect(abs(SpeedUnit.kilometersPerHour.from(knots: 100) - 185.2) < 1e-9)
        #expect(abs(FuelUnit.liters.from(gallons: 10) - 37.85411784) < 1e-9)
        #expect(abs(AltitudeUnit.meters.from(feet: 1000) - 304.8) < 1e-9)
        #expect(FuelUnit.usGallons.rateSymbol == "gph" && FuelUnit.liters.rateSymbol == "L/h")
    }

    // MARK: Home fields

    @Test func everyCatalogFieldIsAHomeField() {
        for a in Catalog.standard.airports { #expect(HomeFields.standard.field(a.id) != nil, "\(a.id)") }
    }

    @Test func anyPublicUseAirportCanBeHome() {
        let home = HomeFields.standard
        #expect(home.fields.count > 4000)
        #expect(home.field("KCGS")?.name == "College Park")
        #expect(Catalog.standard.homeField("KORD")?.id == "KORD")
        #expect(Catalog.standard.homeField("KJYO")?.region == Catalog.standard.airport("KJYO")?.region)
    }

    @Test func washingtonExecutiveHydeFieldIsClosedAndNotListed() {
        #expect(Catalog.standard.homeField("W32") == nil)
    }

    @Test func searchFindsByIdentifierNameAndCity() {
        let home = HomeFields.standard
        #expect(home.search("cgs").first?.id == "KCGS")
        #expect(home.search("KCGS").first?.id == "KCGS")
        #expect(home.search("college park").first?.id == "KCGS")
        #expect(home.search("leesburg").contains { $0.id == "KJYO" })
        #expect(home.search("   ").isEmpty)
        #expect(home.search("e").count > 1_000, "every match, so the list can say how many there are")
    }

    @Test func aBackupFromAnyHomeFieldIsValid() throws {
        var book = Logbook(pilots: [Pilot(id: "p1", name: "Riley", at: t0)])
        book.settings.home = "KCGS"
        let data = try ArchiveCodec.encode(Archive(logbook: book, exportedAt: t0))
        #expect(try ArchiveCodec.decode(data).logbook.settings.home == "KCGS")
        book.settings.home = "ZZZZ"
        let bad = try ArchiveCodec.encode(Archive(logbook: book, exportedAt: t0))
        #expect(throws: ArchiveError.invalid("unknown home field")) { try ArchiveCodec.decode(bad) }
    }

    // MARK: Settings

    @Test func aPlanSavedBeforeTheAirspaceSwitchesHasBothOn() throws {
        let old = """
            {"mode":"tour","coverage":"all","target":"all","museums":false,"tas":110,"groundMinutes":25,
            "budgetHours":5,"gph":9.5}
            """
        let o = try JSONDecoder().decode(PlanOptions.self, from: Data(old.utf8))
        #expect(o.avoidRestricted && o.avoidMOAs && o.cruise == nil)
        #expect(PlanOptions().avoidRestricted && PlanOptions().avoidMOAs)
    }

    @Test func theSwitchesAndAltitudeSurviveTheFile() throws {
        var o = PlanOptions()
        o.avoidMOAs = false
        o.eastAltitudeFeet = 5500
        o.westAltitudeFeet = 6500
        let back = try JSONDecoder().decode(PlanOptions.self, from: JSONEncoder().encode(o))
        #expect(back == o)
        let blank = try JSONEncoder().encode(PlanOptions())
        #expect(
            !String(decoding: blank, as: UTF8.self).contains("AltitudeFeet"), "a blank altitude is left out of the file"
        )
    }

    @Test func fieldNamesAndCitiesAreCapitalizedAsWritten() throws {
        let fields = HomeFields.standard.fields
        let named = Dictionary(uniqueKeysWithValues: fields.map { ($0.id, $0) })
        #expect(named["KHGR"]?.name == "Hagerstown Rgnl/Richard A Henson Fld")
        #expect(named["KDFW"]?.name == "Dallas-Fort Worth Intl")
        #expect(named["KORD"]?.name == "Chicago O'Hare Intl")
        #expect(named["KSTP"]?.city == "St Paul")
        #expect(named["KTKI"]?.name == "McKinney Ntl")
        let broken = try Regex("[/(-](?!and-)[a-z]")
        #expect(fields.filter { $0.name.contains(broken) || $0.city.contains(broken) }.map(\.name) == [])
        #expect(fields.filter { $0.city.count > 3 && $0.city == $0.city.uppercased() }.map(\.city) == [])
    }
}
