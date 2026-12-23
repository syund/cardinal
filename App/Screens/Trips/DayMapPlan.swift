// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import MapKit

/// What a day's map shows: its fields and museums as pins, the route between them, the airspace the
/// plan avoids, and the area that holds them all. Pure, so the Mac tests can check it.
struct DayMapPlan {
    let pins: [StampPin]
    /// The fields in flying order, from where the day starts to where it ends.
    let route: [CLLocationCoordinate2D]
    let region: MKCoordinateRegion
    /// Only what the plan avoids under `rules`, so a switch that is off shows nothing. The DC FRZ
    /// and prohibited areas are always avoided and always shown. Restricted areas draw over MOAs.
    /// Every map holds the same zones; the map's own area decides how many are in view.
    let zones: [MapZone]
    /// Drawn on every map that has airspace; the key lists it only when the map shows some of it.
    let sfra: MapSFRA?

    /// A pin is filled when none of `crew` still needs it.
    init(day: DayReport, crew: [Pilot], airspace: Airspace? = nil, rules: AirspaceRules = AirspaceRules()) {
        let path = day.legs.first.map { [$0.from] + day.legs.map(\.to) } ?? [day.day.start]
        var seen = Set<String>()
        var pins = path.filter { seen.insert($0.id).inserted }.map { stop in
            StampPin(
                id: stop.id, label: stop.id, coordinate: stop.pinCoordinate,
                stamped: !stop.stamps || crew.allSatisfy { $0.has(.airport, stop.id) })
        }
        let museums = day.museums.values.joined().map(\.museum)
        pins += museums.filter { seen.insert("museum-\($0.id)").inserted }.map { museum in
            StampPin(
                id: "museum-\(museum.id)", label: museum.name, coordinate: museum.pinCoordinate,
                stamped: crew.allSatisfy { $0.has(.museum, museum.id) }, symbol: Museum.pinSymbol)
        }
        self.pins = pins
        let bent = day.legs.first.map { first in
            [first.from.pinCoordinate]
                + day.legs.flatMap { leg in
                    leg.via.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) } + [leg.to.pinCoordinate]
                }
        }
        self.route = bent ?? path.map(\.pinCoordinate)
        self.region = Self.region(day: day)
        self.zones = airspace.map { Self.zones(airspace: $0, rules: rules) } ?? []
        self.sfra = airspace?.frz.map(Self.sfra)
    }

    /// `route` as a line to draw: each leg is a great circle, which a flat map shows as a curve once
    /// it is long.
    var flownLine: [CLLocationCoordinate2D] {
        func along(_ a: Coordinate, _ b: Coordinate) -> [Coordinate] {
            if Geo.nm(a, b) < 40 { return [b] }
            let mid = Geo.midpoint(a, b)
            return along(a, mid) + along(mid, b)
        }
        let points = route.map { Coordinate(lat: $0.latitude, lon: $0.longitude) }
        let line = points.prefix(1) + zip(points, points.dropFirst()).flatMap(along)
        return line.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }
    }

    /// The area a day's map shows: every field and museum it reaches, and the bends of legs that go
    /// round airspace. It needs neither the crew nor the airspace, so pictures can be made from it
    /// before the map is on screen.
    static func region(day: DayReport) -> MKCoordinateRegion {
        let path = day.legs.first.map { [$0.from] + day.legs.map(\.to) } ?? [day.day.start]
        let museums = day.museums.values.joined().map(\.museum.pinCoordinate)
        let bends = day.legs.flatMap(\.via).map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }
        return region(around: path.map(\.pinCoordinate) + museums + bends)
    }

    /// What the map's key lists for the part of the map in `visible`: only the kinds of airspace
    /// that are in view. The solid entry is named for what it marks there, so with restricted areas
    /// flown through it says "FRZ".
    func key(in visible: MKMapRect) -> MapKey {
        let shown = Set(zones.filter { $0.bounds.intersects(visible) }.map(\.kind))
        var solid: [String] = []
        if shown.contains(.restricted) { solid.append(String(localized: "Restricted")) }
        // The prohibited areas near Washington lie inside the FRZ, so its name covers them.
        if shown.contains(.frz) {
            solid.append(String(localized: "FRZ"))
        } else if shown.contains(.prohibited) {
            solid.append(String(localized: "Prohibited"))
        }
        let sfraShown = sfra.map { Self.region(MKCoordinateRegion(visible), meets: $0) } ?? false
        return MapKey(
            solid: solid.isEmpty ? nil : solid.formatted(.list(type: .and, width: .narrow)),
            dashed: shown.contains(.moa), sfra: sfraShown)
    }

    static func sfra(_ frz: FlightRestrictedZone) -> MapSFRA {
        // Points round the circle on true bearings from the center, on a sphere.
        let lat0 = frz.center.lat * .pi / 180
        let lon0 = frz.center.lon * .pi / 180
        let reach = frz.sfraRadiusNM / 3440.065
        let outline = stride(from: 0.0, to: 360, by: 3).map { degrees in
            let b = degrees * .pi / 180
            let lat = asin(sin(lat0) * cos(reach) + cos(lat0) * sin(reach) * cos(b))
            let lon = lon0 + atan2(sin(b) * sin(reach) * cos(lat0), cos(reach) - sin(lat0) * sin(lat))
            return CLLocationCoordinate2D(latitude: lat * 180 / .pi, longitude: lon * 180 / .pi)
        }
        return MapSFRA(
            center: CLLocationCoordinate2D(latitude: frz.center.lat, longitude: frz.center.lon),
            radiusMeters: frz.sfraRadiusNM * 1852, outline: outline,
            hole: frz.ring.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) },
            labelPoint: CLLocationCoordinate2D(
                latitude: frz.center.lat + frz.sfraRadiusNM / 60, longitude: frz.center.lon))
    }

    /// Whether any of the region lies inside the circle: the region's nearest point to the center
    /// is within the radius.
    static func region(_ r: MKCoordinateRegion, meets sfra: MapSFRA) -> Bool {
        let south = r.center.latitude - r.span.latitudeDelta / 2
        let north = r.center.latitude + r.span.latitudeDelta / 2
        let west = r.center.longitude - r.span.longitudeDelta / 2
        let east = r.center.longitude + r.span.longitudeDelta / 2
        let nearest = CLLocation(
            latitude: min(max(sfra.center.latitude, south), north),
            longitude: min(max(sfra.center.longitude, west), east))
        let center = CLLocation(latitude: sfra.center.latitude, longitude: sfra.center.longitude)
        return nearest.distance(from: center) < sfra.radiusMeters
    }

    /// The avoided areas that touch Virginia, the same on every day's map. Areas in other states
    /// are left off, so a map that reaches into North Carolina shows only Virginia's.
    static func zones(airspace: Airspace, rules: AirspaceRules) -> [MapZone] {
        func zone(_ id: String, _ name: String, _ kind: MapZone.Kind, _ ring: [Coordinate]) -> MapZone? {
            guard let first = ring.first else { return nil }
            let id = "\(id) \(first.lat),\(first.lon) \(ring.count)"
            let lat = ring.map(\.lat).reduce(0, +) / Double(ring.count)
            let lon = ring.map(\.lon).reduce(0, +) / Double(ring.count)
            let coordinates = ring.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }
            let points = coordinates.map(MKMapPoint.init)
            let west = points.map(\.x).min() ?? 0
            let north = points.map(\.y).min() ?? 0
            let bounds = MKMapRect(
                x: west, y: north, width: (points.map(\.x).max() ?? 0) - west,
                height: (points.map(\.y).max() ?? 0) - north)
            return MapZone(
                id: id, name: name, kind: kind, ring: coordinates,
                center: CLLocationCoordinate2D(latitude: lat, longitude: lon), bounds: bounds.insetBy(dx: -1, dy: -1))
        }
        // Parts of one area that share an outline (R-6601B and C) are drawn once, so their shading
        // does not stack darker than the rest.
        var outlines = Set<[Coordinate]>()
        var found = airspace.blocked(rules, inVirginia: true).compactMap { a -> MapZone? in
            guard outlines.insert(a.ring).inserted else { return nil }
            let kind: MapZone.Kind =
                switch a.kind {
                case .moa: .moa
                case .restricted: .restricted
                case .prohibited: .prohibited
                }
            return zone(a.name, a.displayName, kind, a.ring)
        }
        if airspace.frzTouchesVirginia, let frz = airspace.frz,
            let z = zone("FRZ", String(localized: "DC FRZ"), .frz, frz.ring)
        {
            found.append(z)
        }
        return found.sorted { $0.isMOA && !$1.isMOA }
    }

    /// Every pin with room around it, and never closer in than a short hop, so a day with one
    /// stop still shows where it is. The area sits a little north of the pins, which keeps them
    /// clear of the Apple Maps mark along the bottom edge.
    static func region(around points: [CLLocationCoordinate2D]) -> MKCoordinateRegion {
        guard let first = points.first else { return StampMap.virginia }
        var south = first.latitude
        var north = first.latitude
        var west = first.longitude
        var east = first.longitude
        for p in points {
            south = min(south, p.latitude)
            north = max(north, p.latitude)
            west = min(west, p.longitude)
            east = max(east, p.longitude)
        }
        let span = MKCoordinateSpan(
            latitudeDelta: max((north - south) * 1.7, 0.3), longitudeDelta: max((east - west) * 1.5, 0.4))
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(
                latitude: (south + north) / 2 - span.latitudeDelta * 0.07, longitude: (west + east) / 2),
            span: span)
    }
}

