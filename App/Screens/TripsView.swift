// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI
import UIKit

struct TripsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @State private var copied: Int?
    @State private var paceOpen = false
    @FocusState private var focused: String?

    @State private var wide = false
    @State private var onScreen = OnScreenRows<String>()
    @State private var landing: String?

    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var typeSize
    /// A ForeFlight button would do nothing without the app, so it shows only when it's installed.
    @State private var hasForeFlight = ForeFlightApp.isInstalled

    /// Wide: the trip settings in a column of their own beside the plan, so a change shows up in
    /// the plan as it's made. Narrow: one list, settings first.
    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                HStack(spacing: Metrics.gutter) {
                    if wide {
                        ThemedList(backdrop: false) {
                            controls
                        }
                        .frame(width: Metrics.column)
                    }
                    ThemedList(backdrop: false) {
                        if !wide {
                            controls
                        }
                        results
                    }
                }
                .themedBackdrop()
                .onGeometryChange(for: Bool.self) {
                    Metrics.fitsTwoColumns($0.size.width)
                } action: { now in
                    // Folding or unfolding keeps the day you were reading in front. With a column
                    // of their own, the speed and fuel settings start open.
                    landing = onScreen.leading(in: planOrder)
                    paceOpen = now
                    wide = now
                }
                .task(id: wide) {
                    guard let id = landing else { return }
                    landing = nil
                    await Task.yield()
                    proxy.scrollTo(id, anchor: .top)
                }
            }
            .navigationTitle("Trips")
            // ForeFlight may have been installed or removed while Cardinal was in the background.
            .onChange(of: phase) { if phase == .active { hasForeFlight = ForeFlightApp.isInstalled } }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focused = nil }
                }
            }
        }
    }

    @ViewBuilder private var results: some View {
        if model.flying.isEmpty {
            Section("Plan") {
                Label("Pick who's flying", systemImage: "person.2").font(.headline)
            }.themedRow()
        } else if let planner = model.planner {
            let report = planner.report()
            if report.days.isEmpty {
                Section("Plan") { emptyState(report) }.themedRow()
            } else {
                Section("Plan") { summary(report).tracked("summary", in: onScreen) }.themedRow()
                ForEach(report.days, id: \.number) { day(planner, report, $0) }
            }
        }
    }

    /// The plan's rows in order, as tracked for folding and unfolding.
    private var planOrder: [String] {
        ["summary"] + (model.planner?.report().days.map { "day-\($0.number)" } ?? [])
    }

    // MARK: Controls

    private var controls: some View {
        let options = model.planOptions
        return Group {
            if model.pilots.count > 1 {
                Section {
                    FlyingPicker()
                } header: {
                    let count = Text("\(model.flying.count) of \(model.pilots.count)")
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            Text("Who's flying")
                            Spacer()
                            count
                        }
                        VStack(alignment: .leading) {
                            Text("Who's flying")
                            count
                        }
                    }
                }.themedRow()
            }
            Section("Trip") {
                HomeFieldPicker()
                choice(
                    "Trip style", Binding(get: { options.mode }, set: { v in model.updatePlan { $0.mode = v } }),
                    id: "plan-mode",
                    [(.home, "Home each night"), (.tour, "Overnight tour")])
            }.themedRow()
            Section("Plan for") {
                choice(
                    "Plan for", Binding(get: { options.target }, set: { v in model.updatePlan { $0.target = v } }),
                    id: "plan-target",
                    [(.all, "Every field left"), (.next, nextLevelLabel)])
                if model.flying.count > 1 {
                    choice(
                        "Fields to visit",
                        Binding(get: { options.coverage }, set: { v in model.updatePlan { $0.coverage = v } }),
                        id: "plan-coverage",
                        [(.all, "Fields none of us have"), (.any, "Fields any of us need")])
                }
                Toggle(isOn: bind(\.museums)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Museum stops")
                        Text("By crew car from the field").font(.caption).foregroundStyle(palette.inkSecondary)
                    }
                }
                .accessibilityIdentifier("plan-museums")
            }.themedRow()
            Section {
                DisclosureGroup(isExpanded: $paceOpen) {
                    number("Airspeed", unit: "kt", id: "tas", value: options.tas) { $0.tas = $1 }
                    number("Fuel burn", unit: "gph", id: "gph", value: options.gph) { $0.gph = $1 }
                    number("Time on the ground per stop", unit: "min", id: "gnd", value: options.groundMinutes) {
                        $0.groundMinutes = $1
                    }
                    number("Length of a flying day", unit: "hours", id: "budget", value: options.budgetHours) {
                        $0.budgetHours = $1
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Speed, fuel, and timing")
                        Text(
                            "\(oneDecimal(options.tas)) kt · \(oneDecimal(options.gph)) gph · \(oneDecimal(options.groundMinutes)) min per stop · \(oneDecimal(options.budgetHours)) h a day"
                        )
                        .font(.caption).foregroundStyle(palette.inkSecondary)
                    }
                }
                .accessibilityIdentifier("plan-pace")
            }.themedRow()
        }
    }

    /// One pilot: the level they'd reach. Several: each reaches their own next level.
    private var nextLevelLabel: LocalizedStringKey {
        let f = model.flying
        if f.count > 1 { return "Everyone's next level" }
        guard let next = f.first.flatMap({ $0.status(in: model.catalog).next }) else { return "Next level" }
        return "Reach \(next.title)"
    }

    /// Two named options side by side. The label is hidden on screen, where the options speak for
    /// themselves, and read by VoiceOver. At accessibility text sizes it is a menu with its label.
    private func choice<V: Hashable>(
        _ label: LocalizedStringKey, _ selection: Binding<V>, id: String,
        _ options: [(V, LocalizedStringKey)]
    ) -> some View {
        // A segmented control keeps its small text at accessibility sizes; a menu's text grows.
        let value = Text(options.first { $0.0 == selection.wrappedValue }?.1 ?? "")
        return Group {
            if typeSize.isAccessibilitySize {
                MenuPicker(label, selection: selection, value: value) {
                    ForEach(options, id: \.0) { Text($0.1).tag($0.0) }
                }
            } else {
                Picker(label, selection: selection) {
                    ForEach(options, id: \.0) { Text($0.1).tag($0.0) }
                }
                .pickerStyle(.segmented).labelsHidden()
            }
        }
        .accessibilityIdentifier(id)
    }

    private func hoursMinutes(_ minutes: Double) -> String {
        let m = Int(minutes.rounded())
        return "\(m / 60):" + String(format: "%02d", m % 60)
    }

    private func oneDecimal(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(0...1))) }

    private func bind<V>(_ key: WritableKeyPath<PlanOptions, V>) -> Binding<V> {
        Binding(get: { model.planOptions[keyPath: key] }, set: { v in model.updatePlan { $0[keyPath: key] = v } })
    }

    /// The whole row takes a tap and opens the keyboard. The unit stays beside the value. A
    /// negative number, which can only be pasted in, is taken as 0.
    private func number(
        _ title: LocalizedStringKey, unit: LocalizedStringKey, id: String, value: Double,
        set: @escaping (inout PlanOptions, Double) -> Void
    ) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField(
                title, value: Binding(get: { value }, set: { v in model.updatePlan { set(&$0, max(0, v)) } }),
                format: .number
            )
            .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(maxWidth: 70)
            .focused($focused, equals: id)
            .accessibilityIdentifier("plan-\(id)")
            Text(unit).foregroundStyle(palette.inkSecondary).frame(minWidth: 34, alignment: .leading)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .onTapGesture { focused = id }
    }

    // MARK: Results

    private func emptyState(_ r: PlanReport) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Nothing left to fly", systemImage: "checkmark.seal")
                .font(.headline)
            if model.planOptions.target == .next {
                Button("Plan every field left") { model.updatePlan { $0.target = .all } }
                    .buttonStyle(.bordered)
            }
            groundNote(r)
        }
    }

    private func summary(_ r: PlanReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(r.days.count) flying days · \(r.stopCount) stops · \(Int(r.distanceNM.rounded())) nm")
                .font(.headline)
            Text("\(hoursMinutes(r.airborneMinutes)) airborne · ~\(Int(r.gallons.rounded())) gal").foregroundStyle(
                palette.inkSecondary)
            ForEach(r.gains, id: \.pilotID) { g in
                if let p = model.pilots.first(where: { $0.id == g.pilotID }) {
                    Group {
                        if g.museums > 0 {
                            Text(
                                "\(p.name) +\(g.airports) → \(g.airportsAfter)/\(model.catalog.airports.count) · +\(g.museums) museums → \(g.museumsAfter)/\(model.catalog.museums.count)"
                            )
                        } else {
                            Text("\(p.name) +\(g.airports) → \(g.airportsAfter)/\(model.catalog.airports.count)")
                        }
                    }
                    .font(.subheadline)
                }
            }
            ForEach(r.atHome, id: \.museum.id) {
                IconText("\($0.museum.name): \($0.hop) from \(model.home.id)", icon: "building.columns")
                    .font(.caption).foregroundStyle(palette.inkSecondary)
            }
            groundNote(r)
        }
        .accessibilityIdentifier("trip-summary")
    }

    @ViewBuilder private func groundNote(_ r: PlanReport) -> some View {
        let byCar = r.driveAirports.map(\.id) + r.driveMuseums.map(\.museum.name)
        if !byCar.isEmpty {
            IconText("By car: \(byCar.formatted(.list(type: .and)))", icon: "car.fill")
                .font(.caption).foregroundStyle(palette.secondary)
        }
    }

    @ViewBuilder private func routeButtons(_ d: DayReport) -> some View {
        if hasForeFlight, let url = ForeFlight.url(route: d.route) {
            Link(destination: url) { RouteButtonLabel(title: "ForeFlight", icon: "arrow.up.forward.app") }
                .buttonStyle(.bordered).accessibilityIdentifier("foreflight-\(d.number)")
        }
        Button {
            UIPasteboard.general.string = ForeFlight.text(route: d.route)
            copied = d.number
            Task {
                try? await Task.sleep(for: .seconds(1.8))
                if copied == d.number { copied = nil }
            }
        } label: {
            RouteButtonLabel(
                title: copied == d.number ? "Copied" : "Copy", icon: copied == d.number ? "checkmark" : "doc.on.doc")
        }
        .buttonStyle(.bordered).accessibilityIdentifier("copy-\(d.number)")
    }

    private func day(_ planner: Planner, _ r: PlanReport, _ d: DayReport) -> some View {
        let multi = model.flying.count > 1
        return Section {
            VStack(alignment: .leading, spacing: 4) {
                Group {
                    if d.day.closes {
                        Text("Day \(d.number) · \(d.day.stops.count) stops · finishes at \(model.home.id)")
                    } else {
                        Text("Day \(d.number) · \(d.day.stops.count) stops · night stop \(d.day.end.id)")
                    }
                }
                .font(.headline)
                Text(
                    "\(Int(d.distanceNM.rounded())) nm · \(hoursMinutes(d.airborneMinutes)) airborne · \(hoursMinutes(d.elapsedMinutes)) elapsed · ~\(String(format: "%.1f", d.gallons)) gal"
                )
                .font(.caption).foregroundStyle(palette.inkSecondary)
                Text(d.route.joined(separator: " ")).font(.callout.monospaced()).textSelection(.enabled)
                ViewThatFits(in: .horizontal) {
                    HStack { routeButtons(d) }
                    VStack(alignment: .leading) { routeButtons(d) }
                }
            }
            .tracked("day-\(d.number)", in: onScreen)
            .themedRow()
            ForEach(Array(d.legs.enumerated()), id: \.offset) { _, leg in
                VStack(alignment: .leading, spacing: 2) {
                    let route = Text("\(leg.from.id) → \(leg.to.id)").font(.subheadline.monospaced())
                    let time = Text("\(Int(leg.nm.rounded())) nm · \(hoursMinutes(leg.minutes))").font(.caption)
                        .foregroundStyle(
                            palette.inkSecondary)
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
                    if !leg.isReturn {
                        if multi {
                            if leg.earnsStamp {
                                let names = model.pilots.filter { leg.neededBy.contains($0.id) }.map(\.name)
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
                        ForEach(d.museums[leg.to.id] ?? [], id: \.museum.id) { m in
                            Label(
                                "\(m.museum.name) — \(([m.hop] + m.caveats).joined(separator: " · "))",
                                systemImage: "building.columns"
                            )
                            .font(.caption).foregroundStyle(palette.accent)
                        }
                    }
                }.themedRow()
            }
        }
    }
}

/// One chip per pilot, on or off. The trip covers the pilots whose chips are on.
private struct FlyingPicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    /// A capsule on one line; a long name that wraps keeps the same rounded ends.
    private let chip = RoundedRectangle(cornerRadius: 17, style: .continuous)

    var body: some View {
        let flying = Set(model.flying.map(\.id))
        FlowLayout(spacing: 8, lineSpacing: 8) {
            ForEach(model.pilots) { p in
                let on = flying.contains(p.id)
                Button {
                    model.setFlying(p.id, !on)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: on ? "checkmark" : "plus").font(.caption.weight(.bold))
                        Text(p.name)
                        if p.id == model.meID { Text("Me").font(.caption2.weight(.semibold)).opacity(0.8) }
                    }
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 12).frame(minHeight: 26)
                    .foregroundStyle(on ? palette.onAccent : palette.ink)
                    .padding(.vertical, 4)
                    .background(on ? AnyShapeStyle(palette.accent) : AnyShapeStyle(.clear), in: chip)
                    .overlay { chip.strokeBorder(on ? Color.clear : palette.inkSecondary.opacity(0.5)) }
                    .contentShape(chip)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isSelected] : [])
                .accessibilityLabel(p.name)
                .accessibilityValue(on ? "Flying" : "Not flying")
                .accessibilityIdentifier("flying-\(p.id)")
            }
        }
        .padding(.vertical, 4)
    }
}

/// An icon and its title at a fixed spacing, with every icon in the same square, so the route
/// buttons line up and match.
private struct RouteButtonLabel: View {
    let title: LocalizedStringKey
    let icon: String
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.subheadline.weight(.semibold)).frame(width: 18, height: 18)
            Text(title)
        }
    }
}

@MainActor
private enum ForeFlightApp {
    /// Asking needs `foreflightmobile` in `LSApplicationQueriesSchemes` (project.yml). The App Store
    /// screenshots come from a simulator without ForeFlight, so demo data shows the button anyway.
    static var isInstalled: Bool {
        LaunchArguments.bool("demoData") || UIApplication.shared.canOpenURL(URL(string: "foreflightmobile://")!)
    }
}
