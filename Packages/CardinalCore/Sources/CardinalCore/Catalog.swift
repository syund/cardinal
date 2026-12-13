// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation

public struct Region: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String
}

public struct Airport: Codable, Hashable, Identifiable, Located, Sendable {
    public let id: String
    public let name: String
    public let region: String
    public let lat: Double
    public let lon: Double
    /// Starting choice: the stamp is collected on the ground, not on a leg. Inside the DC Flight
    /// Restricted Zone, so National starts this way. See `Catalog.groundVisits(overrides:)`.
    public let groundVisit: Bool
}

/// A field a museum is flown to directly. It need not be on the passport.
public struct MuseumField: Codable, Hashable, Located, Sendable {
    public let id: String
    public let name: String
    public let lat: Double
    public let lon: Double
    public let stamps: Bool
    public let note: String?
}

public struct Museum: Codable, Hashable, Identifiable, Located, Sendable {
    public let id: String
    public let code: String
    public let name: String
    public let city: String
    public let lat: Double
    public let lon: Double
    public let note: String?
    public let field: MuseumField?
}

public struct Catalog: Codable, Sendable {
    /// Past this many statute miles from any field you can fly into, a museum stamp is a drive.
    public let museumNearSm: Double
    public let regions: [Region]
    public let airports: [Airport]
    public let museums: [Museum]
    /// Every airport, ordered by identifier.
    public let airportsAToZ: [Airport]

    /// Fields near the DC Flight Restricted Zone that the pilot may count as a ground visit or fly
    /// into. `Airport.groundVisit` is only the starting choice.
    public static let groundVisitChoiceIDs: [String] = ["KIAD", "KDCA"]

    public var groundVisitChoices: [Airport] { Self.groundVisitChoiceIDs.compactMap(airport) }

    /// The fields reached on the ground: each field's starting choice, changed by the pilot's overrides.
    public func groundVisits(overrides: [String: Bool] = [:]) -> Set<String> {
        Set(
            airports.filter { a in
                Self.groundVisitChoiceIDs.contains(a.id) ? overrides[a.id] ?? a.groundVisit : a.groundVisit
            }.map(\.id))
    }

    public func airport(_ id: String) -> Airport? { airportsByID[id] }
    public func museum(_ id: String) -> Museum? { museumsByID[id] }
    public func region(_ id: String) -> Region? { regions.first { $0.id == id } }

    private let airportsByID: [String: Airport]
    private let museumsByID: [String: Museum]

    enum CodingKeys: String, CodingKey { case museumNearSm, regions, airports, museums }

    public init(museumNearSm: Double, regions: [Region], airports: [Airport], museums: [Museum]) {
        self.museumNearSm = museumNearSm
        self.regions = regions
        self.airports = airports
        self.museums = museums
        airportsAToZ = airports.sorted { $0.id < $1.id }
        airportsByID = Dictionary(uniqueKeysWithValues: airports.map { ($0.id, $0) })
        museumsByID = Dictionary(uniqueKeysWithValues: museums.map { ($0.id, $0) })
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            museumNearSm: try c.decode(Double.self, forKey: .museumNearSm),
            regions: try c.decode([Region].self, forKey: .regions),
            airports: try c.decode([Airport].self, forKey: .airports),
            museums: try c.decode([Museum].self, forKey: .museums))
    }

    /// The catalog bundled with the package. Cardinal owns this file; nothing refreshes it.
    public static let standard: Catalog = {
        guard let url = Bundle.module.url(forResource: "catalog", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let catalog = try? JSONDecoder().decode(Catalog.self, from: data)
        else { fatalError("catalog.json is missing or damaged") }
        return catalog
    }()
}
