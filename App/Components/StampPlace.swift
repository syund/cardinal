// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import MapKit

/// Something on the passport a pilot stamps: an airport or a museum.
protocol StampPlace: Identifiable, Hashable, SendableMetatype where ID == String {
    static var kind: StampKind { get }
    /// The symbol on its map pin. Nil draws a plain dot.
    static var pinSymbol: String? { get }
    /// The pin's label and the stamp sheet's title.
    var title: String { get }
    var subtitle: String { get }
    var pinCoordinate: CLLocationCoordinate2D { get }
    /// The field it is flown to, drawn on the map while it is picked.
    func fieldLink(anchors: [String: MuseumAnchor]) -> StampLink?
}

extension Airport: StampPlace {
    static let kind = StampKind.airport
    static let pinSymbol: String? = nil
    var title: String { id }
    var subtitle: String { name }
    func fieldLink(anchors: [String: MuseumAnchor]) -> StampLink? { nil }
}

extension Museum: StampPlace {
    static let kind = StampKind.museum
    static let pinSymbol: String? = "building.columns.fill"
    var title: String { name }
    var subtitle: String { city }

    /// None when the museum is a drive.
    func fieldLink(anchors: [String: MuseumAnchor]) -> StampLink? {
        guard let a = anchors[id], !a.isDrive else { return nil }
        return StampLink(fieldID: a.field.id, field: a.field.pinCoordinate)
    }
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
