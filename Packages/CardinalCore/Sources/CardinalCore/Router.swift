// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation

/// A place a leg starts or ends. `id` names it for the cache and for the FRZ's exits and arrivals.
struct RoutePoint: Hashable, Sendable, Located {
    let id: String
    let lat: Double
    let lon: Double

    init(id: String, lat: Double, lon: Double) {
        self.id = id
        self.lat = lat
        self.lon = lon
    }

    init(_ stop: Stop) { self.init(id: stop.id, lat: stop.lat, lon: stop.lon) }
}

/// An area a leg passes closer to than the distance routes try to keep.
public struct NearArea: Hashable, Sendable {
    public let name: String
    /// Nautical miles from the area's edge at the closest point.
    public let nm: Double
}

/// The shortest way between two places that stays out of the areas being avoided and, where it
/// can, `Router.buffer` clear of them.
public struct RoutedLeg: Equatable, Sendable {
    /// Great-circle nautical miles along the whole path, detour included.
    public let nm: Double
    /// Waypoints between the two ends, in flying order. Empty for a straight leg.
    public let via: [Coordinate]
    /// The areas the path goes around, as a pilot names them.
    public let avoids: [String]
    /// Areas the leg crosses anyway because there is no way round.
    public let crosses: [String]
    /// Areas the leg stays out of but cannot keep its distance from, by name.
    public let near: [NearArea]
    /// How the leg meets the Washington FRZ. Nil when both ends are outside it.
    public let frz: AirspacePassage?
    /// How the leg meets the DC SFRA. Nil when it stays out of it.
    public let sfra: AirspacePassage?

    init(
        nm: Double, via: [Coordinate], avoids: [String], crosses: [String], frz: AirspacePassage? = nil,
        sfra: AirspacePassage? = nil, near: [NearArea] = []
    ) {
        self.nm = nm
        self.via = via
        self.avoids = avoids
        self.crosses = crosses
        self.frz = frz
        self.sfra = sfra
        self.near = near
    }

    func reversed() -> RoutedLeg {
        RoutedLeg(
            nm: nm, via: via.reversed(), avoids: avoids, crosses: crosses, frz: frz?.reversed, sfra: sfra?.reversed,
            near: near)
    }
}

/// Finds routes around airspace. A path never enters an area it can go round. Coming within
/// `buffer` of one costs many times the distance flown there, so a path keeps clear unless a field
/// or a gap between areas leaves no room, or keeping clear would take a far longer way round.
/// The FRZ has a legal edge of its own and gets no buffer.
///
/// When areas shut a field in, the path crosses as few as it can, MOAs before restricted areas, and
/// says which. It never crosses the FRZ or a prohibited area for want of another way.
///
/// The map is a gnomonic projection in nautical miles around a reference point: every great circle
/// is a straight line on it, so what is checked is the line a GPS flies, however long the leg. The map
/// stretches away from that point, so the distance kept from an area is worked out in true miles. A leg
/// that crosses areas is solved on the corners of only those areas (and of any the detour then
/// meets), so a trip pays for the airspace near it and not for the whole country's.
final class Router: @unchecked Sendable {
    fileprivate struct P {
        var x: Double
        var y: Double
    }

    fileprivate final class Obstacle {
        let ring: [P]
        let minX: Double
        let maxX: Double
        let minY: Double
        let maxY: Double
        let names: [String]
        /// What crossing the area adds to a path when there is no way round. Infinite when it may
        /// never be crossed.
        let crossingCost: Double
        private struct CornerKey: Hashable {
            let margin: Double
            let pockets: Bool
        }
        private var cachedCorners: [CornerKey: [P]] = [:]

        init(ring: [P], names: [String], crossingCost: Double) {
            self.ring = ring
            self.names = names
            self.crossingCost = crossingCost
            minX = ring.map(\.x).min() ?? 0
            maxX = ring.map(\.x).max() ?? 0
            minY = ring.map(\.y).min() ?? 0
            maxY = ring.map(\.y).max() ?? 0
        }

        /// The convex hull's corners pushed out by `margin`, which is where a path bends. A corner
        /// of the area itself would graze it. With `pockets`, every corner of the outline that
        /// points outward, which a path needs to get out of a hollow in the area. `margin` is in true
        /// nautical miles.
        func corners(margin: Double, pockets: Bool) -> [P] {
            let key = CornerKey(margin: margin, pockets: pockets)
            if let kept = cachedCorners[key] { return kept }
            let outline = pockets ? Router.counterClockwise(ring) : Router.hull(ring)
            var out: [P] = []
            for i in outline.indices {
                let prev = outline[(i + outline.count - 1) % outline.count]
                let cur = outline[i]
                let next = outline[(i + 1) % outline.count]
                let turn = (cur.x - prev.x) * (next.y - cur.y) - (cur.y - prev.y) * (next.x - cur.x)
                if turn <= 0 { continue }
                // The outline runs counter-clockwise, so the right of an edge faces out.
                let n1 = Router.unit(P(x: cur.y - prev.y, y: prev.x - cur.x))
                let n2 = Router.unit(P(x: next.y - cur.y, y: cur.x - next.x))
                let bis = Router.unit(P(x: n1.x + n2.x, y: n1.y + n2.y))
                let scale = margin * Router.stretch(cur) / max(0.35, bis.x * n1.x + bis.y * n1.y)
                out.append(P(x: cur.x + bis.x * scale, y: cur.y + bis.y * scale))
            }
            cachedCorners[key] = out
            return out
        }
    }

