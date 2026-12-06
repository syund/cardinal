// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation

public enum Level: String, CaseIterable, Codable, Comparable, Sendable {
    case bronze, silver, gold

    public static let requiredMuseums = 4

    /// Airports needed, given the size of the catalog (Gold is all of them).
    public func requiredAirports(total: Int) -> Int {
        switch self {
        case .bronze: 25
        case .silver: 50
        case .gold: total
        }
    }

    public static func < (a: Level, b: Level) -> Bool {
        allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)!
    }
}

public struct LevelStatus: Equatable, Sendable {
    public let airports: Int
    public let totalAirports: Int
    public let museums: Int
    public let hasSeminar: Bool
    /// A designated fly-in, or a fifth museum standing in for it.
    public let hasFlyIn: Bool

    /// Museums, seminar and fly-in, which every level needs.
    public var extrasDone: Bool { museums >= Level.requiredMuseums && hasSeminar && hasFlyIn }

    public func reached(_ level: Level) -> Bool {
        airports >= level.requiredAirports(total: totalAirports) && extrasDone
    }

    public var level: Level? { Level.allCases.reversed().first(where: reached) }

    /// The next level to work toward, or nil at Gold.
    public var next: Level? { Level.allCases.first { !reached($0) } }
}

extension Pilot {
    public func status(in catalog: Catalog) -> LevelStatus {
        let museums = catalog.museums.filter { has(.museum, $0.id) }.count
        return LevelStatus(
            airports: catalog.airports.filter { has(.airport, $0.id) }.count,
            totalAirports: catalog.airports.count,
            museums: museums,
            hasSeminar: seminar.value > 0,
            hasFlyIn: flyIn.value > 0 || museums >= 5)
    }
}
