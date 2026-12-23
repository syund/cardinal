// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI

/// Sizes every screen shares.
enum Metrics {
    /// Past this, a row's label and its trailing value are too far apart to read as one line.
    static let readableWidth: CGFloat = 720
    /// How far below the status bar the scenery ends, on every screen alike: behind the bar and
    /// its large title. Rows scroll over it.
    static let header: CGFloat = 120
    /// Space between columns, and a card's distance from the screen edge.
    static let gutter: CGFloat = 20
    /// The leading column when a screen shows two side by side.
    static let column: CGFloat = 380
    /// How far below the title two scrolling columns start.
    static let columnTop: CGFloat = 8
    /// How far above the bottom the scroll bars of two columns end. iOS keeps a bar at the screen's
    /// edge clear of its rounded corner and lets the other run on to the bottom, so both end here,
    /// above any corner.
    static let barEnd: CGFloat = 60
    /// Two columns need this much width: an iPad, or the iPhone Duo unfolded. Below it, one list.
    static func fitsTwoColumns(_ width: CGFloat) -> Bool { width >= 700 }
}

/// A themed list's rows and cards. `backdrop: false` leaves the page color and scenery to a
/// `themedBackdrop()` around it, so two columns share one unbroken scene.
struct ThemedList<Content: View>: View {
    @Environment(\.palette) private var palette
    @Environment(ThemeSettings.self) private var theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    private let backdrop: Bool
    private let content: Content
    @State private var width: CGFloat = 0

    init(backdrop: Bool = true, @ViewBuilder content: () -> Content) {
        self.backdrop = backdrop
        self.content = content()
    }

    var body: some View {
        let list = List { content }
            // Menu pickers are UIKit-backed and keep the tint they were first drawn with; rebuild
            // the list on a theme or contrast change so their values pick up the new accent.
            .id(ListLook(theme: theme.resolved(for: scheme), contrast: contrast == .increased))
            .scrollContentBackground(.hidden)
            // Primary and secondary styles come from the palette, so headers, footers and every
            // `.secondary` label follow the theme instead of the system grays.
            .foregroundStyle(palette.ink, palette.inkSecondary)
            .contentMargins(
                .horizontal, width > Metrics.readableWidth + 40 ? (width - Metrics.readableWidth) / 2 : nil,
                for: .scrollContent
            )
            .onGeometryChange(for: CGFloat.self) {
                $0.size.width
            } action: {
                width = $0
            }
            .softTopEdge()
        if backdrop { list.themedBackdrop() } else { list }
    }
}

private struct ListLook: Hashable {
    let theme: AppTheme
    let contrast: Bool
}

extension EnvironmentValues {
    /// Where the scenery ends, in window coordinates. Set once at the root, so it is the same on
    /// every screen whatever its bars.
    @Entry var sceneryHorizon: CGFloat = 0
}

extension View {
    /// Reports where this view's safe area starts, in window coordinates.
    func onSafeTopChange(_ action: @escaping (CGFloat) -> Void) -> some View {
        onGeometryChange(for: CGFloat.self) {
            $0.frame(in: .global).minY + $0.safeAreaInsets.top
        } action: {
            action($0)
        }
    }

    /// Sets the scenery's height for everything inside: the status bar plus the header.
    func sceneryHorizon() -> some View { modifier(SceneryHorizon()) }

    /// Rows fade gradually under the title bar. Without this, a list whose bar has no search
    /// field gets a band with a sharp bottom edge.
    @ViewBuilder func softTopEdge() -> some View {
        if #available(iOS 26, *) { scrollEdgeEffectStyle(.soft, for: .top) } else { self }
    }

    /// The page color, with the theme's scenery in the band under the title, and the bar in the
    /// theme's light or dark mode.
    func themedBackdrop() -> some View { modifier(ThemedBackdrop()) }
}

private struct SceneryHorizon: ViewModifier {
    @State private var statusBar: CGFloat = 0
    func body(content: Content) -> some View {
        content
            .onSafeTopChange { statusBar = $0 }
            .environment(\.sceneryHorizon, statusBar + Metrics.header)
    }
}

private struct ThemedBackdrop: ViewModifier {
    @Environment(\.palette) private var palette
    @Environment(ThemeSettings.self) private var theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.sceneryHorizon) private var horizon

    func body(content: Content) -> some View {
        content
            .background(alignment: .top) {
                GeometryReader { g in
                    ZStack(alignment: .top) {
                        palette.background
                        // A sheet starts lower in the window, so its scenery is shorter by as much.
                        ThemeScenery(theme: theme.resolved(for: scheme), horizon: horizon - g.frame(in: .global).minY)
                    }
                }
                .ignoresSafeArea()
            }
            .themedBar()
    }
}

/// The trailing margin a list gives its cards: the gutter, or the safe area where that is wider
/// (the iPhone Duo's tab bar sits there). For a card that isn't in a list, such as the map.
struct EdgeMargin: ViewModifier {
    @State private var inset: CGFloat = 0
    func body(content: Content) -> some View {
        content
            .padding(.trailing, max(0, Metrics.gutter - inset))
            .onGeometryChange(for: CGFloat.self) {
                $0.safeAreaInsets.trailing
            } action: {
                inset = $0
            }
    }
}

/// The rows a list has on screen, so the same row can lead after the layout changes (the iPhone
/// Duo folding or unfolding). A plain class, because scrolling shouldn't redraw the screen.
@MainActor
final class OnScreenRows<ID: Hashable> {
    private var ids = Set<ID>()
    func appeared(_ id: ID) { ids.insert(id) }
    func disappeared(_ id: ID) { ids.remove(id) }
    /// The first row of `order` that is on screen, unless it's the very first row: a list at its
    /// top should stay at its top.
    func leading(in order: [ID]) -> ID? {
        guard let first = order.first(where: ids.contains), first != order.first else { return nil }
        return first
    }
}

extension View {
    func tracked<ID: Hashable>(_ id: ID, in rows: OnScreenRows<ID>) -> some View {
        self.id(id).onAppear { rows.appeared(id) }.onDisappear { rows.disappeared(id) }
    }
}
