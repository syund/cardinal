// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// A stamp row: the stamp circle, then the title block, then trailing details. Only the circle
/// stamps, and on a stamped place it opens the date. The rest of the row picks the place on the
/// map beside the list, and on a stamped place also opens the date. On a phone with no map, the
/// rest of a row that isn't stamped does nothing. At accessibility text sizes the details drop
/// below the title instead of crushing it.
struct StampRow<Place: StampPlace, Title: View, Detail: View>: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Nil outside a stamp list.
    @Environment(StampList<Place>.self) private var list: StampList<Place>?
    let place: Place
    @ViewBuilder var title: Title
    @ViewBuilder var detail: Detail

    /// The circle's tap target, Apple's minimum.
    private static var circleTarget: CGFloat { 44 }

    var body: some View {
        let stamped = model.selected.has(Place.kind, place.id)
        HStack(alignment: typeSize.isAccessibilitySize ? .firstTextBaseline : .center, spacing: 4) {
            Button {
                list?.tapped(place, stamped: stamped)
                if !stamped { model.toggleStamp(Place.kind, place.id) }
            } label: {
                StampMark(stamped: stamped)
                    .frame(width: Self.circleTarget, height: Self.circleTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // The circle keeps the left edge the row had before it grew to a full tap target.
            .padding(.leading, -(Self.circleTarget - StampMark.diameter) / 2)
            .accessibilityLabel(stamped ? "Stamped \(place.title), change date" : "Stamp \(place.title)")
            .accessibilityHint(stamped ? "Opens the stamp to change or remove it" : "Stamps it today")
            .accessibilityIdentifier("stamp-\(Place.kind.rawValue)-\(place.id)")

            Button {
                list?.tapped(place, stamped: stamped)
            } label: {
                HStack(alignment: typeSize.isAccessibilitySize ? .firstTextBaseline : .center, spacing: 8) {
                    if typeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 4) {
                            title
                            detail
                        }
                    } else {
                        title
                        Spacer(minLength: 8)
                        detail.multilineTextAlignment(.trailing)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("\(Place.kind.rawValue)-\(place.id)")
            .accessibilityValue(stamped ? "stamped" : "not stamped")
            .accessibilityHint(rowHint(stamped: stamped))
            // Where a tap does nothing, the row is not a button, and Switch Control and Full Keyboard
            // Access pass it by. VoiceOver can stamp from it all the same.
            .accessibilityRemoveTraits(stamped || showsOnMap ? [] : .isButton)
            .accessibilityAddTraits(isPicked ? .isSelected : [])
            .accessibilityRespondsToUserInteraction(stamped || showsOnMap)
            .accessibilityActions {
                if !stamped { Button("Stamp") { model.toggleStamp(Place.kind, place.id) } }
            }
        }
        .sensoryFeedback(.success, trigger: stamped) { old, new in !old && new }
        .listRowBackground(
            // The picked row has a bar down its edge. A tint would dim the colored text on it.
            palette.card.overlay(alignment: .leading) {
                if isPicked { palette.accent.frame(width: 5) }
            }
        )
        .id(place.id)
        .onAppear { list?.onScreen.appeared(place.id) }
        .onDisappear { list?.onScreen.disappeared(place.id) }
    }

    private var isPicked: Bool { list?.picked == place.id }

    private func rowHint(stamped: Bool) -> LocalizedStringKey {
        if stamped { return "Opens the stamp to change or remove it" }
        return showsOnMap ? "Shows it on the map" : ""
    }

    /// Whether the list has its map on screen.
    private var showsOnMap: Bool { list.map { $0.arrangement != .single } ?? false }
}

/// A round stamp mark, filled once the stamp is earned.
struct StampMark: View {
    @Environment(\.palette) private var palette
    let stamped: Bool
    static let diameter: CGFloat = 28
    var body: some View {
        ZStack {
            Circle().strokeBorder(stamped ? palette.accent : palette.outline, lineWidth: 2)
            if stamped { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(palette.accent) }
        }
        .frame(width: Self.diameter, height: Self.diameter)
        .fixedSize()
        .accessibilityHidden(true)
    }
}
