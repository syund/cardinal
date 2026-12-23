// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// One flying day: a card with its totals, map and route, then its legs, which stay folded away
/// until the pilot asks for them.
struct DayPlanSection: View {
    let day: DayReport
    let hasForeFlight: Bool
    let onScreen: OnScreenRows<String>
    /// The days whose legs are showing, kept by the screen so scrolling a day away doesn't fold it.
    @Binding var legsShown: Set<Int>
    /// Set to this day to open its map full screen.
    @Binding var mapDay: MapDay?

    var body: some View {
        let open = legsShown.contains(day.number)
        Section {
            DayCard(day: day, hasForeFlight: hasForeFlight, mapDay: $mapDay).tracked("day-\(day.number)", in: onScreen)
                .themedRow()
            Button(action: toggle) {
                RowLabel(title: open ? "Hide legs" : "Show legs", icon: open ? "chevron.up" : "chevron.down")
            }
            .accessibilityLabel(open ? "Hide day \(day.number)'s legs" : "Show day \(day.number)'s legs")
            .accessibilityIdentifier("legs-\(day.number)")
            .themedRow()
            if open {
                ForEach(Array(day.legs.enumerated()), id: \.offset) { _, leg in
                    LegRow(leg: leg, day: day).themedRow()
                }
            }
        }
    }

    private func toggle() {
        withAnimation {
            if !legsShown.insert(day.number).inserted { legsShown.remove(day.number) }
        }
    }
}

/// A day's totals and route, with its map above the route on a phone and beside it where there
/// is room.
private struct DayCard: View {
    @Environment(UnitSettings.self) private var units
    @Environment(\.palette) private var palette
    let day: DayReport
    let hasForeFlight: Bool
    @Binding var mapDay: MapDay?

    var body: some View {
        let plan = DayMapPlan(day: day, crew: day.crew, airspace: .standard, rules: day.rules)
        let map = Button {
            mapDay = MapDay(id: day.number)
        } label: {
            DayMap(plan: plan).overlay(Color.clear.contentShape(.rect))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Map of day \(day.number)")
        .accessibilityHint("Opens it full screen")
        .accessibilityIdentifier("map-\(day.number)")
        DayCardLayout {
            VStack(alignment: .leading, spacing: 4) { totals }
            map
            VStack(alignment: .leading, spacing: 4) { route }
        }
    }

    @ViewBuilder private var totals: some View {
        let d = day
        Group {
            if d.day.closes {
                Text("Day \(d.number) · \(d.day.stops.count) stops · finishes at \(d.day.end.id)")
            } else {
                Text("Day \(d.number) · \(d.day.stops.count) stops · night stop \(d.day.end.id)")
            }
        }
        .font(.headline)
        Text(
            "\(units.distance(nm: d.distanceNM)) · \(PlanFormat.hoursMinutes(d.airborneMinutes)) airborne · \(PlanFormat.hoursMinutes(d.elapsedMinutes)) elapsed · ~\(units.fuel(gallons: d.gallons))"
        )
        .font(.caption).foregroundStyle(palette.inkSecondary)
        if let wind = windLine(d.wind) {
            IconText(wind, icon: "wind").font(.caption).foregroundStyle(palette.inkSecondary)
        }
        // The legs are folded away at first, so what a pilot must act on shows here too.
        ForEach(cautions, id: \.self) { area in
            IconText(AirspaceText.under(area, units), icon: "exclamationmark.triangle")
                .font(.caption).foregroundStyle(palette.warning)
        }
        let crossed = Set(d.legs.flatMap(\.crosses)).sorted()
        if !crossed.isEmpty {
            IconText(AirspaceText.crosses(crossed), icon: "exclamationmark.triangle")
                .font(.caption).foregroundStyle(palette.warning)
        }
    }

    private var cautions: [OverheadArea] {
        var seen = Set<OverheadArea>()
        return day.legs.flatMap(\.under).filter { $0.isCaution && seen.insert($0).inserted }
    }

    private func windLine(_ note: WindNote) -> LocalizedStringKey? {
        switch note {
        case .notPlanned: nil
        case .used(let w):
            "Wind \(degrees(w)) at \(units.speed(knots: w.knots))"
        case .partly(let w):
            "Wind \(degrees(w)) at \(units.speed(knots: w.knots)). The forecast ends during the day."
        case .beyondForecast: "No wind forecast"
        }
    }

    private func degrees(_ w: Wind) -> String { String(format: "%03.0f°", w.fromDegrees) }

    @ViewBuilder private var route: some View {
        Text(day.route.joined(separator: " "))
            .font(.subheadline.monospaced().weight(.semibold)).lineSpacing(4).textSelection(.enabled)
        ViewThatFits(in: .horizontal) {
            HStack { RouteButtons(day: day, hasForeFlight: hasForeFlight) }
            VStack(alignment: .leading) { RouteButtons(day: day, hasForeFlight: hasForeFlight) }
        }
    }
}

/// A day card's totals, map and route: the map between the totals and the route, or beside them
/// once the card is wide enough. The choice is made from the width the card is offered, in the
/// same pass that sizes it, so the map is never laid out at one size and then another.
struct DayCardLayout: Layout {
    /// Beside the text, the map gets whatever the text column leaves, which needs to be about as
    /// wide as the column itself.
    static let besideWidth: CGFloat = 620
    static let textWidth: CGFloat = 300
    static let mapHeight: CGFloat = 170
    static let spacing: CGFloat = 16
    /// Between the totals, the map and the route when they are stacked.
    private static let gap: CGFloat = 8

