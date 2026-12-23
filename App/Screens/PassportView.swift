// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

struct PassportView: View {
    @Environment(AppModel.self) private var model
    @State private var sort: Sort = .region
    @State private var search = ""

    enum Sort: CaseIterable {
        case region, alpha
        var title: LocalizedStringKey { self == .region ? "By region" : "A–Z" }
    }

    var body: some View {
        StampScreen(
            title: "Passport", mapTitle: "Airports Map", searchPrompt: "Airport or identifier",
            search: $search, places: model.catalog.airports, order: order
        ) {
            rows
        } callout: {
            AirportRow(airport: $0)
        }
    }

    @ViewBuilder private var rows: some View {
        if search.isEmpty {
            Section {
                PilotPicker()
                LevelRail(status: model.status)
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
            Section {
                Picker("Sort", selection: $sort) {
                    ForEach(Sort.allCases, id: \.self) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented)
            }.themedRow()
        }
        if !search.isEmpty {
            Section {
                ForEach(matches) { AirportRow(airport: $0) }
                if matches.isEmpty {
                    ContentUnavailableView.search.listRowBackground(Color.clear)
                }
            }
        } else {
            switch sort {
            case .region:
                ForEach(model.catalog.regions) { region in
                    Section(region.name) {
                        ForEach(model.catalog.airports.filter { $0.region == region.id }) { AirportRow(airport: $0) }
                    }
                }
            case .alpha:
                Section {
                    ForEach(model.catalog.airportsAToZ) { AirportRow(airport: $0) }
                }
            }
        }
    }

    /// The airports in the order the list shows them.
    private var order: [String] {
        if !search.isEmpty { return matches.map(\.id) }
        switch sort {
        case .region:
            return model.catalog.regions.flatMap { r in model.catalog.airports.filter { $0.region == r.id }.map(\.id) }
        case .alpha: return model.catalog.airportsAToZ.map(\.id)
        }
    }

    private var matches: [Airport] {
        let q = search.trimmingCharacters(in: .whitespaces)
        return model.catalog.airportsAToZ.filter {
            $0.id.localizedStandardContains(q) || $0.name.localizedStandardContains(q)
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
        StampRow(place: a) {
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
