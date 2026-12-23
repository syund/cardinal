// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import Foundation
import SwiftUI

/// The units this device reads and types: distance, speed, fuel and altitude. They start as the
/// FAA's for flight planning. They are not part of the logbook, so a backup never carries them and
/// two pilots on one logbook can each use their own.
@Observable
@MainActor
final class UnitSettings {
    private let defaults: UserDefaults

    var distance: DistanceUnit { didSet { defaults.set(distance.rawValue, forKey: "unitDistance") } }
    var speed: SpeedUnit { didSet { defaults.set(speed.rawValue, forKey: "unitSpeed") } }
    var fuel: FuelUnit { didSet { defaults.set(fuel.rawValue, forKey: "unitFuel") } }
    var altitude: AltitudeUnit { didSet { defaults.set(altitude.rawValue, forKey: "unitAltitude") } }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        distance = defaults.string(forKey: "unitDistance").flatMap(DistanceUnit.init) ?? .nauticalMiles
        speed = defaults.string(forKey: "unitSpeed").flatMap(SpeedUnit.init) ?? .knots
        fuel = defaults.string(forKey: "unitFuel").flatMap(FuelUnit.init) ?? .usGallons
        altitude = defaults.string(forKey: "unitAltitude").flatMap(AltitudeUnit.init) ?? .feet
    }

    /// Back to the FAA's units.
    func reset() {
        distance = .nauticalMiles
        speed = .knots
        fuel = .usGallons
        altitude = .feet
    }

    var isStandard: Bool {
        distance == .nauticalMiles && speed == .knots && fuel == .usGallons && altitude == .feet
    }

    // MARK: Writing a figure. The planner's figures are nm, kt, US gallons and feet; these convert.

    private static let space = "\u{00A0}"

    private func whole(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(0))) }
    private func tenths(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(0...1))) }

    /// "123 nm"
    func distance(nm: Double) -> String { whole(distance.from(nauticalMiles: nm)) + Self.space + distance.symbol }
    /// A ground distance the catalog keeps in statute miles, in the chosen unit.
    func distance(statuteMiles sm: Double) -> String { distance(nm: sm / Geo.statutePerNautical) }
    /// "110 kt"
    func speed(knots: Double) -> String { tenths(speed.from(knots: knots)) + Self.space + speed.symbol }
    /// "12 kt headwind" or "9 kt tailwind"; the wind's part along the leg.
    func headwind(knots: Double) -> String {
        let v = whole(abs(speed.from(knots: knots))) + Self.space + speed.symbol
        return knots >= 0 ? String(localized: "\(v) headwind") : String(localized: "\(v) tailwind")
    }
    /// "12.4 gal"
    func fuel(gallons: Double, digits: Int = 1) -> String {
        fuel.from(gallons: gallons).formatted(.number.precision(.fractionLength(digits))) + Self.space + fuel.symbol
    }
    /// "9.5 gph"
    func fuelRate(gph: Double) -> String { tenths(fuel.from(gallons: gph)) + Self.space + fuel.rateSymbol }
    /// "6,500 ft"
    /// "5,500 ft east, 6,500 ft west", or just the one when they are the same.
    func altitudes(_ cruise: CruiseAltitudes) -> String {
        let east = altitude(feet: cruise.east)
        let west = altitude(feet: cruise.west)
        return east == west ? east : String(localized: "\(east) east, \(west) west")
    }
    func altitude(feet: Double) -> String { whole(altitude.from(feet: feet)) + Self.space + altitude.symbol }
}

extension DistanceUnit {
    var title: String {
        switch self {
        case .nauticalMiles: String(localized: "Nautical miles")
        case .statuteMiles: String(localized: "Statute miles")
        case .kilometers: String(localized: "Kilometers")
        }
    }
}

extension SpeedUnit {
    var title: String {
        switch self {
        case .knots: String(localized: "Knots")
        case .milesPerHour: String(localized: "Miles per hour")
        case .kilometersPerHour: String(localized: "Kilometers per hour")
        }
    }
}

extension FuelUnit {
    var title: String {
        switch self {
        case .usGallons: String(localized: "US gallons")
        case .liters: String(localized: "Liters")
        }
    }
}

extension AltitudeUnit {
    var title: String {
        switch self {
        case .feet: String(localized: "Feet")
        case .meters: String(localized: "Meters")
        }
    }
}
