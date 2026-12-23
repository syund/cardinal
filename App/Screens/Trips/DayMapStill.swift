// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import MapKit
import SwiftUI

/// A day's map in a list: the map as a picture, with the airspace, the route and the pins drawn
/// over it in the theme's colors. Until the picture for its size and appearance is ready, a blurred
/// stand-in lies under them and then fades away; what is drawn over the map is in its final place
/// from the first frame, so only the base map comes into focus.
struct DayMapStill: View {
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    let plan: DayMapPlan
    var snapshots = DayMapSnapshots.shared
    /// The last picture that came for this card. The store tells no view when it gains a picture, so
    /// setting this is what draws the card again, and `body` has to read it every time: SwiftUI
    /// follows only the state a view has read.
    @State private var arrived: (key: DayMapSnapshots.Key, picture: DayMapSnapshots.Picture)?

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let key = DayMapSnapshots.Key(
                region: plan.region, size: size, scale: displayScale, isDark: colorScheme == .dark)
            let arrived = arrived
            let ready = arrived?.key == key ? arrived?.picture : snapshots.cached(key)
            let other = ready == nil ? snapshots.standIn(for: key) ?? arrived?.picture : nil
            let placing = ready?.placing ?? MapPlacing(region: plan.region, size: size)
            ZStack {
                if let ready { Image(uiImage: ready.image).resizable().transition(.identity) }
                if ready == nil {
                    ZStack {
                        palette.card
                        if let other {
                            StandIn(picture: other, placing: placing)
                            // The other appearance's map would glare, so it is toned to the card.
                            if other.isDark != key.isDark { palette.card.opacity(0.6) }
                        }
                    }
                    .transition(.asymmetric(insertion: .identity, removal: .opacity))
                    // A view on its way out drops behind the others unless its place is given.
                    .zIndex(1)
                }
                StillOverlay(plan: plan, placing: placing).zIndex(2)
            }
            .animation(.easeOut(duration: 0.25), value: ready != nil)
            .task(id: key) { await load(key, showsStandIn: ready == nil && other != nil) }
        }
        .accessibilityHidden(true)
    }

    /// Fetches the card's own picture. `showsStandIn` says whether the card shows another map meanwhile.
    private func load(_ key: DayMapSnapshots.Key, showsStandIn: Bool) async {
        guard key.size.width > 0, key.size.height > 0 else { return }
        // While a rotation or fold animates, the card passes through sizes it will not keep. With a
        // map on screen already, a new size has to hold before its picture is made.
        if showsStandIn, !snapshots.hasSeen(key.size) {
            try? await Task.sleep(for: .milliseconds(300))
            if Task.isCancelled { return }
        }
        snapshots.saw(key.size)
        // With no connection a map can fail, so it is tried again for as long as the card shows.
        var pause = 1.0
        while !Task.isCancelled {
            if let picture = await snapshots.snapshot(key) {
                if !Task.isCancelled { arrived = (key, picture) }
                return
            }
            try? await Task.sleep(for: .seconds(pause))
            pause = min(pause * 2, 30)
        }
    }
}

/// Another picture of the map or of a wider area, blurred, laid so its places fall where the card's own picture will
/// put them. Where it does not reach, the same picture scaled up fills in.
private struct StandIn: View {
    let picture: DayMapSnapshots.Picture
    let placing: MapPlacing

    var body: some View {
        let frame = placing.frame(of: picture.placing)
        let image = Image(uiImage: picture.image).resizable()
        ZStack {
            image.scaledToFill().frame(width: placing.size.width, height: placing.size.height)
            image.frame(width: frame.width, height: frame.height).position(x: frame.midX, y: frame.midY)
        }
        .frame(width: placing.size.width, height: placing.size.height)
        .clipped()
        .blur(radius: 5, opaque: true)
        .clipped()
    }
}

/// Puts the map's key in the corner where it covers the fewest pins, the top left if it can. The
/// bottom left belongs to the Apple Maps mark.
private struct ClearCorner: Layout {
    let pins: [CGPoint]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for view in subviews {
            let size = view.sizeThatFits(ProposedViewSize(bounds.size))
            let right = bounds.width - size.width
            let corners = [
                CGPoint.zero, CGPoint(x: right, y: 0), CGPoint(x: right, y: bounds.height - size.height),
            ]
            func covered(_ corner: CGPoint) -> Int {
                // A pin's own half width counts as covered too.
                let box = CGRect(origin: corner, size: size).insetBy(dx: -7, dy: -7)
                return pins.count(where: box.contains)
            }
            let best = corners.min { covered($0) < covered($1) } ?? .zero
            view.place(
                at: CGPoint(x: bounds.minX + best.x, y: bounds.minY + best.y), proposal: ProposedViewSize(size))
        }
    }
}

