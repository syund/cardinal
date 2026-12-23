// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation

/// A calendar date with no time zone, written "yyyy-MM-dd". A stamp earned in Richmond on the
/// 10th stays the 10th wherever the backup is read.
public struct CalendarDay: Hashable, Comparable, Codable, RawRepresentable, Sendable {
    public let rawValue: String

    public init?(rawValue: String) {
        let parts = rawValue.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
            let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
            (1...12).contains(m), (1...31).contains(d), y > 0
        else { return nil }
        self.rawValue = rawValue
    }

    /// The day `date` falls on in `timeZone`. Always Gregorian, whatever calendar the device
    /// shows, so the same day reads the same on every device.
    public init(_ date: Date, timeZone: TimeZone = .current) {
        let c = Self.calendar(timeZone).dateComponents([.year, .month, .day], from: date)
        self.rawValue = String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    /// The start of this day in `timeZone`.
    public func date(in timeZone: TimeZone = .current) -> Date? {
        let parts = rawValue.split(separator: "-").compactMap { Int($0) }
        return Self.calendar(timeZone).date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    private static func calendar(_ timeZone: TimeZone) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = timeZone
        return c
    }

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        guard let day = CalendarDay(rawValue: raw) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "bad date \(raw)"))
        }
        self = day
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(rawValue)
    }

    public static func < (a: CalendarDay, b: CalendarDay) -> Bool { a.rawValue < b.rawValue }
}

/// One airport or museum stamp. Removing a stamp keeps the record as a dated tombstone, so a
/// merge can tell "removed on purpose" from "never had it".
public struct Stamp: Codable, Equatable, Sendable {
    public var day: CalendarDay?
    public var updatedAt: Date
    public var removed: Bool

    public init(day: CalendarDay?, updatedAt: Date, removed: Bool = false) {
        self.day = day
        self.updatedAt = updatedAt
        self.removed = removed
    }
}

public enum StampKind: String, CaseIterable, Sendable {
    case airport, museum

    var stamps: WritableKeyPath<Pilot, [String: Stamp]> {
        switch self {
        case .airport: \.airports
        case .museum: \.museums
        }
    }
}

/// A count the pilot raises each time they attend (safety seminars, fly-ins).
public struct Counter: Codable, Equatable, Sendable {
    public var value: Int
    public var updatedAt: Date

    public init(value: Int = 0, updatedAt: Date = Date(timeIntervalSince1970: 0)) {
        self.value = value
        self.updatedAt = updatedAt
    }
}

