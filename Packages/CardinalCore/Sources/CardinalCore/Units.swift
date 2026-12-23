// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation

/// The units a pilot reads and types. The logbook, the backup and the planner keep nautical miles,
/// knots, US gallons and feet; these only convert at the screen's edge.
public enum DistanceUnit: String, CaseIterable, Codable, Sendable {
    case nauticalMiles, statuteMiles, kilometers

    public var symbol: String {
        switch self {
        case .nauticalMiles: "nm"
        case .statuteMiles: "sm"
        case .kilometers: "km"
        }
    }

    private var perNauticalMile: Double {
        switch self {
        case .nauticalMiles: 1
        case .statuteMiles: Geo.statutePerNautical
        case .kilometers: 1.852
        }
    }

    public func from(nauticalMiles nm: Double) -> Double { nm * perNauticalMile }
    public func nauticalMiles(from value: Double) -> Double { value / perNauticalMile }
}

public enum SpeedUnit: String, CaseIterable, Codable, Sendable {
    case knots, milesPerHour, kilometersPerHour

    public var symbol: String {
        switch self {
        case .knots: "kt"
        case .milesPerHour: "mph"
        case .kilometersPerHour: "km/h"
        }
    }

    private var perKnot: Double {
        switch self {
        case .knots: 1
        case .milesPerHour: Geo.statutePerNautical
        case .kilometersPerHour: 1.852
        }
    }

    public func from(knots: Double) -> Double { knots * perKnot }
    public func knots(from value: Double) -> Double { value / perKnot }
}

public enum FuelUnit: String, CaseIterable, Codable, Sendable {
    case usGallons, liters

    public var symbol: String {
        switch self {
        case .usGallons: "gal"
        case .liters: "L"
        }
    }

    /// The symbol for a burn rate: gallons an hour, litres an hour.
    public var rateSymbol: String {
        switch self {
        case .usGallons: "gph"
        case .liters: "L/h"
        }
    }

    private var perGallon: Double {
        switch self {
        case .usGallons: 1
        case .liters: 3.785411784
        }
    }

    public func from(gallons: Double) -> Double { gallons * perGallon }
    public func gallons(from value: Double) -> Double { value / perGallon }
}

public enum AltitudeUnit: String, CaseIterable, Codable, Sendable {
    case feet, meters

    public var symbol: String {
        switch self {
        case .feet: "ft"
        case .meters: "m"
        }
    }

    private var perFoot: Double {
        switch self {
        case .feet: 1
        case .meters: 0.3048
        }
    }

    public func from(feet: Double) -> Double { feet * perFoot }
    public func feet(from value: Double) -> Double { value / perFoot }
}

/// A pilot's four choices. The starting set is what the FAA uses for flight planning.
public struct UnitPreferences: Equatable, Codable, Sendable {
    public var distance: DistanceUnit = .nauticalMiles
    public var speed: SpeedUnit = .knots
    public var fuel: FuelUnit = .usGallons
    public var altitude: AltitudeUnit = .feet

    public init() {}
}
