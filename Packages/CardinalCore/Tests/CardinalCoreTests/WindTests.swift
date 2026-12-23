// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation
import Testing

@testable import CardinalCore

/// Winds aloft: the wind triangle, a forecast read at a point, hour and altitude, and the request.
struct WindTests {
    // MARK: The wind triangle

    struct Triangle: CustomTestStringConvertible, Sendable {
        let from: Double
        let knots: Double
        let course: Double
        let groundSpeed: Double
        let headwind: Double
        var testDescription: String { "\(knots) kt from \(from) on course \(course)" }
    }

    static let triangles = [
        Triangle(from: 90, knots: 20, course: 90, groundSpeed: 80, headwind: 20),
        Triangle(from: 270, knots: 20, course: 90, groundSpeed: 120, headwind: -20),
        Triangle(from: 0, knots: 20, course: 90, groundSpeed: (10000.0 - 400).squareRoot(), headwind: 0),
        Triangle(from: 0, knots: 0, course: 123, groundSpeed: 100, headwind: 0),
    ]

    @Test(arguments: triangles)
    func groundSpeedFollowsTheWindTriangle(_ t: Triangle) {
        let w = Wind(fromDegrees: t.from, knots: t.knots)
        #expect(abs(w.groundSpeed(trueAirspeed: 100, course: t.course) - t.groundSpeed) < 1e-9)
        #expect(abs(w.headwind(course: t.course) - t.headwind) < 1e-9)
    }

    @Test func aGaleDoesNotStopTheAircraft() {
        let w = Wind(fromDegrees: 90, knots: 200)
        #expect(w.groundSpeed(trueAirspeed: 100, course: 90) == 25)
        #expect(Wind(fromDegrees: 0, knots: 150).groundSpeed(trueAirspeed: 100, course: 90) == 25)
    }

    // MARK: Reading a forecast

    private let first = Date(timeIntervalSince1970: 1_800_000_000)

    /// Two latitudes and two longitudes, three hours, and two pressure levels. A column's wind
    /// is `speed` knots from `from` degrees at the lower level, and 20 knots more at the upper.
    private func field(speeds: [Double] = [10, 10, 10, 10], from: Double = 270, hours: Int = 3) -> WindField {
        func column(_ speed: Double) -> WindField.Column {
            func level(_ hPa: Int, _ height: Double, _ extra: Double) -> WindField.Level {
                WindField.Level(
                    hPa: hPa, heightMeters: Array(repeating: height, count: hours),
                    speedKnots: Array(repeating: speed + extra, count: hours),
                    fromDegrees: Array(repeating: from, count: hours))
            }
            return WindField.Column(levels: [level(900, 1000, 0), level(800, 2000, 20)])
        }
        return WindField(
            fetchedAt: first, firstHour: first, hourCount: hours, latitudes: [37, 38], longitudes: [-78, -77],
            columns: speeds.map(column))
    }

    @Test func theWindAtAnAltitudeBetweenTwoLevelsIsBetweenThem() throws {
        let w = try #require(field().wind(lat: 37.5, lon: -77.5, altitudeFeet: 1500 / 0.3048, at: first))
        #expect(abs(w.knots - 20) < 1e-6)
        #expect(abs(w.fromDegrees - 270) < 1e-6)
    }

    @Test func belowTheLowestLevelTheLowestLevelAnswers() throws {
        let w = try #require(field().wind(lat: 37.5, lon: -77.5, altitudeFeet: 0, at: first))
        #expect(abs(w.knots - 10) < 1e-6)
    }

    @Test func theWindIsReadBetweenGridPoints() throws {
        let f = field(speeds: [0, 0, 40, 40])  // the north row is 40 kt stronger
        let south = try #require(f.wind(lat: 37, lon: -77.5, altitudeFeet: 0, at: first))
        let middle = try #require(f.wind(lat: 37.5, lon: -77.5, altitudeFeet: 0, at: first))
        let north = try #require(f.wind(lat: 38, lon: -77.5, altitudeFeet: 0, at: first))
        #expect(abs(south.knots) < 1e-6 && abs(north.knots - 40) < 1e-6)
        #expect(abs(middle.knots - 20) < 1e-6)
    }

