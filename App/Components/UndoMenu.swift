// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI

/// Undo and Redo in a screen's toolbar, once there is something to take back. Each says what it takes
/// back, which may be off the screen or another pilot's.
struct UndoMenu: ToolbarContent {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undoManager

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            if model.undoTitle != nil || model.redoTitle != nil {
                Menu("Undo", systemImage: "arrow.uturn.backward") {
                    if let title = model.undoTitle {
                        Button(title, systemImage: "arrow.uturn.backward") { undoManager?.undo() }
                    }
                    if let title = model.redoTitle {
                        Button(title, systemImage: "arrow.uturn.forward") { undoManager?.redo() }
                    }
                }
                .accessibilityIdentifier("undo-menu")
            }
        }
    }
}