public struct Pilot: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let createdAt: Date
    /// When `name` last changed.
    public var updatedAt: Date
    public var name: String
    public var airports: [String: Stamp]
    public var museums: [String: Stamp]
    public var seminar: Counter
    public var flyIn: Counter

    public init(id: String = Pilot.makeID(), name: String, at now: Date) {
        self.id = id
        self.name = name
        self.createdAt = now
        self.updatedAt = now
        self.airports = [:]
        self.museums = [:]
        self.seminar = Counter()
        self.flyIn = Counter()
    }

    public static func makeID() -> String { "p" + UUID().uuidString.prefix(8).lowercased() }

    public var airportCount: Int { airports.values.filter { !$0.removed }.count }
    public var museumCount: Int { museums.values.filter { !$0.removed }.count }
    public var isEmpty: Bool { airportCount == 0 && museumCount == 0 && seminar.value == 0 && flyIn.value == 0 }

    /// Whether both have the same name, stamps, dates and counts, whenever they were written.
    public func hasSameEntries(as other: Pilot) -> Bool {
        func stamps(_ p: Pilot, _ kind: StampKind) -> [String: CalendarDay?] {
            p[keyPath: kind.stamps].filter { !$0.value.removed }.mapValues(\.day)
        }
        return name == other.name && seminar.value == other.seminar.value && flyIn.value == other.flyIn.value
            && StampKind.allCases.allSatisfy { stamps(self, $0) == stamps(other, $0) }
    }

    /// Exactly as a fresh install made it: never renamed, stamped or counted. A reset or a removed
    /// stamp leaves timestamps behind, so a pilot someone has touched is never untouched again.
    public var isUntouched: Bool {
        name == Pilot.startingName && updatedAt == createdAt && airports.isEmpty && museums.isEmpty
            && seminar == Counter() && flyIn == Counter()
    }

    public func has(_ kind: StampKind, _ id: String) -> Bool {
        self[keyPath: kind.stamps][id].map { !$0.removed } ?? false
    }
    public func day(_ kind: StampKind, _ id: String) -> CalendarDay? {
        has(kind, id) ? self[keyPath: kind.stamps][id]?.day : nil
    }

    public mutating func rename(_ newName: String, at now: Date) {
        name = newName
        updatedAt = now
    }

    /// The name a pilot has on a fresh install, and after a reset.
    public static let startingName = "Me"

    /// Clears the name, every stamp and every count. Each stamp becomes a dated removal, so a
    /// merge with an older copy of this pilot cannot bring them back.
    public mutating func reset(at now: Date) {
        rename(Pilot.startingName, at: now)
        for kind in StampKind.allCases {
            for id in self[keyPath: kind.stamps].keys where has(kind, id) {
                setStamp(kind, id, stamped: false, at: now)
            }
        }
        setSeminar(0, at: now)
        setFlyIn(0, at: now)
    }

    public mutating func setStamp(_ kind: StampKind, _ id: String, stamped: Bool, day: CalendarDay? = nil, at now: Date)
    {
        self[keyPath: kind.stamps][id] = Stamp(day: stamped ? day : nil, updatedAt: now, removed: !stamped)
    }
    public mutating func setSeminar(_ n: Int, at now: Date) { seminar = Counter(value: max(0, n), updatedAt: now) }
    public mutating func setFlyIn(_ n: Int, at now: Date) { flyIn = Counter(value: max(0, n), updatedAt: now) }
}

public enum PlanMode: String, Codable, CaseIterable, Sendable { case home, tour }
public enum Coverage: String, Codable, CaseIterable, Sendable { case all, any }
public enum Target: String, Codable, CaseIterable, Sendable { case all, next }

/// The trip builder's controls. They travel with the logbook so every device opens the same plan.
public struct PlanOptions: Codable, Equatable, Sendable {
    public var mode: PlanMode = .tour
    public var coverage: Coverage = .all
    public var target: Target = .all
    public var museums = false
    public var tas: Double = 110
    public var groundMinutes: Double = 25
    public var budgetHours: Double = 5
    public var gph: Double = 9.5
    /// Plan around restricted areas, and around MOAs. Each stays where the pilot last left it.
    public var avoidRestricted = true
    public var avoidMOAs = true
    /// Cruising altitudes, feet MSL, for legs flown east and west. The planner reads `cruise`. With
    /// both blank (nil) every area counts as hit, at any altitude.
    public var eastAltitudeFeet: Double?
    public var westAltitudeFeet: Double?
    /// Pilots left out of the trip, sorted. Everyone else is planned for, so a pilot
    /// added or imported later joins the plan.
    public var sittingOut: [String] = []

    public init() {}