    @Test func theWindIsReadBetweenHours() throws {
        var f = field()
        let levels = f.columns.map { c in
            WindField.Column(
                levels: c.levels.map {
                    WindField.Level(
                        hPa: $0.hPa, heightMeters: $0.heightMeters, speedKnots: [10, 30, 30],
                        fromDegrees: $0.fromDegrees)
                })
        }
        f = WindField(
            fetchedAt: first, firstHour: first, hourCount: 3, latitudes: f.latitudes, longitudes: f.longitudes,
            columns: levels)
        let half = try #require(f.wind(lat: 37, lon: -77, altitudeFeet: 0, at: first.addingTimeInterval(1800)))
        #expect(abs(half.knots - 20) < 1e-6)
    }

    @Test func opposingWindsBetweenPointsCancelAndTurnLikeVectors() throws {
        func column(_ from: Double) -> WindField.Column {
            WindField.Column(levels: [
                WindField.Level(hPa: 900, heightMeters: [1000], speedKnots: [20], fromDegrees: [from])
            ])
        }
        let f = WindField(
            fetchedAt: first, firstHour: first, hourCount: 1, latitudes: [37, 38], longitudes: [-78, -77],
            columns: [column(270), column(270), column(0), column(0)])
        let w = try #require(f.wind(lat: 37.5, lon: -77.5, altitudeFeet: 3000, at: first))
        // Half a westerly and half a northerly: a north-westerly, with the length of two vectors' mean.
        #expect(abs(w.fromDegrees - 315) < 1e-6)
        #expect(abs(w.knots - 20 * 2.0.squareRoot() / 2) < 1e-6)
    }

    @Test func noAnswerOutsideTheForecast() {
        let f = field()
        #expect(f.wind(lat: 37.5, lon: -77.5, altitudeFeet: 3000, at: first.addingTimeInterval(-60)) == nil)
        #expect(f.wind(lat: 37.5, lon: -77.5, altitudeFeet: 3000, at: first.addingTimeInterval(3 * 3600)) == nil)
        #expect(f.wind(lat: 45, lon: -77.5, altitudeFeet: 3000, at: first) == nil)
        #expect(f.wind(lat: 37.5, lon: -60, altitudeFeet: 3000, at: first) == nil)
        #expect(f.wind(lat: 37.5, lon: -77.5, altitudeFeet: 3000, at: first.addingTimeInterval(2 * 3600)) != nil)
    }

    // MARK: The request

    private let now = Date(timeIntervalSince1970: 1_800_000_000 + 1234)

    @Test func theLevelsAroundAnAltitudeBracketIt() {
        #expect(WindRequest.levels(forAltitudeFeet: 6000) == [900, 850, 800, 700])
        #expect(WindRequest.levels(forAltitudeFeet: 3000) == [950, 925, 900, 850])
        #expect(WindRequest.levels(forAltitudeFeet: 0) == [1000, 975])
        #expect(WindRequest.levels(forAltitudeFeet: 25_000) == [500, 400, 300, 250])
    }

