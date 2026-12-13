// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Observation

/// What a stamp list shares with its rows and its map. One per screen, so its rows redraw only
/// when something they show changes.
@Observable
@MainActor
final class StampList<Place: StampPlace> {
    /// The place last tapped on the map, or in the list beside it. Its row is tinted and its pin
    /// ringed, and it's where the list lands after the map closes or the Duo folds.
    var picked: String?
    /// The stamped place whose date is open.
    var opened: Place?
    var arrangement = MapArrangement.single
    /// The rows on screen, so the same row can lead after the layout changes.
    @ObservationIgnored let onScreen = OnScreenRows<String>()

    /// A row was tapped. Beside a map it picks the place; a stamped place opens its date.
    func tapped(_ place: Place, stamped: Bool) {
        picked = arrangement == .single ? nil : place.id
        if stamped { opened = place }
    }
}