    private struct Frames {
        var totals: CGRect
        var map: CGRect
        var route: CGRect
        var size: CGSize
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        frames(width: proposal.width ?? Self.besideWidth - 1, subviews: subviews)?.size ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let f = frames(width: bounds.width, subviews: subviews) else { return }
        for (view, frame) in zip(subviews, [f.totals, f.map, f.route]) {
            view.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), anchor: .topLeading,
                proposal: ProposedViewSize(frame.size))
        }
    }

    private func frames(width: CGFloat, subviews: Subviews) -> Frames? {
        guard subviews.count == 3 else { return nil }
        func height(_ view: LayoutSubview, _ w: CGFloat) -> CGFloat {
            view.sizeThatFits(ProposedViewSize(width: w, height: nil)).height
        }
        if width >= Self.besideWidth {
            let text = Self.textWidth
            let totals = height(subviews[0], text)
            let route = height(subviews[2], text)
            let mapWidth = width - text - Self.spacing
            return Frames(
                totals: CGRect(x: 0, y: 0, width: text, height: totals),
                map: CGRect(x: text + Self.spacing, y: 0, width: mapWidth, height: Self.mapHeight),
                route: CGRect(x: 0, y: totals + 4, width: text, height: route),
                size: CGSize(width: width, height: max(totals + 4 + route, Self.mapHeight)))
        }
        let totals = height(subviews[0], width)
        let route = height(subviews[2], width)
        let mapTop = totals + Self.gap
        let routeTop = mapTop + Self.mapHeight + Self.gap
        return Frames(
            totals: CGRect(x: 0, y: 0, width: width, height: totals),
            map: CGRect(x: 0, y: mapTop, width: width, height: Self.mapHeight),
            route: CGRect(x: 0, y: routeTop, width: width, height: route),
            size: CGSize(width: width, height: routeTop + route))
    }
}

/// One leg of a day: where it goes, how far, and what it stamps.
private struct LegRow: View {
    @Environment(UnitSettings.self) private var units
    @Environment(\.palette) private var palette
    let leg: Leg
    let day: DayReport

    var body: some View {
        let multi = day.crew.count > 1
        VStack(alignment: .leading, spacing: 2) {
            let route = Text("\(leg.from.id) → \(leg.to.id)").font(.subheadline.monospaced().weight(.semibold))
            let time = Text(legFigures)
                .font(.caption).foregroundStyle(palette.inkSecondary)
            ViewThatFits(in: .horizontal) {
                HStack {
                    route
                    Spacer()
                    time
                }
                VStack(alignment: .leading, spacing: 2) {
                    route
                    time
                }
            }
            Text(leg.isReturn ? "home" : leg.to.name).font(.caption).foregroundStyle(palette.inkSecondary)
            airspaceNotes
            if !leg.isReturn {
                if multi {
                    if leg.earnsStamp {
                        let names = day.crew.filter { leg.neededBy.contains($0.id) }.map(\.name)
                        Group {
                            if names.isEmpty {
                                Text("Counts for no one")
                            } else {
                                Text("Counts for \(names.formatted(.list(type: .and)))")
                            }
                        }
                        .font(.caption).foregroundStyle(palette.secondary)
                    }
                } else if let n = leg.newStampNumber {
                    Text("Stamp #\(n)").font(.caption).foregroundStyle(palette.secondary)
                } else if leg.earnsStamp {
                    Text("Already stamped").font(.caption).foregroundStyle(palette.inkSecondary)
                }
                ForEach(day.museums[leg.to.id] ?? [], id: \.museum.id) { m in
                    Label(
                        "\(m.museum.name) — \(([m.hop(units)] + m.caveats).joined(separator: " · "))",
                        systemImage: "building.columns"
                    )
                    .font(.caption).foregroundStyle(palette.accent)
                }
            }
        }
    }

