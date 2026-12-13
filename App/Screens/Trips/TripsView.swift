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
                    }
                    ThemedList(backdrop: false) {
                        if !wide {
                            TripControls(paceOpen: $paceOpen, focused: $focused)
                        }
                        TripPlan(onScreen: onScreen, hasForeFlight: hasForeFlight)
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
                #if DEBUG
                    // App Store screenshots: `-scrollTo summary` opens the plan with its summary a third
                    // of the way down, so the settings above it show too; `-scrollTo day-2` puts that
                    // day at the top.
                    .task {
                        guard let id = LaunchArguments.string("scrollTo") else { return }
                        try? await Task.sleep(for: .seconds(1))
                        proxy.scrollTo(id, anchor: UnitPoint(x: 0.5, y: id == "summary" ? 0.3 : 0))
                    }
                #endif
            }
            .navigationTitle("Trips")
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
