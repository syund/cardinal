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
    @State private var paceOpen = false
    @FocusState private var focused: String?

    @State private var wide = false
    @State private var onScreen = OnScreenRows<String>()
    @State private var landing: String?
    /// The days whose legs are showing. Every day starts folded.
    @State private var legsShown = Set<Int>()
    /// The day whose map fills the screen.
    @State private var mapDay: MapDay?

    @Environment(\.scenePhase) private var phase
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
                            TripControls(paceOpen: $paceOpen, focused: $focused)
                        }
                        .frame(width: Metrics.column)
                        .fadesAtTop()
                    }
                    ThemedList(backdrop: false) {
                        // `-planOnly YES` leaves the settings out, for a store picture that opens on the plan
                        // with nothing behind the title.
                        if !wide, !LaunchArguments.bool("planOnly") {
                            TripControls(paceOpen: $paceOpen, focused: $focused)
                        }
                        TripPlan(
                            onScreen: onScreen, hasForeFlight: hasForeFlight, legsShown: $legsShown, mapDay: $mapDay)
                    }
                    .fadesAtTop(wide)
                    .barFollows(!wide)
                }
                // Side by side, the columns stop just below the title instead of passing under it.
                .padding(.top, wide ? Metrics.columnTop : 0)
                .contentMargins(.bottom, wide ? Metrics.barEnd : nil, for: .scrollIndicators)
                // A list that fades at its top loses its bottom safe area once it scrolls, and its scroll
                // bar would end lower than the other column's. Neither column has one to lose.
                .ignoresSafeArea(.container, edges: wide ? .bottom : [])
                .themedBackdrop()
                // A title that followed one column would move that column's top and scroll bar and
                // not the other's.
                .barStaysStill(wide)
                .fullScreenCover(item: $mapDay) { DayMapScreen(day: $0.id) }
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
                #if DEBUG
                    // App Store screenshots: `-scrollTo summary` puts the plan's summary at the top, and
                    // `-scrollTo day-2` that day. `-showLegs 2` opens day 2's legs.
                    .task {
                        await model.preparePlan()
                        if let day = LaunchArguments.string("showLegs").flatMap(Int.init) { legsShown.insert(day) }
                        if let day = LaunchArguments.string("showDayMap").flatMap(Int.init) { mapDay = MapDay(id: day) }
                        guard let id = LaunchArguments.string("scrollTo") else { return }
                        try? await Task.sleep(for: .seconds(1))
                        proxy.scrollTo(id, anchor: .top)
                    }
                #endif
            }
            .navigationTitle("Trips")
            .task(id: model.planInputs) { await model.preparePlan() }
            // Runs again when the app comes back, after which a forecast can be old and a departure past.
            .task(id: windInputs) {
                if windInputs.isInFront { await model.updateWinds() }
            }
            // ForeFlight may have been installed or removed while Cardinal was in the background.
            .onChange(of: phase) { if phase == .active { hasForeFlight = ForeFlightApp.isInstalled } }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done", action: endEditing)
                }
            }
        }
    }

    /// What the winds depend on. They are read here, not in the settings list, whose rows come and go
    /// as it scrolls.
    private struct WindInputs: Hashable {
        let departure: Date?
        let cruise: CruiseAltitudes?
        let home: String
        let isInFront: Bool
    }

    private var windInputs: WindInputs {
        WindInputs(
            departure: model.departure, cruise: model.planOptions.cruise, home: model.home.id,
            isInFront: phase != .background)
    }

    /// The plan's rows in order, as tracked for folding and unfolding.
    private var planOrder: [String] {
        ["summary"] + (model.planReport?.days.map { "day-\($0.number)" } ?? [])
    }

    private func endEditing() { focused = nil }
}

@MainActor
enum ForeFlightApp {
    /// Asking needs `foreflightmobile` in `LSApplicationQueriesSchemes` (project.yml). Debug builds
    /// launched with `-showForeFlight YES` show the button without the app, for the screenshots.
    static var isInstalled: Bool {
        LaunchArguments.bool("showForeFlight")
            || UIApplication.shared.canOpenURL(URL(string: "foreflightmobile://")!)
    }
}
