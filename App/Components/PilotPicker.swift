// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI

struct PilotPicker: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if model.pilots.count > 1 {
            @Bindable var model = model
            let picker = Picker("Pilot", selection: $model.selectedID) {
                ForEach(model.pilots) { Text($0.name).tag($0.id) }
            }
            // Segments stop being legible past four names.
            if model.pilots.count <= 4 {
                picker.pickerStyle(.segmented).accessibilityIdentifier("pilot-picker")
            } else {
                picker.pickerStyle(.menu).accessibilityIdentifier("pilot-picker")
            }
        }
    }
}