    static let buffer = Airspace.bufferNM
    private static let margin = 0.5  // nautical miles
    /// How far out from an area's corners a path may bend: tight against it, and fully clear.
    private static let bends = [margin, buffer + margin]
    /// The extra cost of each mile inside the buffer, at its outer edge; it doubles at the area.
    private static let penaltyWeight = 1.0
    private static let step = 1.0  // nautical miles between the points a penalty is measured at
    private static let minimumCrossing = 0.02  // a graze shorter than this is not a crossing

    /// Crossing any number of MOAs is better than crossing one restricted area.
    private static func crossingCost(_ kind: AirspaceKind) -> Double {
        switch kind {
        case .moa: 1e4
        case .restricted: 1e7
        case .prohibited: .infinity
        }
    }

    private let projection: Gnomonic
    private let obstacles: [Obstacle]
    /// Each area's bounding box, kept flat so a leg is tested only against the few areas near it.
    private let boxes: [(minX: Double, maxX: Double, minY: Double, maxY: Double)]
    private let frz: FlightRestrictedZone?
    private let frzIndex: Int?
    private let lock = NSLock()
    private var cache: [String: RoutedLeg] = [:]
    /// The areas within the buffer of each grid square asked about.
    private var nearby: NearbyGrid

    /// `areas` are the ones to avoid; the FRZ is always avoided when given.
    init(
        areas: [AirspaceArea], frz: FlightRestrictedZone?, referenceLat: Double, referenceLon: Double,
        region: (minLat: Double, maxLat: Double, minLon: Double, maxLon: Double)? = nil
    ) {
        let projection = Gnomonic(lat: referenceLat, lon: referenceLon)
        self.projection = projection
        self.frz = frz
        func flat(_ ring: [Coordinate]) -> [P]? {
            let points = ring.compactMap { projection.point(lat: $0.lat, lon: $0.lon) }
            return points.count == ring.count ? points.map { P(x: $0.x, y: $0.y) } : nil
        }
        var list: [Obstacle] = []
        var byRing: [String: Int] = [:]
        for a in areas where a.ring.count >= 3 {
            if let region, !Router.touches(a.ring, region) { continue }
            // An area on the other side of the world has no place on this map, and no leg reaches it.
            guard let ring = flat(a.ring) else { continue }
            let cost = Router.crossingCost(a.kind)
            let key = a.ring.map { "\($0.lat),\($0.lon)" }.joined(separator: ";")
            if let i = byRing[key] {
                let old = list[i]
                list[i] = Obstacle(
                    ring: old.ring, names: old.names + [a.displayName], crossingCost: max(old.crossingCost, cost))
            } else {
                byRing[key] = list.count
                list.append(Obstacle(ring: ring, names: [a.displayName], crossingCost: cost))
            }
        }
        if let frz, let ring = flat(frz.ring) {
            frzIndex = list.count
            list.append(Obstacle(ring: ring, names: ["DC FRZ"], crossingCost: .infinity))
        } else {
            frzIndex = nil
        }
        obstacles = list
        boxes = list.map { ($0.minX, $0.maxX, $0.minY, $0.maxY) }
        let minX = list.map(\.minX).min()
        let maxX = list.map(\.maxX).max()
        let minY = list.map(\.minY).min()
        let maxY = list.map(\.maxY).max()
        let far = P(x: max(-(minX ?? 0), maxX ?? 0), y: max(-(minY ?? 0), maxY ?? 0))
        let pad = Router.buffer * Router.stretch(far) + Router.step
        nearby = NearbyGrid(
            minX: (minX ?? 0) - pad, maxX: (maxX ?? 0) + pad, minY: (minY ?? 0) - pad, maxY: (maxY ?? 0) + pad,
            step: Router.step)
    }

