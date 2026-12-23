// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI

/// The room the tab bar leaves a tab's screen.
struct TabSpace: Equatable {
    /// Inside the bars.
    let size: CGSize
    /// What the tabs take after the screen, where they run down the side, as on an iPhone Duo.
    let trailing: CGFloat
    /// Including the bars, which is the width an iPad has on its side.
    let fullHeight: CGFloat
}

extension View {
    /// Keeps `space` at the room this tab's screen has.
    func reportsSpace(to space: Binding<TabSpace?>) -> some View {
        // Read from an empty view, which always fills the tab.
        background {
            Color.clear.onGeometryChange(for: TabSpace.self) {
                TabSpace(
                    size: $0.size, trailing: $0.safeAreaInsets.trailing,
                    fullHeight: $0.size.height + $0.safeAreaInsets.top + $0.safeAreaInsets.bottom)
            } action: {
                space.wrappedValue = $0
            }
        }
    }
}
