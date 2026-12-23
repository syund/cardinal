// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation

/// A public-use US airport a pilot can start from. Only the 66 catalog fields earn stamps; any
/// other field is a home and nothing more.
public struct HomeField: Hashable, Identifiable, Located, Sendable {
    public let id: String
    public let name: String
    public let city: String
    public let state: String
    public let lat: Double
    public let lon: Double

    /// The field as the planner's home, a field that earns nothing.
    var airport: Airport {
        Airport(id: id, name: name, region: "", lat: lat, lon: lon, groundVisit: false)
    }
}

/// Every public-use airport and seaplane base in the FAA's data (`homes.json`), which the app
/// bundles and never refreshes.
public struct HomeFields: Sendable {
    public let fields: [HomeField]
    private let byID: [String: HomeField]

    public init(fields: [HomeField]) {
        self.fields = fields
        byID = Dictionary(fields.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    public func field(_ id: String) -> HomeField? { byID[id] }

    /// Fields that match what the pilot typed, best first: an identifier, then a name or city.
    /// "CGS" and "kcgs" find College Park; "college" does too.
    public func search(_ query: String) -> [HomeField] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return [] }
        var exact: [HomeField] = []
        var prefix: [HomeField] = []
        var words: [HomeField] = []
        for f in fields {
            let id = f.id.lowercased()
            let bare = id.count == 4 && id.hasPrefix("k") ? String(id.dropFirst()) : id
            if id == q || bare == q {
                exact.append(f)
            } else if id.hasPrefix(q) || bare.hasPrefix(q) || f.name.lowercased().hasPrefix(q)
                || f.city.lowercased().hasPrefix(q)
            {
                prefix.append(f)
            } else if f.name.lowercased().contains(q) || f.city.lowercased().contains(q) {
                words.append(f)
            }
        }
        return exact + prefix + words
    }

    public static let standard: HomeFields = {
        guard let url = Bundle.module.url(forResource: "homes", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let file = try? JSONDecoder().decode(File.self, from: data)
        else { fatalError("homes.json is missing or damaged") }
        return HomeFields(fields: file.fields)
    }()

    private struct File: Decodable {
        let fields: [HomeField]

        enum CodingKeys: String, CodingKey { case fields }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            var rows = try c.nestedUnkeyedContainer(forKey: .fields)
            var out: [HomeField] = []
            while !rows.isAtEnd {
                var r = try rows.nestedUnkeyedContainer()
                out.append(
                    HomeField(
                        id: try r.decode(String.self), name: try r.decode(String.self),
                        city: try r.decode(String.self), state: try r.decode(String.self),
                        lat: try r.decode(Double.self), lon: try r.decode(Double.self)))
            }
            fields = out
        }
    }
}

extension Catalog {
    /// The home field: a catalog field, or any other public-use field in the FAA's data.
    public func homeField(_ id: String) -> Airport? {
        airport(id) ?? HomeFields.standard.field(id)?.airport
    }
}