    /// The areas whose box touches the segment's box.
    private func candidates(_ p: P, _ q: P, pad: Double = 0) -> [Int] {
        let lox = min(p.x, q.x) - pad
        let hix = max(p.x, q.x) + pad
        let loy = min(p.y, q.y) - pad
        let hiy = max(p.y, q.y) + pad
        var out: [Int] = []
        for i in boxes.indices {
            let b = boxes[i]
            if hix >= b.minX && lox <= b.maxX && hiy >= b.minY && loy <= b.maxY { out.append(i) }
        }
        return out
    }

    var isEmpty: Bool { obstacles.isEmpty }

    /// Whether an outline's box meets the region.
    private static func touches(
        _ ring: [Coordinate], _ r: (minLat: Double, maxLat: Double, minLon: Double, maxLon: Double)
    ) -> Bool {
        var lo = (lat: Double.infinity, lon: Double.infinity)
        var hi = (lat: -Double.infinity, lon: -Double.infinity)
        for c in ring {
            lo = (min(lo.lat, c.lat), min(lo.lon, c.lon))
            hi = (max(hi.lat, c.lat), max(hi.lon, c.lon))
        }
        return hi.lat >= r.minLat && lo.lat <= r.maxLat && hi.lon >= r.minLon && lo.lon <= r.maxLon
    }

    // MARK: Geometry

    private func project(_ c: Coordinate) -> P { project(lat: c.lat, lon: c.lon) }
    /// The reference point lies between the home field and Virginia, so every place a leg starts or
    /// ends is on the map.
    private func project(lat: Double, lon: Double) -> P {
        guard let p = projection.point(lat: lat, lon: lon) else {
            preconditionFailure("\(lat), \(lon) is too far from the reference point")
        }
        return P(x: p.x, y: p.y)
    }
    private func coordinate(_ p: P) -> Coordinate { projection.coordinate(x: p.x, y: p.y) }

    fileprivate static func counterClockwise(_ ring: [P]) -> [P] {
        var area = 0.0
        var a = ring[ring.count - 1]
        for b in ring {
            area += a.x * b.y - b.x * a.y
            a = b
        }
        return area < 0 ? ring.reversed() : ring
    }

    fileprivate static func unit(_ p: P) -> P {
        let l = (p.x * p.x + p.y * p.y).squareRoot()
        return l < 1e-12 ? P(x: 0, y: 0) : P(x: p.x / l, y: p.y / l)
    }

    /// Andrew's monotone chain, counter-clockwise.
    fileprivate static func hull(_ points: [P]) -> [P] {
        let pts = points.sorted { $0.x == $1.x ? $0.y < $1.y : $0.x < $1.x }
        if pts.count < 3 { return pts }
        func cross(_ o: P, _ a: P, _ b: P) -> Double { (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x) }
        var lower: [P] = []
        for p in pts {
            while lower.count >= 2 && cross(lower[lower.count - 2], lower[lower.count - 1], p) <= 0 {
                lower.removeLast()
            }
            lower.append(p)
        }
        var upper: [P] = []
        for p in pts.reversed() {
            while upper.count >= 2 && cross(upper[upper.count - 2], upper[upper.count - 1], p) <= 0 {
                upper.removeLast()
            }
            upper.append(p)
        }
        return Array(lower.dropLast() + upper.dropLast())
    }

    private static func inside(_ p: P, _ ring: [P]) -> Bool {
        var result = false
        var j = ring.count - 1
        for i in ring.indices {
            let a = ring[i]
            let b = ring[j]
            if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x {
                result.toggle()
            }
            j = i
        }
        return result
    }

    private static func inside(_ p: P, _ o: Obstacle) -> Bool {
        p.x >= o.minX && p.x <= o.maxX && p.y >= o.minY && p.y <= o.maxY && inside(p, o.ring)
    }