/// One dash of a MOA's outline: a short solid line. MapKit draws a dashed stroke as a picture
/// scaled with the map, which comes out thick and soft, so the dashes are made here instead, in
/// screen points for the map's scale, and drawn as solid lines that stay sharp.
struct MapDash: Identifiable {
    /// Made from where the dash lies, so a new set of dashes replaces the old one on the map.
    let id: String
    let ends: [CLLocationCoordinate2D]
}

extension DayMapPlan {
    /// The dashes along every MOA edge that comes near `visible`, `dash` and `gap` long in screen
    /// points at `mapPointsPerPoint`. Each edge runs from its western end, starts and ends on a dash
    /// and stretches its pattern to fit, so two MOAs that share a border draw the same dashes on it
    /// instead of filling each other's gaps, and every corner is marked.
    static func dashes(
        zones: [MapZone], visible: MKMapRect, mapPointsPerPoint: Double, dash: Double, gap: Double
    ) -> [MapDash] {
        let near = visible.insetBy(dx: -visible.width / 2, dy: -visible.height / 2)
        var seen = Set<String>()
        var out: [MapDash] = []
        for zone in zones where zone.isMOA {
            let ring = zone.ring.map(MKMapPoint.init)
            for i in ring.indices {
                var a = ring[i]
                var b = ring[(i + 1) % ring.count]
                if (b.x, b.y) < (a.x, a.y) { swap(&a, &b) }
                let key = "\(Int(a.x)),\(Int(a.y)) \(Int(b.x)),\(Int(b.y))"
                guard seen.insert(key).inserted else { continue }
                // A little wider than the edge, so a due north or due east edge still has an area.
                let box = MKMapRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
                    .insetBy(dx: -1, dy: -1)
                guard box.intersects(near) else { continue }
                let length = hypot(b.x - a.x, b.y - a.y) / mapPointsPerPoint
                guard length > 0 else { continue }
                // Whole dashes and gaps, stretched to fill the edge exactly.
                let count = length < dash * 1.5 ? 1 : max(2, Int(((length + gap) / (dash + gap)).rounded()))
                let stretch = length / (Double(count) * dash + Double(count - 1) * gap)
                // Only the dashes near what is shown: zoomed in, one long edge can hold thousands.
                guard let part = visiblePart(from: a, to: b, in: near) else { continue }
                let pitch = (dash + gap) * stretch / length
                let from = max(0, Int((part.lowerBound / pitch).rounded(.down)))
                let to = min(count - 1, Int((part.upperBound / pitch).rounded(.up)))
                guard from <= to else { continue }
                for k in from...to {
                    let start = Double(k) * (dash + gap) * stretch / length
                    let end = min(1, start + dash * stretch / length)
                    func at(_ t: Double) -> CLLocationCoordinate2D {
                        MKMapPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t).coordinate
                    }
                    out.append(MapDash(id: "\(key) \(k)/\(count)", ends: [at(start), at(end)]))
                }
            }
        }
        return out
    }

    /// How far along the line from `a` to `b`, from 0 to 1, it lies inside `rect`. Nil when it misses it.
    private static func visiblePart(from a: MKMapPoint, to b: MKMapPoint, in rect: MKMapRect) -> ClosedRange<Double>? {
        var low = 0.0
        var high = 1.0
        for (start, end, least, most) in [
            (a.x, b.x, rect.minX, rect.maxX), (a.y, b.y, rect.minY, rect.maxY),
        ] {
            let run = end - start
            if run == 0 {
                if start < least || start > most { return nil }
                continue
            }
            let ends = [(least - start) / run, (most - start) / run].sorted()
            low = max(low, ends[0])
            high = min(high, ends[1])
        }
        return low <= high ? low...high : nil
    }

    /// How many map points one screen point covers when `region` is shown in `size`.
    static func mapPointsPerPoint(region: MKCoordinateRegion, size: CGSize) -> Double? {
        guard size.width > 0, size.height > 0 else { return nil }
        let rect = mapRect(region)
        return max(rect.width / size.width, rect.height / size.height)
    }

    /// What a map of `size` shows when it is given `region`: the region widened, about its center,
    /// to the map's shape, as MapKit and the snapshotter both do.
    static func shownRect(region: MKCoordinateRegion, size: CGSize) -> MKMapRect {
        let rect = mapRect(region)
        guard let scale = mapPointsPerPoint(region: region, size: size) else { return rect }
        let width = size.width * scale
        let height = size.height * scale
        return MKMapRect(x: rect.midX - width / 2, y: rect.midY - height / 2, width: width, height: height)
    }

    static func mapRect(_ r: MKCoordinateRegion) -> MKMapRect {
        let northWest = MKMapPoint(
            CLLocationCoordinate2D(
                latitude: r.center.latitude + r.span.latitudeDelta / 2,
                longitude: r.center.longitude - r.span.longitudeDelta / 2))
        let southEast = MKMapPoint(
            CLLocationCoordinate2D(
                latitude: r.center.latitude - r.span.latitudeDelta / 2,
                longitude: r.center.longitude + r.span.longitudeDelta / 2))
        return MKMapRect(
            x: northWest.x, y: northWest.y, width: southEast.x - northWest.x, height: southEast.y - northWest.y)
    }
}