/// What goes over a day's base map: the airspace, the route, the pins and the key.
private struct StillOverlay: View {
    @Environment(\.palette) private var palette
    /// How much larger than at the default text size the names are, for the room they need.
    @ScaledMetric(relativeTo: .caption2) private var textScale = 1.0
    let plan: DayMapPlan
    let placing: MapPlacing

    var body: some View {
        let named = namedPins
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in draw(in: &context) }
            ForEach(plan.pins) { pin in
                PinMark(stamped: pin.stamped, symbol: pin.symbol)
                    .overlay {
                        if named.contains(pin.id) {
                            Text(pin.label).font(.caption2.weight(.semibold)).foregroundStyle(palette.ink)
                                .fixedSize()
                                .shadow(color: palette.card, radius: 1).shadow(color: palette.card, radius: 1)
                                .offset(y: Self.pinSize(pin) / 2 + 8)
                        }
                    }
                    .position(placing.point(for: pin.coordinate))
            }
            ClearCorner(pins: plan.pins.map { placing.point(for: $0.coordinate) }) {
                MapKeyView(key: plan.key(in: placing.shown)).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
        }
        .frame(width: placing.size.width, height: placing.size.height)
    }

    private static func pinSize(_ pin: StampPin) -> CGFloat { pin.symbol == nil ? 14 : 26 }

    /// The pins whose names fit: like the live map, a name that would land on another name or on a
    /// pin is left off, and the first stops of the day win.
    private var namedPins: Set<String> {
        let dots = plan.pins.map { pin -> CGRect in
            let side = Self.pinSize(pin)
            let at = placing.point(for: pin.coordinate)
            return CGRect(x: at.x - side / 2, y: at.y - side / 2, width: side, height: side)
        }
        var taken: [CGRect] = []
        var named = Set<String>()
        for (pin, dot) in zip(plan.pins, dots) {
            let width = Double(pin.label.count) * 6.8 * textScale
            let name = CGRect(x: dot.midX - width / 2, y: dot.maxY + 1, width: width, height: 13 * textScale)
            let others = dots.filter { $0 != dot }
            if (taken + others).contains(where: { $0.intersects(name) }) { continue }
            taken.append(name)
            named.insert(pin.id)
        }
        return named
    }

    private func draw(in context: inout GraphicsContext) {
        func path(_ ring: [CLLocationCoordinate2D]) -> Path {
            var path = Path()
            for (i, c) in ring.enumerated() {
                let p = placing.point(for: c)
                i == 0 ? path.move(to: p) : path.addLine(to: p)
            }
            path.closeSubpath()
            return path
        }
        let style = DayMapStyle(span: plan.region.span.latitudeDelta)
        let round = StrokeStyle(lineWidth: style.outlineWidth, lineJoin: .round)
        if let sfra = plan.sfra {
            var tint = path(sfra.outline)
            tint.addPath(path(sfra.hole))
            context.fill(
                tint, with: .color(DayMapStyle.sfraTint(palette)), style: FillStyle(eoFill: true))
            context.stroke(
                path(sfra.outline), with: .color(DayMapStyle.sfraBand(palette)),
                style: StrokeStyle(lineWidth: style.outlineWidth * 3, lineJoin: .round))
        }
        for zone in plan.zones {
            if zone.isMOA {
                context.fill(path(zone.ring), with: .color(palette.secondary.opacity(0.18)))
            } else {
                context.fill(path(zone.ring), with: .color(palette.accent.opacity(0.18)))
                context.stroke(path(zone.ring), with: .color(palette.accent), style: round)
            }
        }
        // Dashes are made in screen points for the picture's own scale, along every edge it shows.
        if placing.pointsPerMapPoint > 0 {
            for dash in DayMapPlan.dashes(
                zones: plan.zones, visible: placing.shown, mapPointsPerPoint: 1 / placing.pointsPerMapPoint,
                dash: style.dash, gap: style.gap)
            {
                var line = Path()
                line.move(to: placing.point(for: dash.ends[0]))
                line.addLine(to: placing.point(for: dash.ends[1]))
                context.stroke(line, with: .color(palette.secondary), lineWidth: style.outlineWidth)
            }
        }
        var route = Path()
        for (i, c) in plan.flownLine.enumerated() {
            let p = placing.point(for: c)
            i == 0 ? route.move(to: p) : route.addLine(to: p)
        }
        context.stroke(
            route, with: .color(palette.ink.opacity(0.6)),
            style: StrokeStyle(lineWidth: 2, lineJoin: .round))
    }
}
