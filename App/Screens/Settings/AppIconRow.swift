// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI

/// One icon choice, checked when it is the current one.
struct AppIconRow<Preview: View, Title: View>: View {
    @Environment(ThemeSettings.self) private var theme
    @Environment(\.palette) private var palette
    let choice: AppIconChoice
    @Binding var current: AppIconChoice
    @ViewBuilder let preview: Preview
    @ViewBuilder let title: Title

    var body: some View {
        Button(action: choose) {
            HStack {
                preview
                title
                Spacer()
                if current == choice { Image(systemName: "checkmark").foregroundStyle(palette.accent) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(current == choice ? .isSelected : [])
    }

    private func choose() {
        AppIconChoice.choose(choice, themes: theme)
        current = choice
    }
}
