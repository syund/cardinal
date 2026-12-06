// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import MapKit
import SwiftUI

/// A tab of stamps: the list, and the same places on a map beside it, above it, or a tap away.
/// Searching narrows the list and fades the other pins.
struct StampScreen<Place: StampPlace, Rows: View, Callout: View>: View {
    @Environment(AppModel.self) private var model
    let title: LocalizedStringKey
    let mapTitle: LocalizedStringKey
    let searchPrompt: LocalizedStringKey
    @Binding var search: String
    /// Every place, for the map.
    let places: [Place]
    /// The IDs of the places the list shows, in order.
    let order: [String]
    @ViewBuilder let rows: () -> Rows
    /// The picked place's row, shown under the map in the phone sheet.
    @ViewBuilder let callout: (Place) -> Callout

    /// The place last tapped on the map, or in the list beside it. Its row is tinted and its pin
    /// ringed, and it's where the list lands after the map closes or the Duo folds.
    @State private var picked: String?
    @State private var open: Place?
    @State private var showMap = false
    @State private var region = StampMap.virginia
    @State private var arrangement = MapArrangement.single
    @State private var onScreen = OnScreenRows<String>()

    var body: some View {
        NavigationStack {
            MappedList(
                arrangement: $arrangement, picked: $picked, showMap: $showMap, title: mapTitle,
                order: order, onScreen: onScreen, reveal: { search = "" }
            ) {
                rows().environment(
                    \.stampRowActions,
                    StampRowActions(
                        picked: picked,
                        pick: { picked = arrangement == .single ? nil : $0 },
                        open: { open = place($0) },
                        onScreen: onScreen))
            } map: {
                StampMap(
                    pins: pins, picked: $picked, region: $region, faded: faded,
                    link: picked.flatMap(place)?.fieldLink(anchors: model.anchors))
            } callout: { id in
                if let p = place(id) { StampCallout(place: p, row: callout) }
            }
            .navigationTitle(title)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: searchPrompt)
            .toolbar {
                // On a wide screen the map is always showing.
                if arrangement == .single { Button("Map", systemImage: "map") { showMap = true } }
            }
            .sheet(item: $open) { StampSheet(place: $0) }
        }
    }

    private func place(_ id: String) -> Place? { places.first { $0.id == id } }

    private var pins: [StampPin] {
        places.map {
            StampPin(
                id: $0.id, label: $0.title, coordinate: $0.pinCoordinate,
                stamped: model.selected.has(Place.kind, $0.id), symbol: Place.pinSymbol)
        }
    }

    private var faded: Set<String> {
        search.isEmpty ? [] : Set(places.map(\.id)).subtracting(order)
    }
}

/// The picked place under the phone map. It opens the date sheet itself, over the map.
private struct StampCallout<Place: StampPlace, Row: View>: View {
    let place: Place
    let row: (Place) -> Row
    @State private var open: Place?

    var body: some View {
        row(place)
            .environment(\.stampRowActions, StampRowActions(open: { _ in open = place }))
            .sheet(item: $open) { StampSheet(place: $0) }
    }
}
