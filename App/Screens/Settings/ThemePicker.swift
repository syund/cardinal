// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI

/// A menu of themes, showing the chosen one's name.
struct ThemePicker: View {
    let title: LocalizedStringKey
    @Binding var selection: AppTheme
    let choices: [AppTheme]

    init(_ title: LocalizedStringKey, selection: Binding<AppTheme>, choices: [AppTheme]) {
        self.title = title
        self._selection = selection
        self.choices = choices
    }

    var body: some View {
        MenuPicker(title, selection: $selection, value: Text(selection.title)) {
            ForEach(choices) { Text($0.title).tag($0) }
        }
    }
}
