// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation

/// Wind at one place and time: the direction it blows from, in degrees true, and its speed.
public struct Wind: Equatable, Sendable {
    public let fromDegrees: Double
    public let knots: Double

    public init(fromDegrees: Double, knots: Double) {
        self.fromDegrees = fromDegrees
        self.knots = knots
    }

    /// The part of the wind along a true course: positive against the aircraft (a headwind),
    /// negative with it (a tailwind).
    public func headwind(course: Double) -> Double {
        knots * cos((fromDegrees - course) * .pi / 180)
    }

    /// Ground speed on a true course at this true airspeed. The wind triangle, with the aircraft
    /// crabbing to hold the course. Never below a quarter of the airspeed, so a gale does not
    /// divide the leg by zero.
    public func groundSpeed(trueAirspeed tas: Double, course: Double) -> Double {
        let angle = (fromDegrees - course) * .pi / 180
        let cross = knots * sin(angle)
        if abs(cross) >= tas { return tas * 0.25 }
        return max(tas * 0.25, (tas * tas - cross * cross).squareRoot() - knots * cos(angle))
    }
}

/// A forecast of wind over a grid of points and a run of hours, at the pressure levels around one
/// cruising altitude. It comes from NOAA's GFS model through Open-Meteo (`WindRequest`), is kept
/// on the device, and answers for any point, hour and altitude inside it.
public struct WindField: Codable, Equatable, Sendable {
    public struct Level: Codable, Equatable, Sendable {
        public let hPa: Int
        /// Per hour: metres above sea level, knots, and degrees the wind blows from.
        public let heightMeters: [Double]
        public let speedKnots: [Double]
        public let fromDegrees: [Double]
    }

    public struct Column: Codable, Equatable, Sendable {
        public let levels: [Level]
    }

    public let fetchedAt: Date
    public let firstHour: Date
    public let hourCount: Int
    public let latitudes: [Double]
    public let longitudes: [Double]
    /// Row by row, a latitude at a time. A point the model had no answer for has no levels.
    public let columns: [Column]

    public init(
        fetchedAt: Date, firstHour: Date, hourCount: Int, latitudes: [Double], longitudes: [Double],
        columns: [Column]
    ) {
        self.fetchedAt = fetchedAt
        self.firstHour = firstHour
        self.hourCount = hourCount
        self.latitudes = latitudes
        self.longitudes = longitudes
        self.columns = columns
    }

    public var lastHour: Date { firstHour.addingTimeInterval(Double(max(0, hourCount - 1)) * 3600) }

    /// The wind at a place, altitude and time, or nil when the forecast does not reach there.
    public func wind(lat: Double, lon: Double, altitudeFeet: Double, at time: Date) -> Wind? {
        let t = time.timeIntervalSince(firstHour) / 3600
        if t < 0 || t > Double(hourCount - 1) + 1e-9 { return nil }
        guard let (la, fa) = Self.cell(latitudes, lat), let (lo, fo) = Self.cell(longitudes, lon) else { return nil }
        let h0 = min(Int(t), hourCount - 1)
        let h1 = min(h0 + 1, hourCount - 1)
        let ft = t - Double(h0)
        let meters = altitudeFeet * 0.3048
        var u = 0.0
        var v = 0.0
        var weight = 0.0
        for (i, wi) in [(la, 1 - fa), (la + 1, fa)] {
            for (j, wj) in [(lo, 1 - fo), (lo + 1, fo)] {
                let w = wi * wj
                guard w > 0, i < latitudes.count, j < longitudes.count else { continue }
                let column = columns[i * longitudes.count + j]
                guard let a = Self.vector(column, hour: h0, meters: meters),
                    let b = Self.vector(column, hour: h1, meters: meters)
                else { continue }
                u += w * (a.u + (b.u - a.u) * ft)
                v += w * (a.v + (b.v - a.v) * ft)
                weight += w
            }
        }
        if weight <= 0 { return nil }
        u /= weight
        v /= weight
        let knots = (u * u + v * v).squareRoot()
        let from = (atan2(-u, -v) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
        return Wind(fromDegrees: from, knots: knots)
    }

    /// The grid cell holding `x`: the lower index and how far along the cell `x` is. A place just
    /// outside the grid takes the nearest edge.
    private static func cell(_ axis: [Double], _ x: Double) -> (Int, Double)? {
        guard let first = axis.first, let last = axis.last else { return nil }
        if axis.count == 1 { return abs(x - first) < 1 ? (0, 0) : nil }
        let step = axis[1] - axis[0]
        if x < first - step || x > last + step { return nil }
        if x <= first { return (0, 0) }
        if x >= last { return (axis.count - 2, 1) }
        var i = 0
        while i + 2 < axis.count && axis[i + 1] <= x { i += 1 }
        return (i, (x - axis[i]) / (axis[i + 1] - axis[i]))
    }

    /// The wind vector (east and north components of where it blows to) at one column, hour and height.
    private static func vector(_ column: Column, hour: Int, meters: Double) -> (u: Double, v: Double)? {
        let profile = column.levels.filter { hour < $0.heightMeters.count }.map {
            level -> (h: Double, u: Double, v: Double) in
            let s = level.speedKnots[hour]
            let a = level.fromDegrees[hour] * .pi / 180
            return (level.heightMeters[hour], -s * sin(a), -s * cos(a))
        }.sorted { $0.h < $1.h }
        guard let lowest = profile.first, let highest = profile.last else { return nil }
        if meters <= lowest.h { return (lowest.u, lowest.v) }
        if meters >= highest.h { return (highest.u, highest.v) }
        for k in 1..<profile.count where meters <= profile[k].h {
            let a = profile[k - 1]
            let b = profile[k]
            let f = (meters - a.h) / max(1e-9, b.h - a.h)
            return (a.u + (b.u - a.u) * f, a.v + (b.v - a.v) * f)
        }
        return (highest.u, highest.v)
    }
}

/// Wind for a plan: the forecast, the day the pilot leaves, and the cruising altitudes it is read at.
public struct WindContext: Sendable {
    public let field: WindField
    public let departure: Date
    public let cruise: CruiseAltitudes

