// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI
import UIKit

// iOS can leave a navigation bar in light mode after the app has gone dark, until the app is quit.
// Its title is then black on a dark theme, and its search field and buttons are hard to read. This
// keeps the bar in the theme's light or dark mode, and puts it back when it changes to the other.
//
// It also sets the title's color, the same white or black iOS uses, for a title that would keep its
// old color in a bar that has the right mode. SwiftUI has no title color on iOS 18, so that is done
// on the UIKit bar. When the app no longer supports iOS 18, look again at
// `ToolbarItem(placement: .largeTitle)`, which is iOS 26 and later: it needs no UIKit, but it sat
// the title and the list about 11 points higher on iOS 27.3, and it covers neither the small title
// nor the rest of the bar.

extension View {
    /// Keeps the navigation bar in the theme's light or dark mode. For a view inside a
    /// `NavigationStack`; `themedBackdrop()` includes it.
    func themedBar() -> some View { modifier(ThemedBar()) }
}

private struct ThemedBar: ViewModifier {
    @Environment(ThemeSettings.self) private var theme
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.background { BarStyle(style: theme.resolved(for: scheme).isDark ? .dark : .light) }
    }
}

private struct BarStyle: UIViewRepresentable {
    let style: UIUserInterfaceStyle

    func makeUIView(context: Context) -> Probe { Probe(style: style) }
    func updateUIView(_ probe: Probe, context: Context) { probe.style = style }

    /// Finds the navigation bar once it is on screen.
    final class Probe: UIView {
        var style: UIUserInterfaceStyle { didSet { apply() } }
        private weak var bar: UINavigationBar?
        private var watch: (any UITraitChangeRegistration)?

        init(style: UIUserInterfaceStyle) {
            self.style = style
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) { fatalError("not used") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let bar, let watch { bar.unregisterForTraitChanges(watch) }
            watch = nil
            bar =
                window == nil
                ? nil
                : sequence(first: self as UIResponder, next: \.next)
                    .lazy.compactMap { $0 as? UINavigationController }.first?.navigationBar
            watch = bar?.registerForTraitChanges([UITraitUserInterfaceStyle.self]) {
                [weak self] (_: UINavigationBar, _) in self?.apply()
            }
            apply()
        }

        private func apply() {
            guard let bar else { return }
            if bar.overrideUserInterfaceStyle != style { bar.overrideUserInterfaceStyle = style }
            let color = style == .dark ? UIColor.white : .black
            bar.largeTitleTextAttributes = (bar.largeTitleTextAttributes ?? [:]).merging([.foregroundColor: color]) {
                $1
            }
            bar.titleTextAttributes = (bar.titleTextAttributes ?? [:]).merging([.foregroundColor: color]) { $1 }
        }
    }
}
