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
    let place: Place
    @State private var date = Date.now

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                DatePicker("Date stamped", selection: $date, in: ...Date.now, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                Button(role: .destructive) {
                    model.removeStamp(Place.kind, place.id)
                    dismiss()
                } label: {
                    Label("Remove stamp", systemImage: "xmark.circle").frame(maxWidth: .infinity, minHeight: 34)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("remove-stamp")
            }
            .padding()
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
        .presentationDetents([.large])
        .onAppear { if let d = model.selected.day(Place.kind, place.id)?.date() { date = d } }
    }
}

extension CalendarDay {
    /// "Nov 26, 2026"
    var display: String { date()?.formatted(date: .abbreviated, time: .omitted) ?? rawValue }
}