    /// Whether the segment passes through the inside of the area. Both ends are outside it or the
    /// area is exempt for them, so passing through means crossing its boundary; a segment that only
    /// touches a corner does not count. A segment with both ends inside, which crosses nothing, is
    /// caught by its middle.
    private static func blocked(_ p: P, _ q: P, by o: Obstacle) -> Bool {
        if max(p.x, q.x) < o.minX || min(p.x, q.x) > o.maxX || max(p.y, q.y) < o.minY || min(p.y, q.y) > o.maxY {
            return false
        }
        let dx = q.x - p.x
        let dy = q.y - p.y
        if dx * dx + dy * dy < 1e-12 { return false }
        let ring = o.ring
        var j = ring.count - 1
        for i in ring.indices {
            let a = ring[j]
            let b = ring[i]
            j = i
            let ex = b.x - a.x
            let ey = b.y - a.y
            let denom = dx * ey - dy * ex
            if abs(denom) < 1e-12 { continue }
            let t = ((a.x - p.x) * ey - (a.y - p.y) * ex) / denom
            let u = ((a.x - p.x) * dy - (a.y - p.y) * dx) / denom
            if t > 1e-6, t < 1 - 1e-6, u > 1e-6, u < 1 - 1e-6 { return true }
        }
        return inside(P(x: (p.x + q.x) / 2, y: (p.y + q.y) / 2), o)
    }

    // MARK: Distance from areas

    /// The most the map stretches a short distance at `p`, which is straight away from its center.
    fileprivate static func stretch(_ p: P) -> Double {
        1 + (p.x * p.x + p.y * p.y) / (Geo.earthRadiusNM * Geo.earthRadiusNM)
    }

    /// True nautical miles in a short step on the map at `p`. It is stretched the most away from the
    /// center, and by the square root of that across.
    private static func miles(_ dx: Double, _ dy: Double, at p: P) -> Double {
        let stretch = stretch(p)
        let away = unit(p)
        let out = dx * away.x + dy * away.y
        let across2 = max(0, dx * dx + dy * dy - out * out)
        return (out * out / (stretch * stretch) + across2 / stretch).squareRoot()
    }

    /// The buffer as the map draws it at the end of a segment where it is widest.
    private static func pad(_ p: P, _ q: P) -> Double { buffer * max(stretch(p), stretch(q)) }

