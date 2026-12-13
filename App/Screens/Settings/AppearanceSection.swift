// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI

/// One theme, or a day theme and a night theme that follow the system.
struct AppearanceSection: View {
    @Environment(ThemeSettings.self) private var theme

    var body: some View {
        @Bindable var theme = theme
        Section {
            MenuPicker("Mode", selection: $theme.mode, value: Text(theme.mode.title)) {
                ForEach(AppearanceMode.allCases) { Text($0.title).tag($0) }
            }
            if theme.mode == .single {
                ThemePicker("Theme", selection: $theme.theme, choices: AppTheme.allCases)
            } else {
                ThemePicker("Day theme", selection: $theme.dayTheme, choices: AppTheme.choices(for: .light))
                ThemePicker("Night theme", selection: $theme.nightTheme, choices: AppTheme.choices(for: .dark))
            }
        } header: {
            Text("Appearance")
        }.themedRow()
    }
}
