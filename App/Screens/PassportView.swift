// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// The passport: what the levels take, then its airports or its museums, on a list and a map.
struct PassportView: View {
    @Environment(AppModel.self) private var model
    @State private var shown = LaunchArguments.string("showKind").flatMap(StampKind.init) ?? .airport
    @State private var sort: Sort = .region
    @State private var search = ""

    enum Sort: CaseIterable {
        case region, alpha
        var title: LocalizedStringKey { self == .region ? "By Region" : "A–Z" }
    }

    var body: some View {
        StampScreen(
            title: "Passport", mapTitle: shown == .airport ? "Airports Map" : "Museums Map",
            searchPrompt: "Airport, museum, or town", search: $search, places: places, order: order
        ) {
            rows
        } callout: {
            row($0)
        } reveal: { place in
            shown = place.kind
            search = ""
        }
    }

    @ViewBuilder private var rows: some View {
        if query.isEmpty {
            Section {
                PilotPicker()
                LevelCard()
                // Where a pilot starting out looks first. Ready, it is a tip that stays through the
                // first stamps by hand until closed or used; otherwise a row saying why, while the
                // pilot has no stamps.
                if model.selected.isEmpty || PassportDateChecker.availability == .ready {
                    ScanPassportRow(
                        title: "Scan Your Paper Passport",
                        detail: "Add the stamps you already have from photos of its pages.",
                        identifier: "passport-scan",
                        tip: ScanPassportTip()
                    ) { .merge(model.selectedID) }
                }
            }.themedRow()
            Section { chooser }.themedRow()
            switch (shown, sort) {
            case (.museum, _):
                Section { ForEach(model.catalog.museums) { MuseumRow(museum: $0) } }
            case (.airport, .region):
                ForEach(model.catalog.regions) { region in
                    Section(region.name) {
                        ForEach(model.catalog.airports.filter { $0.region == region.id }) { AirportRow(airport: $0) }
                    }
                }
            case (.airport, .alpha):
                Section { ForEach(model.catalog.airportsAToZ) { AirportRow(airport: $0) } }
            }
        } else {
            if !airportMatches.isEmpty {
                Section("Airports") { ForEach(airportMatches) { AirportRow(airport: $0) } }
            }
            if !museumMatches.isEmpty {
                Section("Museums") { ForEach(museumMatches) { MuseumRow(museum: $0) } }
            }
            if airportMatches.isEmpty && museumMatches.isEmpty {
                Section { ContentUnavailableView.search.listRowBackground(Color.clear) }
            }
        }
    }

    /// Which places the list and the map show, and for the airports, in what order.
    private var chooser: some View {
        HStack(spacing: 12) {
            Picker("Show", selection: $shown) {
                Text("Airports").tag(StampKind.airport)
                Text("Museums").tag(StampKind.museum)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("kind-picker")
            if shown == .airport {
                Menu {
                    Picker("Sort", selection: $sort) {
                        ForEach(Sort.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                } label: {
                    // A full tap target that keeps the row as tall as the picker.
                    Label("Sort", systemImage: "arrow.up.arrow.down").labelStyle(.iconOnly)
                        .frame(width: 44, height: 44).contentShape(.rect)
                        .padding(.vertical, -6)
                }
                .padding(.trailing, -10)
                .accessibilityIdentifier("sort-menu")
            }
        }
    }

    @ViewBuilder private func row(_ place: StampPlace) -> some View {
        switch place {
        case .airport(let airport): AirportRow(airport: airport)
        case .museum(let museum): MuseumRow(museum: museum)
        }
    }

    /// What the map shows: the kind picked, or both during a search, which looks through both.
    private var places: [StampPlace] {
        let airports = model.catalog.airports.map(StampPlace.airport)
        let museums = model.catalog.museums.map(StampPlace.museum)
        if !query.isEmpty { return airports + museums }
        return shown == .airport ? airports : museums
    }

    /// The places in the order the list shows them.
    private var order: [String] {
        if !query.isEmpty { return airportMatches.map(\.id) + museumMatches.map(\.id) }
        switch (shown, sort) {
        case (.museum, _): return model.catalog.museums.map(\.id)
        case (.airport, .region):
            return model.catalog.regions.flatMap { r in model.catalog.airports.filter { $0.region == r.id }.map(\.id) }
        case (.airport, .alpha): return model.catalog.airportsAToZ.map(\.id)
        }
    }

    private var query: String { search.trimmingCharacters(in: .whitespaces) }

    private var airportMatches: [Airport] {
        model.catalog.airportsAToZ.filter {
            $0.id.localizedStandardContains(query) || $0.name.localizedStandardContains(query)
        }
    }

    private var museumMatches: [Museum] {
        model.catalog.museums.filter { museum in
            [museum.name, museum.city, museum.code, model.anchors[museum.id]?.field.id ?? ""].contains {
                $0.localizedStandardContains(query)
            }
        }
    }
}

struct AirportRow: View {
    @Environment(AppModel.self) private var model
    @Environment(UnitSettings.self) private var units
    @Environment(\.palette) private var palette
    let airport: Airport

    var body: some View {
        let a = airport
        StampRow(place: .airport(a)) {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(a.id).font(.headline.monospaced())
                    if model.groundVisits.contains(a.id) {
                        IconText("by car", icon: "car.fill").font(.caption).foregroundStyle(palette.secondary)
                    }
                }
                Text(a.name).font(.subheadline).foregroundStyle(palette.inkSecondary)
            }
        } detail: {
            VStack(alignment: .trailing, spacing: 2) {
                if let d = model.selected.day(.airport, a.id) {
                    Text(d.display).font(.caption).foregroundStyle(palette.secondary)
                }
                if a.id == model.home.id {
                    IconText("Home", icon: "house.fill").font(.caption).foregroundStyle(palette.inkSecondary)
                } else {
                    Text(units.distance(nm: Geo.nm(model.home, a))).font(.caption).foregroundStyle(
                        palette.inkSecondary)
                }
            }
        }
    }
}