    /// True nautical miles from a point to an area's edge.
    private static func distance(_ p: P, toEdgeOf o: Obstacle) -> Double {
        var best = Double.infinity
        var step = P(x: .infinity, y: 0)
        var a = o.ring[o.ring.count - 1]
        for b in o.ring {
            let dx = b.x - a.x
            let dy = b.y - a.y
            let length2 = dx * dx + dy * dy
            let t = length2 < 1e-12 ? 0 : max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / length2))
            let ex = a.x + t * dx - p.x
            let ey = a.y + t * dy - p.y
            let d = ex * ex + ey * ey
            if d < best { (best, step) = (d, P(x: ex, y: ey)) }
            a = b
        }
        return miles(step.x, step.y, at: p)
    }

    private func areasNear(_ p: P) -> [NearbyGrid.Near] {
        let column = Int((p.x / Router.step).rounded())
        let row = Int((p.y / Router.step).rounded())
        if let hit = nearby[column, row] { return hit }
        let center = P(x: Double(column) * Router.step, y: Double(row) * Router.step)
        var found: [NearbyGrid.Near] = []
        for i in candidates(center, center, pad: Router.pad(center, center)) where i != frzIndex {
            let o = obstacles[i]
            let d = Router.inside(center, o) ? 0 : Router.distance(center, toEdgeOf: o)
            if d < Router.buffer { found.append((i, d)) }
        }
        nearby[column, row] = found
        return found
    }

    /// What the parts of a segment inside the buffer add to its length. Stops adding up at `limit`,
    /// past which the segment is no use. The areas it is close to are added to `areas`, if given.
    private func penalty(
        _ p: P, _ q: P, exempt: Set<Int>, limit: Double = .infinity, areas: UnsafeMutablePointer<Set<Int>>? = nil
    ) -> Double {
        let dx = q.x - p.x
        let dy = q.y - p.y
        let length = (dx * dx + dy * dy).squareRoot()
        let count = max(1, Int((length / Router.step).rounded(.up)))
        var total = 0.0
        for k in 0..<count {
            let t = (Double(k) + 0.5) / Double(count)
            var closest = Router.buffer
            for near in areasNear(P(x: p.x + dx * t, y: p.y + dy * t)) where !exempt.contains(near.area) {
                areas?.pointee.insert(near.area)
                closest = min(closest, near.nm)
            }
            if closest < Router.buffer {
                total += Router.penaltyWeight * (2 - closest / Router.buffer) * length / Double(count)
                if total > limit { break }
            }
        }
        return total
    }

    /// The areas a finished path comes inside the buffer of without entering.
    private func nearAreas(_ points: [P], exempt: Set<Int>, crossed: [String]) -> [NearArea] {
        var closest: [String: Double] = [:]
        for k in 1..<points.count {
            let p = points[k - 1]
            let q = points[k]
            for i in candidates(p, q, pad: Router.pad(p, q)) where i != frzIndex && !exempt.contains(i) {
                let o = obstacles[i]
                // Two segments that do not cross are closest at one of their four ends.
                var d = min(Router.distance(p, toEdgeOf: o), Router.distance(q, toEdgeOf: o))
                let dx = q.x - p.x
                let dy = q.y - p.y
                let length2 = dx * dx + dy * dy
                for c in o.ring {
                    let t = length2 < 1e-12 ? 0 : max(0, min(1, ((c.x - p.x) * dx + (c.y - p.y) * dy) / length2))
                    let ex = p.x + t * dx - c.x
                    let ey = p.y + t * dy - c.y
                    d = min(d, Router.miles(ex, ey, at: c))
                }
                // A quarter mile short is within what the outlines are simplified by.
                guard d < Router.buffer - 0.25 else { continue }
                for name in o.names where !crossed.contains(name) { closest[name] = min(d, closest[name] ?? d) }
            }
        }
        return closest.sorted { $0.key < $1.key }.map { NearArea(name: $0.key, nm: $0.value) }
    }

    // MARK: Routes

    /// The route for one leg, from `a` to `b`. Answers are kept, so asking again costs nothing.
    func route(from a: RoutePoint, to b: RoutePoint) -> RoutedLeg {
        // A field inside the FRZ leaves one way and comes back another, so its legs are kept by
        // direction. Every other leg is the same route flown backwards.
        let directed = frz.map { $0.exits[a.id] != nil || $0.exits[b.id] != nil } ?? false
        let forward = directed || a.id <= b.id
        let key = directed ? "\(a.id)>\(b.id)" : forward ? "\(a.id)|\(b.id)" : "\(b.id)|\(a.id)"
        lock.lock()
        defer { lock.unlock() }
        if let hit = cache[key] { return forward ? hit : hit.reversed() }
        let leg = forward ? compute(a, b) : compute(b, a)
        cache[key] = leg
        return forward ? leg : leg.reversed()
    }

    private func straight(_ a: Located, _ b: Located) -> RoutedLeg {
        RoutedLeg(nm: Geo.nm(a, b), via: [], avoids: [], crosses: [])
    }

    private func compute(_ a: RoutePoint, _ b: RoutePoint) -> RoutedLeg {
        let found = path(a, b)
        let flat =
            [project(lat: a.lat, lon: a.lon)] + found.via.map(project) + [project(lat: b.lat, lon: b.lon)]
        let exempt = containing(flat[0]).union(containing(flat[flat.count - 1]))
        let leg = RoutedLeg(
            nm: found.nm, via: found.via, avoids: found.avoids, crosses: found.crosses,
            near: nearAreas(flat, exempt: exempt, crossed: found.crosses))
        guard let frz else { return leg }
        let points = [Coordinate(lat: a.lat, lon: a.lon)] + leg.via + [Coordinate(lat: b.lat, lon: b.lon)]
        let passage = frz.passage(along: points)
        // A leg in the zone says so; "Around DC FRZ" beside it would contradict that.
        let avoids = passage == nil ? leg.avoids : leg.avoids.filter { $0 != "DC FRZ" }
        return RoutedLeg(
            nm: leg.nm, via: leg.via, avoids: avoids, crosses: leg.crosses, frz: passage,
            sfra: frz.sfraPassage(along: points), near: leg.near)
    }

    private func path(_ a: RoutePoint, _ b: RoutePoint) -> RoutedLeg {
        if obstacles.isEmpty { return straight(a, b) }
        let pa = project(lat: a.lat, lon: a.lon)
        let pb = project(lat: b.lat, lon: b.lon)
        if let frz, let frzIndex {
            let o = obstacles[frzIndex]
            let aIn = Router.inside(pa, o)
            let bIn = Router.inside(pb, o)
            if aIn, !bIn, let exit = frz.exits[a.id], let leg = leaving(home: a, other: b, exit: exit, frz: frz) {
                return leg
            }
            if bIn, !aIn {
                if let arrival = frz.arrivals[b.id], let leg = arriving(home: b, other: a, by: arrival) { return leg }
                if let exit = frz.exits[b.id], let leg = leaving(home: b, other: a, exit: exit, frz: frz) {
                    return leg.reversed()
                }
            }
        }
        // Most legs meet no area at all, and need nothing more than the straight line.
        if candidates(pa, pb, pad: Router.pad(pa, pb)).isEmpty { return straight(a, b) }
        return solve(a, pa, b, pb)
    }

    /// Into the FRZ from `other`, round the zone to the arrival point and then straight in to `home`.
    private func arriving(home: RoutePoint, other: RoutePoint, by arrival: Coordinate) -> RoutedLeg? {
        let ph = project(lat: home.lat, lon: home.lon)
        let pa = project(arrival)
        // The last stretch is inside the zone the field is in, so only other areas count.
        let exempt = containing(ph).union(containing(pa))
        if candidates(pa, ph).contains(where: { !exempt.contains($0) && Router.blocked(pa, ph, by: obstacles[$0]) }) {
            return nil
        }
        let point = RoutePoint(id: "arrival", lat: arrival.lat, lon: arrival.lon)
        let po = project(lat: other.lat, lon: other.lon)
        let rest =
            candidates(po, pa, pad: Router.pad(po, pa)).isEmpty ? straight(other, point) : solve(other, po, point, pa)
        return RoutedLeg(
            nm: rest.nm + Geo.nm(arrival, home), via: rest.via + [arrival], avoids: rest.avoids, crosses: rest.crosses)
    }

    /// Out of the FRZ by the exit, then round it. `home` is the end inside the zone.
    private func leaving(home: RoutePoint, other: RoutePoint, exit: [Coordinate], frz: FlightRestrictedZone)
        -> RoutedLeg?
    {
        guard let frzIndex else { return nil }
        let zone = obstacles[frzIndex]
        let center = project(frz.center)
        let ph = project(lat: home.lat, lon: home.lon)
        var exits: [(c: Coordinate, cost: Double)] = []
        for g in exit {
            let p = project(g)
            let out = Router.unit(P(x: p.x - center.x, y: p.y - center.y))
            let pushed = P(x: p.x + out.x * Router.margin, y: p.y + out.y * Router.margin)
            if Router.inside(pushed, zone) { continue }
            let c = coordinate(pushed)
            exits.append((c, Geo.nm(home, c) + Geo.nm(c, other)))
        }
        var best: RoutedLeg?
        for cand in exits.sorted(by: { $0.cost < $1.cost }).prefix(4) {
            let pg = project(cand.c)
            // Home to the exit stays inside the zone it is based in, so only other areas count.
            let exempt = containing(ph).union(containing(pg))
            if candidates(ph, pg).contains(where: { !exempt.contains($0) && Router.blocked(ph, pg, by: obstacles[$0]) })
            {
                continue
            }
            let g = RoutePoint(id: "exit", lat: cand.c.lat, lon: cand.c.lon)
            let rest = solve(g, pg, other, project(lat: other.lat, lon: other.lon))
            let total = Geo.nm(home, cand.c) + rest.nm
            if best == nil || total < best!.nm {
                best = RoutedLeg(
                    nm: total, via: [cand.c] + rest.via, avoids: rest.avoids, crosses: rest.crosses)
            }
        }
        return best
    }

    private func containing(_ p: P) -> Set<Int> {
        var out = Set<Int>()
        for i in boxes.indices {
            let b = boxes[i]
            if p.x >= b.minX && p.x <= b.maxX && p.y >= b.minY && p.y <= b.maxY && Router.inside(p, obstacles[i].ring) {
                out.insert(i)
            }
        }
        return out
    }

    /// The areas a path flown from `a` through `via` to `b` passes through, other than the ones
    /// either end stands in. For a route the router made, the same as its `crosses`.
    func crossed(from a: RoutePoint, via: [Coordinate], to b: RoutePoint) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        let points = [project(lat: a.lat, lon: a.lon)] + via.map(project) + [project(lat: b.lat, lon: b.lon)]
        let exempt = containing(points[0]).union(containing(points[points.count - 1]))
        var hit = Set<Int>()
        for k in 1..<points.count {
            for i in candidates(points[k - 1], points[k])
            where !exempt.contains(i) && Router.blocked(points[k - 1], points[k], by: obstacles[i]) {
                hit.insert(i)
            }
        }
        return names(hit)
    }

    private func solve(_ a: RoutePoint, _ pa: P, _ b: RoutePoint, _ pb: P) -> RoutedLeg {
        // A field inside an area is exempt from that area: the pilot has to take off and land there.
        let exempt = containing(pa).union(containing(pb))
        var active = Set<Int>()
        var path = [pa, pb]
        var entered = Set<Int>()
        var forced: Set<Int>?
        var owners = Set<Int>()
        var search = Search.corners
        // Each round takes in at least one more area, so this ends.
        while true {
            entered = []
            var close = Set<Int>()
            for k in 1..<path.count {
                for i in candidates(path[k - 1], path[k])
                where !exempt.contains(i) && Router.blocked(path[k - 1], path[k], by: obstacles[i]) {
                    entered.insert(i)
                }
                _ = penalty(path[k - 1], path[k], exempt: exempt, areas: &close)
            }
            let hits = entered.union(close)
            if forced == nil { forced = hits }
            let fresh = hits.subtracting(active)
            if fresh.isEmpty { break }
            active.formUnion(fresh)
            var next = shortest(pa, pb, avoiding: active, exempt: exempt, search)
            // More areas never open a way that fewer had closed, so a wider search stays on.
            while next == nil, let wider = search.wider {
                search = wider
                next = shortest(pa, pb, avoiding: active, exempt: exempt, search)
            }
            path = next?.points ?? [pa, pb]
            owners = next?.owners ?? []
        }
        let via = path.dropFirst().dropLast().map(coordinate)
        var nm = 0.0
        var previous: Located = a
        for c in via {
            nm += Geo.nm(previous, c)
            previous = c
        }
        nm += Geo.nm(previous, b)
        let detour = path.count > 2
        return RoutedLeg(
            nm: nm, via: via,
            avoids: detour ? names((forced ?? []).union(owners).subtracting(entered)) : [], crosses: names(entered))
    }

    /// How hard `shortest` looks. Few legs need more than the first.
    private enum Search {
        /// Bends at the corners of each area's convex hull.
        case corners
        /// Bends at every outward corner, to get out of a hollow in an area.
        case pockets
        /// The same, and an area may be crossed, at a cost far above any way round.
        case crossing

        var wider: Search? {
            switch self {
            case .corners: .pockets
            case .pockets: .crossing
            case .crossing: nil
            }
        }
    }

    private func names(_ set: Set<Int>) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for i in set.sorted() {
            for n in obstacles[i].names where seen.insert(n).inserted { out.append(n) }
        }
        return out.sorted()
    }

    /// Dijkstra over the two ends and the pushed-out corners of the areas in `blocking`. A segment
    /// costs its length plus its penalty for flying close to areas.
    private func shortest(
        _ pa: P, _ pb: P, avoiding blocking: Set<Int>, exempt: Set<Int>, _ search: Search
    ) -> (points: [P], owners: Set<Int>)? {
        let order = blocking.sorted()
        let list = order.map { obstacles[$0] }
        var nodes = [pa, pb]
        var ownerOfNode = [-1, -1]
        for (k, o) in list.enumerated() {
            // The FRZ is flown round at its edge.
            for bend in order[k] == frzIndex ? [Router.margin] : Router.bends {
                for c in o.corners(margin: bend, pockets: search != .corners)
                where !list.contains(where: { Router.inside(c, $0) }) {
                    nodes.append(c)
                    ownerOfNode.append(order[k])
                }
            }
        }
        func length(_ p: P, _ q: P) -> Double { ((p.x - q.x) * (p.x - q.x) + (p.y - q.y) * (p.y - q.y)).squareRoot() }
        /// What crossing areas adds to a segment. Infinite when it may not be flown.
        func crossing(_ p: P, _ q: P) -> Double {
            if search != .crossing { return list.contains { Router.blocked(p, q, by: $0) } ? .infinity : 0 }
            var total = 0.0
            for o in list where Router.blocked(p, q, by: o) { total += o.crossingCost }
            return total
        }
        let n = nodes.count
        var dist = [Double](repeating: .infinity, count: n)
        var from = [Int](repeating: -1, count: n)
        var done = [Bool](repeating: false, count: n)
        dist[0] = 0
        // The nodes with the least cost so far plus straight line to go are tried first (A*), which
        // never overstates what is left, since penalties only add.
        let remaining = nodes.map { length($0, pb) }
        for _ in 0..<n {
            var u = -1
            for i in 0..<n where !done[i] && (u < 0 || dist[i] + remaining[i] < dist[u] + remaining[u]) { u = i }
            if u < 0 || dist[u] == .infinity { break }
            if u == 1 { break }
            done[u] = true
            for v in 0..<n where !done[v] {
                let d = length(nodes[u], nodes[v])
                // Penalties are the slow part, so a segment too long to help is not measured.
                let best = min(dist[v], dist[1] - remaining[v])
                if dist[u] + d < best {
                    let toll = crossing(nodes[u], nodes[v])
                    if dist[u] + d + toll >= best { continue }
                    let room = dist[v] - dist[u] - d - toll
                    let cost = dist[u] + d + toll + penalty(nodes[u], nodes[v], exempt: exempt, limit: room)
                    if cost < dist[v] {
                        dist[v] = cost
                        from[v] = u
                    }
                }
            }
        }
        if dist[1] == .infinity { return nil }
        var out: [P] = []
        var owners = Set<Int>()
        var at = 1
        while at >= 0 {
            out.append(nodes[at])
            if ownerOfNode[at] >= 0 { owners.insert(ownerOfNode[at]) }
            at = from[at]
        }
        return (out.reversed(), owners)
    }
}