    public init(field: WindField, departure: Date, cruise: CruiseAltitudes) {
        self.field = field
        self.departure = departure
        self.cruise = cruise
    }
}

/// What to ask Open-Meteo for: a grid of points over the trip, the pressure levels around the
/// cruising altitudes, and the hours from the departure on. One request covers every leg, every day
/// and any altitude near the one asked for, so changing a setting reads the saved answer.
public struct WindRequest: Equatable, Sendable {
    public let latitudes: [Double]
    public let longitudes: [Double]
    public let levels: [Int]
    public let start: Date
    public let hourCount: Int

    /// The forecast is read this far ahead of now. Past it, wind is not planned.
    public static let horizonHours = 72
    /// The most grid points one request asks for.
    static let maximumPoints = 80
    static let endpoint = "https://api.open-meteo.com/v1/gfs"

    /// Pressure levels with their height in a standard atmosphere, in metres.
    public static let standardLevels: [(hPa: Int, meters: Double)] = [
        (1000, 111), (975, 323), (950, 540), (925, 762), (900, 988), (850, 1457), (800, 1949), (700, 3012),
        (600, 4206), (500, 5574), (400, 7185), (300, 9164), (250, 10363),
    ]

    /// The two levels under the altitude and the two over it, which bracket it even when the real
    /// atmosphere is warmer or colder than the standard one.
    public static func levels(forAltitudeFeet feet: Double) -> [Int] {
        let m = feet * 0.3048
        let below = standardLevels.filter { $0.meters <= m }.suffix(2)
        let above = standardLevels.filter { $0.meters > m }.prefix(2)
        return (below + above).map(\.hPa)
    }

    /// Nil when the departure is past the forecast.
    public static func make(
        minLat: Double, maxLat: Double, minLon: Double, maxLon: Double, cruise: CruiseAltitudes, departure: Date,
        now: Date
    ) -> WindRequest? {
        let hour = 3600.0
        let nowHour = floor(now.timeIntervalSince1970 / hour) * hour
        let limit = nowHour + Double(horizonHours) * hour
        let begin = max(nowHour, floor(departure.timeIntervalSince1970 / hour) * hour)
        if begin >= limit { return nil }
        var step = 1.0
        var lats: [Double] = []
        var lons: [Double] = []
        for s in [1.0, 2.0, 4.0, 8.0] {
            step = s
            lats = axis(minLat, maxLat, step)
            lons = axis(minLon, maxLon, step)
            if lats.count * lons.count <= maximumPoints { break }
        }
        // Both altitudes' levels, each once and lowest first.
        let wanted = Set(levels(forAltitudeFeet: cruise.east) + levels(forAltitudeFeet: cruise.west))
        return WindRequest(
            latitudes: lats, longitudes: lons, levels: standardLevels.map(\.hPa).filter(wanted.contains),
            start: Date(timeIntervalSince1970: begin), hourCount: Int((limit - begin) / hour) + 1)
    }

    /// Grid lines on whole multiples of `step`, from just under `lo` to just over `hi`, so the same
    /// trip always asks for the same grid.
    private static func axis(_ lo: Double, _ hi: Double, _ step: Double) -> [Double] {
        let first = floor(lo / step) * step
        let last = ceil(hi / step) * step
        var out: [Double] = []
        var x = first
        while x <= last + 1e-9 {
            out.append(x)
            x += step
        }
        return out.count > 1 ? out : out + [first + step]
    }

    public var end: Date { start.addingTimeInterval(Double(hourCount - 1) * 3600) }

