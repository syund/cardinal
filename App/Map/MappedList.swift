// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI

/// How a stamp list and its map share the screen.
enum MapArrangement: Equatable {
    /// Phone width: the list alone, the map one tap away in a sheet.
    case single
    /// Wide and tall (iPad portrait): a band across the top, shaped like Virginia.
    case stacked
    /// Wide and short (iPad landscape, the Duo unfolded): the map beside the list.
    case sideBySide

    init(_ size: CGSize) {
        if !Metrics.fitsTwoColumns(size.width) {
            self = .single
        } else {
            self = size.height > size.width ? .stacked : .sideBySide
        }
    }
}

/// A stamp list and its map, arranged for the screen. Owns what happens when the arrangement
/// changes: the Duo folding or unfolding, or an iPad turning. The list keeps the row you were
/// reading in front, and an open map sheet becomes the map on screen.
struct MappedList<Rows: View, MapView: View, Callout: View>: View {
    @Binding var arrangement: MapArrangement
    @Binding var picked: String?
    @Binding var showMap: Bool
    let title: LocalizedStringKey
    /// The list's row IDs in the order shown.
    let order: [String]
    let onScreen: OnScreenRows<String>
    /// Called when the map picks something the list is hiding, such as a search miss.
    var reveal: () -> Void = {}
    @ViewBuilder let rows: Rows
    @ViewBuilder let map: MapView
    /// The picked row, shown under the map in the phone sheet.
    @ViewBuilder let callout: (String) -> Callout

    @State private var size: CGSize = .zero
    @State private var landing: (id: String, anchor: UnitPoint)?

    var body: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                if arrangement == .stacked {
                    card.frame(height: bandHeight)
                        .frame(maxWidth: Metrics.readableWidth)
                        .padding(.horizontal, Metrics.gutter)
                        .padding(.top, Metrics.gutter)
                }
                HStack(spacing: Metrics.gutter) {
                    ThemedList(backdrop: false) {
                        rows
                    }
                    .frame(width: arrangement == .sideBySide ? Metrics.column : nil)
                    // Beside the map the bar stays still, so it wouldn't fade rows passing under
                    // it. The list starts level with the map instead, below the bar.
                    // Under the map or level with it, rows fade out as they reach the top
                    // instead of being cut off at a hard line.
                    .fadesAtTop(arrangement != .single)
                    .padding(.top, arrangement == .sideBySide ? Metrics.gutter : 0)
                    .barFollows(arrangement == .single)
                    if arrangement == .sideBySide {
                        card.padding(.vertical, Metrics.gutter).modifier(EdgeMargin())
                    }
                }
            }
            .themedBackdrop()
            // The map is pinned under the bar, so the title and search field stay where they are
            // rather than follow the list and slide over the map.
            .barStaysStill(arrangement != .single)
            // The screen's shape, bars and keyboard included: the keyboard and an active search
            // field only add to the insets. Without them, an upright iPad looks wide while
            // searching, and the map would jump beside the list.
            .onGeometryChange(for: CGSize.self) {
                CGSize(
                    width: $0.size.width,
                    height: $0.size.height + $0.safeAreaInsets.top + $0.safeAreaInsets.bottom)
            } action: {
                arrange(for: $0)
            }
            .task(id: arrangement) {
                guard let l = landing else { return }
                landing = nil
                await Task.yield()
                proxy.scrollTo(l.id, anchor: l.anchor)
            }
            .onChange(of: picked) { _, id in
                guard arrangement != .single, let id else { return }
                if order.contains(id) {
                    withAnimation { proxy.scrollTo(id) }
                } else {
                    reveal()
                    // The list has the row only once it has taken in the change.
                    Task {
                        await Task.yield()
                        withAnimation { proxy.scrollTo(id) }
                    }
                }
            }
            .sheet(
                isPresented: $showMap,
                onDismiss: {
                    // Closing the map lands on what you looked at last.
                    if let p = picked { withAnimation { proxy.scrollTo(p, anchor: .center) } }
                }
            ) {
                StampMapSheet(title: title, picked: picked, map: map, callout: callout)
            }
        }
    }

    private func arrange(for new: CGSize) {
        size = new
        let next = MapArrangement(new)
        guard next != arrangement else { return }
        // Unfolding with the map sheet open: the map moves onto the screen, on what you had
        // picked. Otherwise keep the row you were reading at the top.
        if next != .single && showMap, let p = picked {
            landing = (p, .center)
        } else if let top = onScreen.leading(in: order) {
            landing = (top, .top)
        }
        if next != .single { showMap = false }
        arrangement = next
    }

    private var card: some View {
        map.clipShape(.rect(cornerRadius: 16))
    }

    /// Virginia's shape, but never more than a third of the screen.
    private var bandHeight: CGFloat {
        let width = min(size.width - 2 * Metrics.gutter, Metrics.readableWidth)
        return min(width / StampMap.virginiaAspect, size.height / 3)
    }
}

/// The map on a phone-width screen. The picked row sits under the map, so it can be stamped
/// without leaving.
private struct StampMapSheet<MapView: View, Callout: View>: View {
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    let title: LocalizedStringKey
    let picked: String?
    let map: MapView
    let callout: (String) -> Callout

    var body: some View {
        NavigationStack {
            map
                .safeAreaInset(edge: .bottom) {
                    if let picked {
                        callout(picked)
                            .padding(.horizontal, 16).padding(.vertical, 12)
                            .background(palette.card, in: .rect(cornerRadius: 16))
                            .padding(.horizontal, 16).padding(.bottom, 8)
                    }
                }
                .themedBar()
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
