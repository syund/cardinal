// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI
import UIKit

// The navigation bar's large title and search field follow one scroll view: they shrink as it
// scrolls up and stretch as it's pulled down. Left to itself the bar picks the scroll view, so on
// a screen with two columns it can follow the wrong one, and the title or search field slides over
// the other column. SwiftUI has no way to choose, so these tell UIKit directly.

extension View {
    /// The bar follows this scroll view, which must be the view this is applied to.
    func barFollows(_ follows: Bool = true) -> some View {
        background {
            if follows { BarScrollAnchor(still: false) }
        }
    }

    /// The bar follows nothing that scrolls, so its title and search field stay where they are.
    func barStaysStill(_ still: Bool = true) -> some View {
        background {
            if still { BarScrollAnchor(still: true) }
        }
    }
}

private struct BarScrollAnchor: UIViewRepresentable {
    let still: Bool

    func makeUIView(context: Context) -> Anchor { Anchor(still: still) }
    func updateUIView(_ anchor: Anchor, context: Context) { anchor.setNeedsLayout() }

    /// A scroll view itself, so that when the bar should stay still it can follow this one, which
    /// never scrolls. Otherwise it sits behind a scroll view, the same size, and finds it by its
    /// frame: a background is laid out beside the view it's behind, not inside it.
    final class Anchor: UIScrollView {
        private let still: Bool

        init(still: Bool) {
            self.still = still
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            isScrollEnabled = false
            scrollsToTop = false
            contentInsetAdjustmentBehavior = .never
        }

        required init?(coder: NSCoder) { fatalError("not used") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            attach()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            attach()
        }

        private func attach() {
            guard window != nil, let screen = screenController,
                let target = still ? self : scrollView(in: screen.view),
                screen.contentScrollView(for: .top) !== target
            else { return }
            screen.setContentScrollView(target, for: .top)
        }

        /// The view controller the navigation bar shows: the one directly inside the navigation
        /// controller, on the way up from here.
        private var screenController: UIViewController? {
            var controller: UIViewController?
            for responder in sequence(first: next, next: { $0?.next }) {
                if responder is UINavigationController { return controller }
                if let c = responder as? UIViewController { controller = c }
            }
            return nil
        }

        /// The scroll view this is behind: the smallest one around it. A list's scroll view reaches
        /// under the bars, so it can be taller than the space the list was given, and wider where
        /// the tab bar is at the side, on a folded iPhone Duo.
        private func scrollView(in root: UIView) -> UIScrollView? {
            let frame = convert(bounds, to: nil).insetBy(dx: 1, dy: 1)
            var found: (scroll: UIScrollView, area: CGFloat)?
            var queue = [root]
            while !queue.isEmpty {
                let view = queue.removeFirst()
                queue += view.subviews
                guard let scroll = view as? UIScrollView, !(scroll is Anchor) else { continue }
                let other = scroll.convert(scroll.bounds, to: nil)
                let area = other.width * other.height
                if other.contains(frame), area < found?.area ?? .infinity { found = (scroll, area) }
            }
            return found?.scroll
        }
    }
}
