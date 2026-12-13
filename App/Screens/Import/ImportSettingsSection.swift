// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// Keep this device's home field and trip settings, or take the backup's.
struct ImportSettingsSection: View {
    @Binding var plan: ImportPlan

    var body: some View {
        let here = plan.current.settings.home
        let there = plan.incoming.settings.home
        let homes = here != there
        Section("Home field and trip settings") {
            Picker("Home field and trip settings", selection: $plan.useBackupSettings) {
                Text(homes ? "Keep \(here)" : "Keep current").tag(false)
                Text(homes ? "Use \(there)" : "Use backup's").tag(true)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("import-settings")
        }
        .themedRow()
    }
}
