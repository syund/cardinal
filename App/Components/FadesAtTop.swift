// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI

extension View {
    /// Rows scrolled up fade out over the top of the list, the way they fade under the title bar.
    /// At rest nothing fades, so the first row starts crisp.
    func fadesAtTop(_ fades: Bool = true) -> some View { modifier(TopFade(on: fades)) }
}

private struct TopFade: ViewModifier {
    let on: Bool
    /// How far the fade reaches once rows are under it. It grows with the first few points of
    /// scrolling, so it eases in rather than appearing.
    private static let depth: CGFloat = 32
    @State private var height: CGFloat = 0

    // Always the same views, on or off, so switching doesn't rebuild the list and lose its place.
    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: CGFloat.self) {
                min(max($0.contentOffset.y + $0.contentInsets.top, 0), Self.depth)
            } action: { _, new in
                height = new
            }
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: on ? height : 0)
                    Color.black
                }
                // Rows still show under the bar and the tab bar, where the list reaches into the
                // safe area.
                .ignoresSafeArea()
            }
    }
}
