// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI

/// The home screen icon: the one matching the theme settings, or one theme's.
struct AppIconSection: View {
    @Environment(ThemeSettings.self) private var theme
    @Environment(\.palette) private var palette
    @State private var icon = AppIconChoice.current

    var body: some View {
        Section {
            AppIconRow(choice: .matchTheme, current: $icon) {
                IconPreview(theme: theme.mode == .dayNight ? theme.dayTheme : theme.theme)
            } title: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Match theme")
                    Text(
                        theme.mode == .dayNight
                            ? "\(theme.dayTheme.title) by day, \(theme.nightTheme.title) at night"
                            : theme.theme.title
                    )
                    .font(.caption).foregroundStyle(palette.inkSecondary)
                }
            }
            ForEach(AppTheme.allCases) { t in
                AppIconRow(choice: .fixed(t), current: $icon) {
                    IconPreview(theme: t)
                } title: {
                    Text(t.title)
                }
            }
        } header: {
            Text("App icon")
        }.themedRow()
    }
}