/// What is near each square of a grid, kept as it is asked for. Routing reads it for every mile of
/// every segment it tries, which a dictionary is too slow for. Squares are kept in pages of 64 by 64,
/// made when first written, since most of a country-wide map is never looked at.
private struct NearbyGrid {
    typealias Near = (area: Int, nm: Double)
    private static let shift = 6
    private static let mask = (1 << shift) - 1

    private let column0: Int
    private let row0: Int
    private let columns: Int
    private let rows: Int
    /// For each page, where its squares start in `squares`, or -1.
    private var pages: [Int]
    private let pagesAcross: Int
    /// For each square of a page, its place in `lists`, or -1 when it has not been asked for.
    private var squares: [Int32] = []
    /// The first is empty, for every square with nothing near it.
    private var lists: [[Near]] = [[]]

    init(minX: Double, maxX: Double, minY: Double, maxY: Double, step: Double) {
        column0 = Int((minX / step).rounded(.down))
        row0 = Int((minY / step).rounded(.down))
        columns = Int((maxX / step).rounded(.up)) - column0 + 1
        rows = Int((maxY / step).rounded(.up)) - row0 + 1
        pagesAcross = (columns >> Self.shift) + 1
        pages = Array(repeating: -1, count: pagesAcross * ((rows >> Self.shift) + 1))
    }