    /// Whether a saved forecast already answers this request. A request made later asks for hours a
    /// little further out; `endSlack` is how far short of those a saved forecast may fall. It always
    /// reaches past the departure. One saved for a longer trip can be on a coarser grid, which counts
    /// only with `allowingCoarser`.
    public func isCovered(by field: WindField, endSlack: TimeInterval = 0, allowingCoarser: Bool = false) -> Bool {
        guard let latLo = field.latitudes.first, let latHi = field.latitudes.last,
            let lonLo = field.longitudes.first, let lonHi = field.longitudes.last,
            let myLatLo = latitudes.first, let myLatHi = latitudes.last,
            let myLonLo = longitudes.first, let myLonHi = longitudes.last
        else { return false }
        guard field.latitudes.count > 1, field.longitudes.count > 1, latitudes.count > 1, longitudes.count > 1
        else { return false }
        let isCoarser =
            field.latitudes[1] - latLo > latitudes[1] - myLatLo + 1e-9
            || field.longitudes[1] - lonLo > longitudes[1] - myLonLo + 1e-9
        if isCoarser && !allowingCoarser { return false }
        let have = Set(field.columns.first?.levels.map(\.hPa) ?? [])
        return latLo <= myLatLo && latHi >= myLatHi && lonLo <= myLonLo && lonHi >= myLonHi
            && field.firstHour <= start && field.lastHour > start
            && field.lastHour >= end.addingTimeInterval(-endSlack)
            && Set(levels).isSubset(of: have)
    }

    public var url: URL {
        var points: [(Double, Double)] = []
        // The grid for a home field in the far west of Alaska starts past the date line.
        for la in latitudes { for lo in longitudes { points.append((la, lo < -180 ? lo + 360 : lo)) } }
        func number(_ x: Double) -> String { String(format: "%g", x) }
        let variables = levels.flatMap {
            ["wind_speed_\($0)hPa", "wind_direction_\($0)hPa", "geopotential_height_\($0)hPa"]
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "GMT")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm"
        var c = URLComponents(string: Self.endpoint)!
        c.queryItems = [
            URLQueryItem(name: "latitude", value: points.map { number($0.0) }.joined(separator: ",")),
            URLQueryItem(name: "longitude", value: points.map { number($0.1) }.joined(separator: ",")),
            URLQueryItem(name: "hourly", value: variables.joined(separator: ",")),
            URLQueryItem(name: "models", value: "gfs_global"),
            URLQueryItem(name: "wind_speed_unit", value: "kn"),
            URLQueryItem(name: "timeformat", value: "unixtime"),
            URLQueryItem(name: "timezone", value: "GMT"),
            URLQueryItem(name: "start_hour", value: f.string(from: start)),
            URLQueryItem(name: "end_hour", value: f.string(from: end)),
        ]
        return c.url!
    }

    public enum ParseError: Error, Equatable { case notAForecast, wrongPointCount, noHours }

    /// Reads Open-Meteo's answer: one object per point, in the order they were asked for (one
    /// point comes back as a bare object).
    public func parse(_ data: Data, fetchedAt: Date) throws -> WindField {
        guard let json = try? JSONSerialization.jsonObject(with: data) else { throw ParseError.notAForecast }
        let objects: [[String: Any]]
        if let list = json as? [[String: Any]] {
            objects = list
        } else if let one = json as? [String: Any], one["hourly"] != nil {
            objects = [one]
        } else {
            throw ParseError.notAForecast
        }
        if objects.count != latitudes.count * longitudes.count { throw ParseError.wrongPointCount }
        var firstHour: Double?
        var hours = 0
        var columns: [WindField.Column] = []
        for o in objects {
            guard let hourly = o["hourly"] as? [String: Any], let times = hourly["time"] as? [Double], !times.isEmpty
            else {
                throw ParseError.noHours
            }
            if firstHour == nil {
                firstHour = times[0]
                hours = times.count
            } else if times[0] != firstHour || times.count != hours {
                throw ParseError.noHours
            }
            func series(_ key: String) -> [Double]? {
                guard let raw = hourly[key] as? [Any], raw.count == times.count else { return nil }
                let numbers = raw.compactMap { $0 as? Double }
                return numbers.count == raw.count ? numbers : nil
            }
            var levels: [WindField.Level] = []
            for hPa in self.levels {
                if let s = series("wind_speed_\(hPa)hPa"), let d = series("wind_direction_\(hPa)hPa"),
                    let h = series("geopotential_height_\(hPa)hPa")
                {
                    levels.append(WindField.Level(hPa: hPa, heightMeters: h, speedKnots: s, fromDegrees: d))
                }
            }
            columns.append(WindField.Column(levels: levels))
        }
        guard let firstHour else { throw ParseError.noHours }
        return WindField(
            fetchedAt: fetchedAt, firstHour: Date(timeIntervalSince1970: firstHour), hourCount: hours,
            latitudes: latitudes, longitudes: longitudes, columns: columns)
    }
}
