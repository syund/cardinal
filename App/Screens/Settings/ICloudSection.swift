// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI

/// The iCloud sync switch, with its state beside it.
struct ICloudSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    let account: ICloudAccount

    /// When iCloud is unavailable the switch is off and disabled and the reason replaces the
    /// description. A switch that is already on stays usable so it can be turned off.
    var body: some View {
        // The setter starts or stops sync, so the switch shows whether sync runs, not a stored value.
        let isOn = Binding(get: { model.sync != nil }, set: { model.setSyncsLogbook($0) })
        let reason: String? = if case .unavailable(let why) = account.state { why } else { nil }
        Section {
            Toggle(isOn: isOn) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sync pilots and stamps")
                    (reason.map { Text(verbatim: $0) } ?? detail).font(.caption).foregroundStyle(palette.inkSecondary)
                }
            }
            .disabled(reason != nil && !isOn.wrappedValue)
            .accessibilityIdentifier("sync-logbook")
        } header: {
            Text("iCloud")
        }.themedRow()
    }

    private var detail: Text {
        guard let sync = model.sync else {
            return Text("Keeps your pilots, stamps, and trip settings the same on all your devices.")
        }
        switch sync.status {
        case .syncing: return Text("Syncing…")
        case .synced(let date):
            let isToday = Calendar.current.isDateInToday(date)
            return Text("Last synced \(date.formatted(date: isToday ? .omitted : .abbreviated, time: .shortened))")
        case .failed(let message): return Text(verbatim: message)
        }
    }
}