    /// Nil when the square has not been asked for. A square off the grid has nothing near it.
    subscript(column: Int, row: Int) -> [Near]? {
        get {
            let c = column - column0
            let r = row - row0
            guard c >= 0, r >= 0, c < columns, r < rows else { return lists[0] }
            let page = pages[(r >> Self.shift) * pagesAcross + (c >> Self.shift)]
            if page < 0 { return nil }
            let kept = squares[page + ((r & Self.mask) << Self.shift) + (c & Self.mask)]
            return kept < 0 ? nil : lists[Int(kept)]
        }
        set {
            let c = column - column0
            let r = row - row0
            guard let newValue, c >= 0, r >= 0, c < columns, r < rows else { return }
            let index = (r >> Self.shift) * pagesAcross + (c >> Self.shift)
            if pages[index] < 0 {
                pages[index] = squares.count
                squares.append(contentsOf: repeatElement(-1, count: 1 << (2 * Self.shift)))
            }
            let square = pages[index] + ((r & Self.mask) << Self.shift) + (c & Self.mask)
            if newValue.isEmpty {
                squares[square] = 0
            } else {
                squares[square] = Int32(lists.count)
                lists.append(newValue)
            }
        }
    }
}

/// A flat map on which every great circle is a straight line, in nautical miles from its center.
/// Distances stretch away from the center, by 2% at 500 nm.
struct Gnomonic: Sendable {
    private let sinLat: Double
    private let cosLat: Double
    private let lon0: Double