    /// "56 nm · 31 min", with the wind along the leg when the plan has wind.
    private var legFigures: String {
        var parts = [units.distance(nm: leg.nm), PlanFormat.hoursMinutes(leg.minutes)]
        if let h = leg.headwind {
            if abs(h) >= 1 { parts.append(units.headwind(knots: h)) }
        } else if case .partly = day.wind {
            parts.append(String(localized: "no wind forecast"))
        }
        return parts.joined(separator: " · ")
    }

    /// Where a leg leaves the straight line, and why.
    @ViewBuilder private var airspaceNotes: some View {
        ForEach(leg.avoids, id: \.self) { area in
            IconText("Around \(area)", icon: "arrow.triangle.turn.up.right.diamond")
                .font(.caption).foregroundStyle(palette.inkSecondary)
        }
        ForEach(leg.near, id: \.self) { area in
            IconText(
                // Rounded up, so a close pass never reads as none at all.
                "Passes within \(units.distance(nm: max(1, area.nm.rounded(.up)))) of \(area.name).",
                icon: "arrow.left.and.right"
            )
            .font(.caption).foregroundStyle(palette.inkSecondary)
        }
        if !leg.via.isEmpty {
            Text("via \(leg.via.map(coordinateText).joined(separator: " → "))")
                .font(.caption.monospaced()).foregroundStyle(palette.inkSecondary).textSelection(.enabled)
        }
        ForEach(leg.under, id: \.self) { area in
            IconText(
                AirspaceText.under(area, units),
                icon: area.isCaution ? "exclamationmark.triangle" : "arrow.down.to.line"
            )
            .font(.caption).foregroundStyle(area.isCaution ? palette.warning : palette.inkSecondary)
        }
        if let line = washingtonLine {
            IconText(line, icon: "scope").font(.caption).foregroundStyle(palette.inkSecondary)
        }
        if !leg.crosses.isEmpty {
            IconText(AirspaceText.crosses(leg.crosses), icon: "exclamationmark.triangle")
                .font(.caption).foregroundStyle(palette.warning)
        }
    }

    /// Where the leg meets the Washington FRZ and SFRA. The FRZ sits inside the SFRA, so a leg that
    /// leaves both says so once.
    private var washingtonLine: LocalizedStringKey? {
        switch (leg.frz, leg.sfra) {
        case (.leaves, .leaves): "Leaves the FRZ and SFRA."
        case (.enters, .enters): "Enters the SFRA and FRZ."
        case (.leaves, _): "Leaves the FRZ."
        case (.enters, _): "Enters the FRZ."
        case (.stays, _): "Stays inside the FRZ."
        case (_, .leaves): "Leaves the SFRA."
        case (_, .enters): "Enters the SFRA."
        case (_, .crosses): "Crosses the SFRA."
        case (_, .stays): "Stays inside the SFRA."
        default: nil
        }
    }

    /// "38.91°N 77.62°W"
    private func coordinateText(_ c: Coordinate) -> String {
        let lat = abs(c.lat).formatted(.number.precision(.fractionLength(2)))
        let lon = abs(c.lon).formatted(.number.precision(.fractionLength(2)))
        return "\(lat)°\(c.lat >= 0 ? "N" : "S") \(lon)°\(c.lon >= 0 ? "E" : "W")"
    }
}

/// What the plan says about airspace a leg cannot stay out of, on a leg and on its day.
@MainActor
enum AirspaceText {
    /// "Under Barfoot 3 MOA: stay below 4,000 ft MSL."
    static func under(_ area: OverheadArea, _ units: UnitSettings) -> LocalizedStringKey {
        guard area.floorFeet > 0 else { return "Inside \(area.name)." }
        let floor = units.altitude(feet: area.floorFeet)
        return area.floorAboveGround
            ? "Under \(area.name): stay below \(floor) AGL." : "Under \(area.name): stay below \(floor) MSL."
    }

    static func crosses(_ names: [String]) -> LocalizedStringKey {
        "Crosses \(names.formatted(.list(type: .and))): no way around."
    }
}
