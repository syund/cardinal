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
struct StampScreen<Rows: View, Callout: View>: View {
    @Environment(AppModel.self) private var model
    let title: LocalizedStringKey
    let mapTitle: LocalizedStringKey
    let searchPrompt: LocalizedStringKey
    @Binding var search: String
    /// Every place, for the map.
    let places: [StampPlace]
    /// The IDs of the places the list shows, in order.
    let order: [String]
    @ViewBuilder let rows: Rows
    /// The picked place's row, shown under the map in the phone sheet.
    @ViewBuilder let callout: (StampPlace) -> Callout
    /// Called with a place picked on the map that the list is hiding: a search miss.
    let reveal: (StampPlace) -> Void

    @State private var list = StampList()
    @State private var showMap = false
    @State private var region = StampMap.virginia

    var body: some View {
        @Bindable var list = list
        NavigationStack {
            MappedList(
                arrangement: $list.arrangement, picked: $list.picked, showMap: $showMap, title: mapTitle,
                order: order, onScreen: list.onScreen, reveal: revealPicked
            ) {
                rows.environment(list)
            } map: {
                StampMap(
                    pins: pins, picked: $list.picked, region: $region, faded: faded,
                    link: list.picked.flatMap(place)?.fieldLink(anchors: model.anchors))
            } callout: { id in
                if let p = place(id) { StampCallout(place: p, row: callout) }
            }
            .navigationTitle(title)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: searchPrompt)
            .toolbar {
                UndoMenu()
                // On a wide screen the map is always showing.
                if list.arrangement == .single {
                    ToolbarItem(placement: .topBarTrailing) { Button("Map", systemImage: "map", action: openMap) }
                }
            }
            .sheet(item: $list.opened) { StampSheet(place: $0) }
            // The map shows other places now, so nothing on it is picked.
            .onChange(of: places) { if let id = list.picked, place(id) == nil { list.picked = nil } }
            // App Store screenshots open the map with `-showMap ID` (Debug), the place with that
            // ID picked, as a pilot would leave it.
            .task {
                guard let id = LaunchArguments.string("showMap") else { return }
                list.picked = id
                showMap = true
            }
        }
    }

    private func revealPicked() { if let p = list.picked.flatMap(place) { reveal(p) } }
    private func openMap() { showMap = true }

    private func place(_ id: String) -> StampPlace? { places.first { $0.id == id } }

    private var pins: [StampPin] {
        places.map {
            StampPin(
                id: $0.id, label: $0.title, coordinate: $0.pinCoordinate,
                stamped: model.selected.has($0.kind, $0.id), symbol: $0.pinSymbol)
        }
    }

    private var faded: Set<String> {
        search.isEmpty ? [] : Set(places.map(\.id)).subtracting(order)
    }
}

/// The picked place under the phone map. It opens the date sheet itself, over the map.
private struct StampCallout<Row: View>: View {
    let place: StampPlace
    let row: (StampPlace) -> Row
    @State private var list = StampList()

    var body: some View {
        @Bindable var list = list
        row(place)
            .environment(list)
            .sheet(item: $list.opened) { StampSheet(place: $0) }
    }
}
