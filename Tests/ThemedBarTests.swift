// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import MapKit
import SwiftUI
import Testing
import UIKit

@testable import Cardinal

/// The navigation bar goes back to the theme's light or dark mode when iOS leaves it in the other.
@MainActor
struct ThemedBarTests {
    private let scratch = Scratch()

    /// SwiftUI gives a screen with a map a title style of its own.
    enum Screen: CaseIterable { case largeTitle, smallTitle, map }

    private func view(_ screen: Screen) -> some View {
        NavigationStack {
            VStack {
                if screen == .map { Map() }
                Text("Row")
            }
            .themedBackdrop()
            .navigationTitle("Trips")
            .navigationBarTitleDisplayMode(screen == .smallTitle ? .inline : .large)
        }
        .environment(ThemeSettings(defaults: scratch.defaults()))
    }

    private func views<V: UIView>(_ type: V.Type, in root: UIView) -> [V] {
        (root as? V).map { [$0] } ?? root.subviews.flatMap { views(type, in: $0) }
    }

    /// Whether the bar and every title in it are drawn for `style`.
    private func suits(_ style: UIUserInterfaceStyle, _ bar: UINavigationBar) -> Bool {
        let titles = views(UILabel.self, in: bar).filter { $0.text == "Trips" }
        let wanted: CGFloat = style == .dark ? 1 : 0
        return bar.traitCollection.userInterfaceStyle == style && !titles.isEmpty
            && titles.allSatisfy {
                var white: CGFloat = -1
                $0.textColor.resolvedColor(with: $0.traitCollection).getWhite(&white, alpha: nil)
                return abs(white - wanted) < 0.01
            }
    }

    private func settles(_ met: () -> Bool) async throws -> Bool {
        for _ in 0..<60 {
            if met() { return true }
            try await Task.sleep(for: .milliseconds(100))
        }
        return met()
    }

    @Test(arguments: Screen.allCases)
    func aBarLeftInLightModeGoesBackToTheDarkTheme(screen: Screen) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = UIHostingController(rootView: view(screen))
        window.isHidden = false
        defer { window.isHidden = true }

        #expect(try await settles { views(UINavigationBar.self, in: window).first.map { suits(.light, $0) } ?? false })
        let bar = try #require(views(UINavigationBar.self, in: window).first)
        window.overrideUserInterfaceStyle = .dark
        #expect(try await settles { suits(.dark, bar) }, "the bar follows the theme into dark mode")

        bar.overrideUserInterfaceStyle = .light
        // The bar takes the change with the next screen update, and only then can it go back.
        try await Task.sleep(for: .seconds(1))
        #expect(try await settles { suits(.dark, bar) }, "the bar goes back to dark mode")
    }
}
