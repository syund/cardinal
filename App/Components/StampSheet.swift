// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// A stamp you already have: change its date, or take it off.
struct StampSheet<Place: StampPlace>: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var palette
    let place: Place
    @State private var date = Date.now
    /// The sheet opens just tall enough for the calendar and the remove button; the grabber
    /// still opens it to full height.
    @State private var contentHeight: CGFloat = 540
    @State private var chromeHeight: CGFloat = 100
    @State private var detent = PresentationDetent.height(640)

    private var fitHeight: CGFloat { contentHeight + chromeHeight }

    private var calendar: some View {
        DatePicker("Date stamped", selection: $date, in: ...Date.now, displayedComponents: .date)
            .datePickerStyle(.graphical)
    }

    private var removeButton: some View {
        Button(role: .destructive) {
            model.removeStamp(Place.kind, place.id)
            dismiss()
        } label: {
            Label("Remove Stamp", systemImage: "xmark.circle").frame(maxWidth: .infinity, minHeight: 34)
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier("remove-stamp")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    calendar
                    removeButton
                }
                .padding([.horizontal, .bottom])
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: {
                    contentHeight = $0
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .onGeometryChange(for: CGFloat.self) {
                $0.safeAreaInsets.top + $0.safeAreaInsets.bottom
            } action: {
                chromeHeight = $0
            }
            .themedBar()
            .navigationTitle(place.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text(place.title).font(.headline)
                        Text(place.subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                }
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        model.setStampDay(Place.kind, place.id, CalendarDay(date))
                        dismiss()
                    }
                    .accessibilityIdentifier("save-stamp")
                }
            }
        }
        .presentationDetents([.height(fitHeight), .large], selection: $detent)
        .presentationDragIndicator(.visible)
        // The theme's card color, so the sheet looks like part of the theme and not the system's gray.
        .presentationBackground(palette.card)
        .onChange(of: fitHeight) { old, new in
            if detent == .height(old) { detent = .height(new) }
        }
        .onAppear { if let d = model.selected.day(Place.kind, place.id)?.date() { date = d } }
    }
}

extension CalendarDay {
    /// "Nov 26, 2026"
    var display: String { date()?.formatted(date: .abbreviated, time: .omitted) ?? rawValue }
}
