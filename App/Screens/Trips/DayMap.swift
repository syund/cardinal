// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import MapKit
import SwiftUI

/// A day's fields and museums on a map. In a list it is a picture of the day (`DayMapStill`) and a
/// tap opens it full screen (`DayMapScreen`), where it is live.
struct DayMap: View {
    @Environment(\.palette) private var palette
    let plan: DayMapPlan
    /// Still, for a card in a list. A map you can move fills the screen.
    var isStill = true
    /// What the map shows once the pilot has moved it.
    @State private var shownRegion: MKCoordinateRegion?
    @State private var size: CGSize = .zero

    /// Names go on once there is room for them.
    private static let labelledSpan = 1.2

    private var region: MKCoordinateRegion { shownRegion ?? plan.region }
    /// What is in view now, the region widened to the map's shape.
    private var shown: MKMapRect { DayMapPlan.shownRect(region: region, size: size) }

    private var dashes: [MapDash] {
        guard let scale = DayMapPlan.mapPointsPerPoint(region: region, size: size) else { return [] }
        let style = DayMapStyle(span: region.span.latitudeDelta)
        return DayMapPlan.dashes(
            zones: plan.zones, visible: shown, mapPointsPerPoint: scale, dash: style.dash, gap: style.gap)
    }

    var body: some View {
        Group {
            if isStill {
                DayMapStill(plan: plan)
            } else {
                liveMap.overlay(alignment: .topLeading) { MapKeyView(key: plan.key(in: shown)) }
            }
        }
        .allowsHitTesting(!isStill)
        .clipShape(.rect(cornerRadius: isStill ? 12 : 0))
    }

    private var liveMap: some View {
        let style = DayMapStyle(span: region.span.latitudeDelta)
        return Map(initialPosition: .region(plan.region), interactionModes: .all) {
            if let sfra = plan.sfra {
                MapPolygon(
                    MKPolygon(
                        coordinates: sfra.outline, count: sfra.outline.count,
                        interiorPolygons: [MKPolygon(coordinates: sfra.hole, count: sfra.hole.count)])
                )
                .foregroundStyle(DayMapStyle.sfraTint(palette))
                MapCircle(center: sfra.center, radius: sfra.radiusMeters)
                    .foregroundStyle(.clear)
                    .stroke(DayMapStyle.sfraBand(palette), lineWidth: style.outlineWidth * 3)
            }
            ForEach(plan.zones) { zone in
                if zone.isMOA {
                    MapPolygon(coordinates: zone.ring).foregroundStyle(palette.secondary.opacity(0.18))
                } else {
                    MapPolygon(coordinates: zone.ring)
                        .foregroundStyle(palette.accent.opacity(0.18))
                        .stroke(
                            palette.accent, style: StrokeStyle(lineWidth: style.outlineWidth, lineJoin: .round))
                }
            }
            ForEach(dashes) { dash in
                MapPolyline(coordinates: dash.ends).stroke(palette.secondary, lineWidth: style.outlineWidth)
            }
            if region.span.latitudeDelta <= Self.labelledSpan {
                // One name for each, however many pieces an area comes in.
                ForEach(labels) { zone in
                    Annotation("", coordinate: zone.center) { nameTag(zone.name) }
                }
                if let sfra = plan.sfra {
                    Annotation("", coordinate: sfra.labelPoint) { nameTag(String(localized: "DC SFRA")) }
                }
            }
            MapPolyline(coordinates: plan.flownLine)
                .stroke(palette.ink.opacity(0.6), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            ForEach(plan.pins) { pin in
                Annotation(pin.label, coordinate: pin.coordinate) {
                    PinMark(stamped: pin.stamped, symbol: pin.symbol)
                        .accessibilityElement()
                        .accessibilityLabel(pin.label)
                        .accessibilityValue(pin.stamped ? "stamped" : "not stamped")
                }
            }
        }
        .mapStyle(.standard(elevation: .flat))
        .onMapCameraChange(frequency: .onEnd) { shownRegion = $0.region }
        .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
    }

    private var labels: [MapZone] {
        var seen = Set<String>()
        return plan.zones.filter { seen.insert($0.name).inserted }
    }

    private func nameTag(_ name: String) -> some View {
        Text(name).font(.caption2.weight(.semibold)).foregroundStyle(palette.ink)
            .padding(.horizontal, 5).padding(.vertical, 1)
            .background(palette.card.opacity(0.85), in: .capsule)
    }
}
