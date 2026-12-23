// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import MapKit
import SwiftUI

/// One stamp on a map: an airport's dot, or a museum's badge.
struct StampPin: Identifiable {
    let id: String
    let label: String
    let coordinate: CLLocationCoordinate2D
    let stamped: Bool
    /// A museum shows its building; an airport is a plain dot.
    var symbol: String?
}

/// The field you fly to for a museum, drawn with a dashed line to the museum once it's picked.
struct StampLink {
    let fieldID: String
    let field: CLLocationCoordinate2D
}

/// Stamps on a map of Virginia, stamped ones filled. Tapping a pin picks it; pins outside the
/// current search fade back.
struct StampMap: View {
    @Environment(\.palette) private var palette
    let pins: [StampPin]
    @Binding var picked: String?
    /// The area to show: Virginia, or wherever you last moved the map. It outlives the map
    /// itself, which is rebuilt when the screen rotates or the Duo folds.
    @Binding var region: MKCoordinateRegion
    var faded: Set<String> = []
    var link: StampLink?

    /// Every program airport in view, with a little room around the edges.
    static var virginia: MKCoordinateRegion {
        let airports = Catalog.standard.airports
        let lats = airports.map(\.lat)
        let lons = airports.map(\.lon)
        let center = CLLocationCoordinate2D(
            latitude: (lats.min()! + lats.max()!) / 2, longitude: (lons.min()! + lons.max()!) / 2)
        let span = MKCoordinateSpan(
            latitudeDelta: (lats.max()! - lats.min()!) * 1.2, longitudeDelta: (lons.max()! - lons.min()!) * 1.15)
        return MKCoordinateRegion(center: center, span: span)
    }

    /// Width over height of `virginia` on screen, so a band across the top can fit it exactly.
    static let virginiaAspect: CGFloat = 2.2

    @State private var camera: MapCameraPosition = .automatic

    var body: some View {
        MapReader { map in
            Map(position: $camera) {
                if let link, let to = pins.first(where: { $0.id == picked })?.coordinate {
                    MapPolyline(coordinates: [link.field, to])
                        .stroke(palette.ink.opacity(0.7), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                    Annotation(link.fieldID, coordinate: link.field) {
                        Circle().fill(palette.card).stroke(palette.ink, lineWidth: 2)
                            .frame(width: 12, height: 12)
                            .allowsHitTesting(false)
                    }
                }
                ForEach(pins) { p in
                    Annotation(p.label, coordinate: p.coordinate) {
                        PinMark(stamped: p.stamped, symbol: p.symbol, isPicked: picked == p.id)
                            .opacity(faded.contains(p.id) && picked != p.id ? 0.3 : 1)
                            .animation(.snappy, value: picked == p.id)
                            // Taps go to the map, which picks the nearest pin; see below.
                            .allowsHitTesting(false)
                            .accessibilityElement()
                            .accessibilityLabel(p.label)
                            .accessibilityValue(p.stamped ? "stamped" : "not stamped")
                            .accessibilityAddTraits(picked == p.id ? [.isButton, .isSelected] : .isButton)
                            .accessibilityAction { picked = p.id }
                            .accessibilityIdentifier("pin-\(p.id)")
                    }
                }
            }
            .mapStyle(.standard(elevation: .flat))
            // MapKit keeps its zoom when resized, so a map that turns from a band into a column
            // would lose its framing. Fit the area again at every size, and remember only the
            // moves you make, not the extra edges a new shape adds.
            .onGeometryChange(for: CGSize.self) {
                $0.size
            } action: { size in
                if size.width > 0 && size.height > 0 { camera = .region(region) }
            }
            .onMapCameraChange(frequency: .onEnd) { if camera.positionedByUser { region = $0.region } }
            // Pins sit closer together than a finger is wide, so a tap picks the nearest one
            // rather than whichever happens to be drawn on top. It runs alongside the map's own
            // gestures: on iOS 26.0 those take a plain .onTapGesture's taps.
            .simultaneousGesture(
                SpatialTapGesture().onEnded { tap in
                    let point = tap.location
                    let near = pins.compactMap { p in
                        map.convert(p.coordinate, to: .local).map { (p.id, hypot($0.x - point.x, $0.y - point.y)) }
                    }.min { $0.1 < $1.1 }
                    if let near, near.1 <= 30 { picked = near.0 }
                })
        }
    }
}

/// The pin every map draws: an airport's dot or a museum's badge, filled once it's stamped.
struct PinMark: View {
    @Environment(\.palette) private var palette
    let stamped: Bool
    /// A museum shows its building; an airport is a plain dot.
    var symbol: String?
    var isPicked = false

    var body: some View {
        let size: CGFloat = symbol == nil ? (isPicked ? 22 : 14) : (isPicked ? 34 : 26)
        ZStack {
            Circle().fill(stamped ? palette.accent : palette.card)
            Circle().stroke(isPicked ? palette.ink : palette.accent, lineWidth: isPicked ? 3 : 2)
            if let symbol {
                Image(systemName: symbol).font(.system(size: size * 0.45, weight: .bold))
                    .foregroundStyle(stamped ? palette.onAccent : palette.accent)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Where a dot is drawn. Planning always uses the FAA position; a field whose FAA point falls off
/// Apple's runways gets a display-only nudge here. Check with `MapAudit`.
enum MapOffsets {
    static let nudges: [String: (lat: Double, lon: Double)] = [
        // The FAA point sits in the woods north of the runway, about 400 m off.
        "KFYJ": (-0.0036, 0),
        // The FAA point is on the road east of the runway.
        "8W2": (0.0003, -0.0027),
    ]

    static func display(id: String, lat: Double, lon: Double) -> CLLocationCoordinate2D {
        let n = nudges[id] ?? (0, 0)
        return CLLocationCoordinate2D(latitude: lat + n.lat, longitude: lon + n.lon)
    }
}

extension Airport {
    var pinCoordinate: CLLocationCoordinate2D { MapOffsets.display(id: id, lat: lat, lon: lon) }
}

extension Museum {
    var pinCoordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lon) }
}

extension Stop {
    var pinCoordinate: CLLocationCoordinate2D { MapOffsets.display(id: id, lat: lat, lon: lon) }
}
