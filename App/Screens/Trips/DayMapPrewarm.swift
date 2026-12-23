// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import MapKit
import SwiftUI

/// Starts every day's map picture as soon as there is a plan, on whichever tab is showing, so the
/// Trips cards have their pictures when they first show. The size comes from an invisible copy of
/// the Trips layout in the same space, holding a day card with nothing in it: the map's size
/// depends on the list's margins, which only the list itself knows. The copy stays only until its
/// size has held, since UI tests and assistive tools can still find a hidden list.
///
/// It goes behind the tab view, never inside a tab. The copy has a navigation bar of its own, and
/// an iPad with two of them in one tab puts the screen's title a row too low, under the tabs.
struct DayMapPrewarm: View {
    private struct Request: Equatable {
        let regions: [Double]
        let sizes: [CGSize]
        let scale: CGFloat
        let isDark: Bool
    }

    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    /// The room each tab has.
    let tabSpace: TabSpace
    /// An iPad on its side is as wide as it is tall now. The iPhone app stays upright.
    private let turns = UIDevice.current.userInterfaceIdiom == .pad
    /// The map's size here, and turned on its side: a rotated iPad's width is its height now.
    @State private var upright: CGSize = .zero
    @State private var turned: CGSize = .zero
    /// The widths the two sizes were measured at, once they held.
    @State private var uprightFor: CGFloat = -1
    @State private var turnedFor: CGFloat = -1
    /// Each day's map area, read once the plan has stopped changing.
    @State private var regions: [MKCoordinateRegion] = []

    private var space: CGSize { tabSpace.size }
    private var fullHeight: CGFloat { tabSpace.fullHeight }

    var body: some View {
        let request = Request(
            regions: regions.flatMap {
                [$0.center.latitude, $0.center.longitude, $0.span.latitudeDelta, $0.span.longitudeDelta]
            }, sizes: [upright, turned].filter { $0.width > 0 }, scale: displayScale, isDark: colorScheme == .dark)
        // The copies can be wider than the screen, so they go over an empty view that keeps its size.
        Color.clear
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 0) {
                    if space.width > 0, uprightFor != space.width {
                        DayCardProbe(width: space.width, besideTabs: tabSpace.trailing > 0) { upright = $0 }
                    }
                    if turns, fullHeight > 0, turnedFor != fullHeight {
                        DayCardProbe(width: fullHeight, besideTabs: false) { turned = $0 }
                    }
                }
                // Below the screen, so nothing on it, not even a hidden list, lies over the tabs.
                .offset(y: max(space.height, fullHeight) + 100)
            }
            .opacity(0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            // The plan is made off the main thread, once a run of stamps on another tab has ended.
            .task(id: model.planInputs) {
                try? await Task.sleep(for: .milliseconds(400))
                if Task.isCancelled { return }
                let report = await model.preparePlan()
                if Task.isCancelled { return }
                regions = report?.days.map(DayMapPlan.region(day:)) ?? []
            }
            .task { await DayMapSnapshots.shared.readRecent() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) {
                _ in DayMapSnapshots.shared.releaseMemory()
            }
            .task(id: colorScheme) { await DayMapSnapshots.shared.prepareStatewide(isDark: colorScheme == .dark) }
            .task(id: [upright.width, space.width]) {
                guard upright.width > 0 else { return }
                try? await Task.sleep(for: .milliseconds(300))
                if !Task.isCancelled { uprightFor = space.width }
            }
            .task(id: [turned.width, fullHeight]) {
                guard turned.width > 0 else { return }
                try? await Task.sleep(for: .milliseconds(300))
                if !Task.isCancelled { turnedFor = fullHeight }
            }
            .task(id: request) {
                guard !regions.isEmpty, !request.sizes.isEmpty else { return }
                // Sizes that change again at once (a fold animating) are not worth a picture.
                try? await Task.sleep(for: .milliseconds(300))
                if Task.isCancelled { return }
                request.sizes.forEach(DayMapSnapshots.shared.saw)
                DayMapSnapshots.shared.prewarm(
                    regions: regions, sizes: request.sizes, scale: request.scale, isDark: request.isDark)
            }
    }
}

/// The Trips plan list, laid out at `width` with one empty day card, to read the size its map gets.
private struct DayCardProbe: View {
    let width: CGFloat
    /// Whether the tabs run down the side after the list, as on an iPhone Duo.
    let besideTabs: Bool
    let measured: (CGSize) -> Void

    var body: some View {
        // As in TripsView, inside a navigation stack, which sets a list's margins.
        NavigationStack {
            HStack(spacing: Metrics.gutter) {
                // The plan has a column of its own beside the settings. In its tab it gives up its
                // margin beside the tabs; the copy keeps one, so it gets that much more room.
                if Metrics.fitsTwoColumns(width) {
                    Color.clear.frame(width: Metrics.column - (besideTabs ? Metrics.gutter : 0))
                }
                ThemedList(backdrop: false) {
                    Section {
                        DayCardLayout {
                            Color.clear.frame(height: 1)
                            Color.clear.onGeometryChange(for: CGSize.self, of: \.size) { measured($0) }
                            Color.clear.frame(height: 1)
                        }
                        .themedRow()
                    }
                }
                .scrollDisabled(true)
            }
        }
        .frame(width: width, height: 300)
    }
}
