// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// The photo of a box, at full width, with its date and whether to keep it. Its buttons set
/// their own colors: the list row the scan opens from sets the text color, which covers the tint.
struct ScanItemEditor: View {
    @Binding var item: PassportScanModel.Item
    let photo: UIImage?
    let title: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var palette

    var body: some View {
        NavigationStack {
            Form {
                Section { ScanPhoto(image: photo).frame(height: 220).listRowInsets(EdgeInsets()) }
                Section {
                    Toggle("Keep This Stamp", isOn: $item.kept)
                }
                if item.id.isDated { Section("Date Stamped") { date } }
            }
            .themedBar()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        item.review()
                        dismiss()
                    }
                    .foregroundStyle(palette.accent)
                }
            }
        }
    }

    @ViewBuilder private var date: some View {
        if let day = item.day, let date = day.date() {
            DatePicker(
                "Date stamped",
                selection: Binding(get: { date }, set: { item.day = CalendarDay($0) }),
                in: ...Date.now, displayedComponents: .date
            )
            .datePickerStyle(.graphical)
            Button("No Date", role: .destructive) { item.day = nil }.foregroundStyle(.red)
        } else {
            Button("Add Date") { item.day = CalendarDay(.now) }.foregroundStyle(palette.accent)
        }
    }
}
