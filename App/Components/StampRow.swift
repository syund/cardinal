// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// A stamp row: ring, then the title block, then trailing details. Tapping stamps it today;
/// tapping a stamped one opens its date. At accessibility text sizes the details drop below the
/// title instead of crushing it.
struct StampRow<Place: StampPlace, Title: View, Detail: View>: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Nil outside a stamp list.
    @Environment(StampList<Place>.self) private var list: StampList<Place>?
    let place: Place
    @ViewBuilder var title: Title
    @ViewBuilder var detail: Detail

    var body: some View {
        let stamped = model.selected.has(Place.kind, place.id)
        Button {
            tap(stamped: stamped)
        } label: {
            HStack(alignment: typeSize.isAccessibilitySize ? .firstTextBaseline : .center, spacing: 12) {
                StampMark(stamped: stamped)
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
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("\(Place.kind.rawValue)-\(place.id)")
        .accessibilityValue(stamped ? "stamped" : "not stamped")
        .accessibilityHint(stamped ? "Opens the date and Remove stamp" : "Stamps it today")
        .sensoryFeedback(.success, trigger: stamped) { old, new in !old && new }
        .listRowBackground(
            ZStack {
                palette.card
                palette.accent.opacity(list?.picked == place.id ? 0.14 : 0)
            }
        )
        .id(place.id)
        .onAppear { list?.onScreen.appeared(place.id) }
        .onDisappear { list?.onScreen.disappeared(place.id) }
    }

    private func tap(stamped: Bool) {
        list?.tapped(place, stamped: stamped)
        if !stamped { model.toggleStamp(Place.kind, place.id) }
    }
}

/// A round stamp mark, filled once the stamp is earned.
struct StampMark: View {
    @Environment(\.palette) private var palette
    let stamped: Bool
    var body: some View {
        ZStack {
            Circle().strokeBorder(stamped ? palette.accent : palette.outline, lineWidth: 2)
            if stamped { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(palette.accent) }
        }
        .frame(width: 28, height: 28)
        .fixedSize()
        .accessibilityHidden(true)
    }
}
