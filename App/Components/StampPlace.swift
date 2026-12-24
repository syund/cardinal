// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import MapKit

/// Something on the passport a pilot stamps: an airport or a museum.
enum StampPlace: Identifiable, Hashable {
    case airport(Airport)
    case museum(Museum)

    /// Unique across both kinds.
    var id: String {
        switch self {
        case .airport(let airport): airport.id
        case .museum(let museum): museum.id
        }
    }
    var kind: StampKind {
        switch self {
        case .airport: .airport
        case .museum: .museum
        }
    }
    /// The symbol on its map pin. Nil draws a plain dot.
    var pinSymbol: String? {
        switch self {
        case .airport: nil
        case .museum: Museum.pinSymbol
        }
    }
    /// The pin's label and the stamp sheet's title.
    var title: String {
        switch self {
        case .airport(let airport): airport.id
        case .museum(let museum): museum.name
        }
    }
    var subtitle: String {
        switch self {
        case .airport(let airport): airport.name
        case .museum(let museum): museum.city
        }
    }
    var pinCoordinate: CLLocationCoordinate2D {
        switch self {
        case .airport(let airport): airport.pinCoordinate
        case .museum(let museum): museum.pinCoordinate
        }
    }

    /// The field a museum is flown to, drawn on the map while it is picked. None when it is a drive.
    func fieldLink(anchors: [String: MuseumAnchor]) -> StampLink? {
        guard case .museum(let museum) = self, let anchor = anchors[museum.id], !anchor.isDrive else { return nil }
        return StampLink(fieldID: anchor.field.id, field: anchor.field.pinCoordinate)
    }
}

extension Museum {
    static let pinSymbol = "building.columns.fill"
}

extension Catalog {
    /// The name of a box in the paper passport.
    func title(_ place: PassportPlace) -> String {
        switch place {
        case .airport(let id): airport(id)?.name ?? id
        case .museum(let id): museum(id)?.name ?? id
        case .seminar: String(localized: "Safety Seminar")
        case .flyIn: String(localized: "Virginia Fly-In")
        }
    }
}