    /// `sittingOut`, the airspace switches and the altitudes are optional in the file.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mode = try c.decode(PlanMode.self, forKey: .mode)
        coverage = try c.decode(Coverage.self, forKey: .coverage)
        target = try c.decode(Target.self, forKey: .target)
        museums = try c.decode(Bool.self, forKey: .museums)
        tas = try c.decode(Double.self, forKey: .tas)
        groundMinutes = try c.decode(Double.self, forKey: .groundMinutes)
        budgetHours = try c.decode(Double.self, forKey: .budgetHours)
        gph = try c.decode(Double.self, forKey: .gph)
        avoidRestricted = try c.decodeIfPresent(Bool.self, forKey: .avoidRestricted) ?? true
        avoidMOAs = try c.decodeIfPresent(Bool.self, forKey: .avoidMOAs) ?? true
        eastAltitudeFeet = try c.decodeIfPresent(Double.self, forKey: .eastAltitudeFeet)
        westAltitudeFeet = try c.decodeIfPresent(Double.self, forKey: .westAltitudeFeet)
        sittingOut = try c.decodeIfPresent([String].self, forKey: .sittingOut) ?? []
    }

    /// These options with every number one a plan can be made with. A zero or a number that isn't
    /// one falls back to the starting value, except for fuel and altitude, where zero means none.
    public var usable: PlanOptions {
        func number(_ x: Double, _ range: ClosedRange<Double>, orElse start: Double) -> Double {
            x.isNaN || x == 0 ? start : min(max(x, range.lowerBound), range.upperBound)
        }
        let start = PlanOptions()
        var o = self
        o.tas = number(tas, 40...1_000, orElse: start.tas)
        o.gph = number(gph, 0...10_000, orElse: 0)
        o.groundMinutes = number(max(0, groundMinutes), 0...1_440, orElse: start.groundMinutes)
        o.budgetHours = number(budgetHours, 1...24, orElse: start.budgetHours)
        o.eastAltitudeFeet = eastAltitudeFeet.map { number($0, 0...60_000, orElse: 0) }
        o.westAltitudeFeet = westAltitudeFeet.map { number($0, 0...60_000, orElse: 0) }
        return o
    }
}

public struct Settings: Codable, Equatable, Sendable {
    public var home: String
    public var plan: PlanOptions
    /// The pilot's choice for each field in `Catalog.groundVisitChoiceIDs`. A missing field keeps
    /// the catalog's starting choice.
    public var groundVisits: [String: Bool]
    public var updatedAt: Date

    public init(
        home: String = "0V4", plan: PlanOptions = PlanOptions(), groundVisits: [String: Bool] = [:],
        updatedAt: Date = Date(timeIntervalSince1970: 0)
    ) {
        self.home = home
        self.plan = plan
        self.groundVisits = groundVisits
        self.updatedAt = updatedAt
    }

    /// `groundVisits` is optional in the file.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            home: try c.decode(String.self, forKey: .home),
            plan: try c.decode(PlanOptions.self, forKey: .plan),
            groundVisits: try c.decodeIfPresent([String: Bool].self, forKey: .groundVisits) ?? [:],
            updatedAt: try c.decode(Date.self, forKey: .updatedAt))
    }
}

public struct Logbook: Codable, Equatable, Sendable {
    public var pilots: [Pilot]
    public var settings: Settings

    public init(pilots: [Pilot] = [], settings: Settings = Settings()) {
        self.pilots = pilots
        self.settings = settings
    }

    /// A copy with only these pilots and the same settings. Importing the copy elsewhere never
    /// removes anyone.
    public func including(pilots ids: Set<String>) -> Logbook {
        Logbook(pilots: pilots.filter { ids.contains($0.id) }, settings: settings)
    }

    /// Whether a pilot other than `id` goes by this name.
    public func isNameTaken(_ name: String, except id: String? = nil) -> Bool {
        let key = name.nameKey
        return pilots.contains { $0.id != id && $0.name.nameKey == key }
    }

    /// The name, or the first of "Name 2", "Name 3"… that no pilot goes by.
    public func unusedName(_ name: String) -> String {
        let base = name.trimmed
        var candidate = base
        var n = 2
        while isNameTaken(candidate) {
            candidate = "\(base) \(n)"
            n += 1
        }
        return candidate
    }

    /// A fresh logbook with one pilot and no stamps.
    public static func firstRun(at now: Date) -> Logbook {
        Logbook(pilots: [Pilot(name: Pilot.startingName, at: now)])
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    /// Names that read the same to a person match: case, accents and outer spaces are ignored.
    var nameKey: String { trimmed.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current) }
}