    @Test func aTripOverVirginiaAsksForOneSmallGrid() throws {
        let r = try #require(
            WindRequest.make(
                minLat: 36.6, maxLat: 39.4, minLon: -83.5, maxLon: -75.3, cruise: CruiseAltitudes(bothWays: 6500),
                departure: now.addingTimeInterval(6 * 3600), now: now))
        #expect(r.latitudes == [36, 37, 38, 39, 40])
        #expect(r.longitudes == Array(stride(from: -84.0, through: -75.0, by: 1)))
        #expect(r.latitudes.count * r.longitudes.count <= WindRequest.maximumPoints)
        #expect(r.start == Date(timeIntervalSince1970: 1_800_000_000 + 3600 * 6))
    }

    @Test func aBiggerTripGetsACoarserGrid() throws {
        let r = try #require(
            WindRequest.make(
                minLat: 25, maxLat: 48, minLon: -124, maxLon: -70, cruise: CruiseAltitudes(bothWays: 6500),
                departure: now, now: now))
        #expect(r.latitudes.count * r.longitudes.count <= WindRequest.maximumPoints)
        #expect(r.latitudes.first! <= 25 && r.latitudes.last! >= 48)
    }

    @Test func noForecastPastThreeDays() {
        // The hour the forecast ends in has no wind after its first minute.
        let late = now.addingTimeInterval(Double(WindRequest.horizonHours) * 3600)
        #expect(
            WindRequest.make(
                minLat: 37, maxLat: 38, minLon: -78, maxLon: -77, cruise: CruiseAltitudes(bothWays: 3000),
                departure: late, now: now)
                == nil)
    }

    @Test func aPastDepartureAsksFromNow() throws {
        let r = try #require(
            WindRequest.make(
                minLat: 37, maxLat: 38, minLon: -78, maxLon: -77, cruise: CruiseAltitudes(bothWays: 3000),
                departure: now.addingTimeInterval(-86400), now: now))
        #expect(r.start == Date(timeIntervalSince1970: 1_800_000_000))
        #expect(r.hourCount == WindRequest.horizonHours + 1)
    }

    @Test func theAddressNamesOnlyPlacesLevelsAndHours() throws {
        let r = try #require(
            WindRequest.make(
                minLat: 37.2, maxLat: 37.8, minLon: -78.3, maxLon: -77.6, cruise: CruiseAltitudes(bothWays: 6000),
                departure: now.addingTimeInterval(7200), now: now))
        let url = r.url.absoluteString
        #expect(url.hasPrefix("https://api.open-meteo.com/v1/gfs?"))
        #expect(url.contains("latitude=37,37,37,38,38,38"))
        #expect(url.contains("wind_speed_850hPa"))
        #expect(url.contains("geopotential_height_700hPa"))
        #expect(url.contains("wind_speed_unit=kn"))
        #expect(url.contains("start_hour=2027-01-15T"))
    }

    @Test func aGridPastTheDateLineAsksForPlacesThatExist() throws {
        let r = try #require(
            WindRequest.make(
                minLat: 36.5, maxLat: 59, minLon: -176.6, maxLon: -75.4, cruise: CruiseAltitudes(bothWays: 6000),
                departure: now.addingTimeInterval(7200), now: now))
        #expect(r.longitudes.first == -184)
        let items = try #require(URLComponents(url: r.url, resolvingAgainstBaseURL: false)?.queryItems)
        let asked = try #require(items.first { $0.name == "longitude" }?.value).split(separator: ",")
        #expect(asked.count == r.latitudes.count * r.longitudes.count)
        #expect(asked.first == "176")
        #expect(asked.compactMap { Double($0) }.allSatisfy { (-180...180).contains($0) })
    }

    @Test func aSavedForecastAnswersARequestInsideIt() throws {
        let r = try #require(
            WindRequest.make(
                minLat: 37.2, maxLat: 37.8, minLon: -78.3, maxLon: -77.6, cruise: CruiseAltitudes(bothWays: 6000),
                departure: now.addingTimeInterval(7200), now: now))
        let level = { (hPa: Int) in
            WindField.Level(hPa: hPa, heightMeters: [1], speedKnots: [1], fromDegrees: [1])
        }
        func saved(levels: [Int], lats: [Double], start: Date, hours: Int) -> WindField {
            WindField(
                fetchedAt: now, firstHour: start, hourCount: hours, latitudes: lats, longitudes: r.longitudes,
                columns: Array(
                    repeating: WindField.Column(levels: levels.map(level)), count: lats.count * r.longitudes.count))
        }
        #expect(r.isCovered(by: saved(levels: r.levels, lats: r.latitudes, start: r.start, hours: r.hourCount)))
        #expect(!r.isCovered(by: saved(levels: [900], lats: r.latitudes, start: r.start, hours: r.hourCount)))
        #expect(!r.isCovered(by: saved(levels: r.levels, lats: [37], start: r.start, hours: r.hourCount)))
        #expect(!r.isCovered(by: saved(levels: r.levels, lats: r.latitudes, start: r.start, hours: 2)))
        let coarse = stride(from: r.latitudes[0] - 4, through: r.latitudes[0] + 4, by: 4).map { $0 }
        let rough = saved(levels: r.levels, lats: coarse, start: r.start, hours: r.hourCount)
        #expect(!r.isCovered(by: rough))
        #expect(r.isCovered(by: rough, allowingCoarser: true), "better than none when a new one can't be had")
        let short = saved(levels: r.levels, lats: r.latitudes, start: r.start, hours: r.hourCount - 2)
        #expect(!r.isCovered(by: short))
        #expect(r.isCovered(by: short, endSlack: 3 * 3600), "a request a little later asks for a little more")
        let ended = saved(levels: r.levels, lats: r.latitudes, start: r.start.addingTimeInterval(-7200), hours: 3)
        #expect(!r.isCovered(by: ended, endSlack: 72 * 3600), "a forecast that ends before the departure is no help")
        #expect(
            !r.isCovered(
                by: saved(
                    levels: r.levels, lats: r.latitudes, start: r.start.addingTimeInterval(3600), hours: r.hourCount)))
    }

    // MARK: The answer

    private func request() throws -> WindRequest {
        WindRequest(latitudes: [37], longitudes: [-78, -77], levels: [850], start: first, hourCount: 2)
    }

    private func answer(speed: String = "[20.5,22.0]") -> Data {
        func point(_ lon: Double) -> String {
            """
            {"latitude":37.0,"longitude":\(lon),"hourly":{"time":[\(Int(first.timeIntervalSince1970)),\(Int(first.timeIntervalSince1970) + 3600)],
            "wind_speed_850hPa":\(speed),"wind_direction_850hPa":[270,280],"geopotential_height_850hPa":[1400.0,1410.0]}}
            """
        }
        return Data("[\(point(-78)),\(point(-77))]".utf8)
    }

    @Test func theAnswerBecomesAForecast() throws {
        let f = try request().parse(answer(), fetchedAt: now)
        #expect(f.hourCount == 2 && f.firstHour == first && f.fetchedAt == now)
        let w = try #require(f.wind(lat: 37, lon: -78, altitudeFeet: 1400 / 0.3048, at: first))
        #expect(abs(w.knots - 20.5) < 1e-6 && abs(w.fromDegrees - 270) < 1e-6)
    }

    @Test func aHoleInTheAnswerDropsThatLevel() throws {
        let f = try request().parse(answer(speed: "[20.5,null]"), fetchedAt: now)
        #expect(f.columns.allSatisfy { $0.levels.isEmpty })
        #expect(f.wind(lat: 37, lon: -78, altitudeFeet: 4000, at: first) == nil)
    }

    @Test func aWrongAnswerIsRefused() throws {
        #expect(throws: WindRequest.ParseError.notAForecast) {
            try request().parse(Data(#"{"error":true,"reason":"nope"}"#.utf8), fetchedAt: now)
        }
        #expect(throws: WindRequest.ParseError.wrongPointCount) {
            try WindRequest(latitudes: [37], longitudes: [-78], levels: [850], start: first, hourCount: 2)
                .parse(answer(), fetchedAt: now)
        }
    }

    // MARK: In a plan

    private func plan(wind: WindContext?) throws -> PlanReport {
        var p = Pilot(id: "p0", name: "Riley", at: t0)
        for a in Catalog.standard.airports where a.id != "KJYO" { p.setStamp(.airport, a.id, stamped: true, at: t0) }
        var o = PlanOptions()
        o.mode = .home
        let planner = try #require(Planner(catalog: .standard, crew: [p], home: "KHEF", options: o, winds: wind))
        return planner.report()
    }

    /// A forecast that blows the same everywhere for a day.
    private func steady(from: Double, knots: Double, start: Date) -> WindContext {
        let column = WindField.Column(levels: [
            WindField.Level(
                hPa: 900, heightMeters: Array(repeating: 1000, count: 48),
                speedKnots: Array(repeating: knots, count: 48),
                fromDegrees: Array(repeating: from, count: 48))
        ])
        let field = WindField(
            fetchedAt: start, firstHour: start, hourCount: 48, latitudes: [37, 40], longitudes: [-79, -76],
            columns: Array(repeating: column, count: 4))
        return WindContext(
            field: field, departure: start.addingTimeInterval(3600), cruise: CruiseAltitudes(bothWays: 5000))
    }

    @Test func aHeadwindTakesLongerThanATailwindAndNothingElseChanges() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let none = try plan(wind: nil)
        // KJYO is north of KHEF: a wind from the north is a headwind on the way out and a tailwind home.
        let north = try plan(wind: steady(from: 0, knots: 30, start: start))
        let leg = try #require(north.days.first?.legs.first)
        let back = try #require(north.days.first?.legs.last)
        #expect(leg.nm == none.days[0].legs[0].nm)
        #expect(leg.minutes > none.days[0].legs[0].minutes)
        #expect(back.minutes < none.days[0].legs[1].minutes)
        #expect(try #require(leg.headwind) > 25)
        #expect(try #require(back.headwind) < -25)
        #expect(try #require(leg.groundSpeed) < 110)
        #expect(north.days[0].wind == .used(Wind(fromDegrees: 0, knots: 30)))
        #expect(north.windDays == 1 && north.unforecastDays == 0)
        #expect(none.days[0].wind == .notPlanned)
        #expect(none.days[0].legs[0].groundSpeed == nil)
    }

    @Test func aDayThePlanLeavesAfterTheForecastIsFlownWithNoWind() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var context = steady(from: 0, knots: 30, start: start)
        context = WindContext(
            field: context.field, departure: start.addingTimeInterval(80 * 3600),
            cruise: CruiseAltitudes(bothWays: 5000))
        let report = try plan(wind: context)
        #expect(report.days[0].wind == .beyondForecast)
        #expect(report.unforecastDays == 1 && report.windDays == 0)
        #expect(report.days[0].legs[0].minutes == (try plan(wind: nil)).days[0].legs[0].minutes)
    }

    /// A leg from Los Angeles crosses into another wind and takes most of a day.
    @Test func aLongLegReadsTheWindAllAlongIt() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        // West of 100° W the wind blows from the west, east of it from the east.
        func column(_ from: Double) -> WindField.Column {
            WindField.Column(levels: [
                WindField.Level(
                    hPa: 900, heightMeters: Array(repeating: 1000, count: 72),
                    speedKnots: Array(repeating: 40, count: 72), fromDegrees: Array(repeating: from, count: 72))
            ])
        }
        let lons = [-119.0, -101, -99, -76]
        let field = WindField(
            fetchedAt: start, firstHour: start, hourCount: 72, latitudes: [32, 41], longitudes: lons,
            columns: Array(repeating: lons.map { column($0 < -100 ? 270 : 90) }, count: 2).flatMap { $0 })
        func leg(hoursLeft: Double) throws -> Planner.Flight {
            let winds = WindContext(
                field: field, departure: start.addingTimeInterval((71 - hoursLeft) * 3600),
                cruise: CruiseAltitudes(bothWays: 5000))
            let planner = try #require(
                Planner(
                    catalog: .standard, crew: [Pilot(name: "Riley", at: t0)], home: "KLAX", options: PlanOptions(),
                    winds: winds))
            return planner.flight(planner.homeStop, Stop(planner.catalog.airports[0]), day: 0, elapsed: 0)
        }
        let whole = try leg(hoursLeft: 60)
        #expect(!whole.windMissing)
        #expect(abs(try #require(whole.headwind)) < 12, "a push for one half and a headwind for the other")
        let cut = try leg(hoursLeft: 5)
        #expect(cut.windMissing, "the forecast ends on the way")
        #expect(try #require(cut.headwind) < -5, "the part it covers has the push")
        #expect(cut.minutes < cut.leg.nm / 110 * 60)
    }

    @Test func aDayTheForecastEndsInSaysSo() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let whole = steady(from: 0, knots: 30, start: start)
        // The forecast's last hour is 47. The leg out is flown before it and the leg home after.
        let context = WindContext(
            field: whole.field, departure: start.addingTimeInterval(46.7 * 3600), cruise: whole.cruise)
        let report = try plan(wind: context)
        let day = try #require(report.days.first)
        #expect(day.wind == .partly(Wind(fromDegrees: 0, knots: 30)))
        #expect(day.legs.map { $0.headwind != nil } == [true, false], "the leg home has no wind to show")
        #expect(day.legs[1].minutes == (try plan(wind: nil)).days[0].legs[1].minutes)
    }
}