    init(lat: Double, lon: Double) {
        sinLat = sin(Geo.rad(lat))
        cosLat = cos(Geo.rad(lat))
        lon0 = Geo.rad(lon)
    }

    /// Nil for a place near or past the horizon, 80° or more from the center.
    func point(lat: Double, lon: Double) -> (x: Double, y: Double)? {
        let phi = Geo.rad(lat)
        let dLon = Geo.rad(lon) - lon0
        let c = sinLat * sin(phi) + cosLat * cos(phi) * cos(dLon)
        guard c > 0.17 else { return nil }
        return (
            Geo.earthRadiusNM * cos(phi) * sin(dLon) / c,
            Geo.earthRadiusNM * (cosLat * sin(phi) - sinLat * cos(phi) * cos(dLon)) / c
        )
    }

    func coordinate(x: Double, y: Double) -> Coordinate {
        let x = x / Geo.earthRadiusNM
        let y = y / Geo.earthRadiusNM
        // The place's direction from the center of the earth, turned back by the center's latitude.
        let up = sinLat + y * cosLat
        let out = cosLat - y * sinLat
        let lat = atan2(up, (out * out + x * x).squareRoot())
        let lon = (lon0 + atan2(x, out)) * 180 / .pi
        return Coordinate(lat: lat * 180 / .pi, lon: lon > 180 ? lon - 360 : lon < -180 ? lon + 360 : lon)
    }
}
