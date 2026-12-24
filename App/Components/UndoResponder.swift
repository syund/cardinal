// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI
import UIKit

/// UIKit offers "Undo" on a shake only to a window that has a first responder, and a SwiftUI
/// screen has none until a text field is tapped. This invisible view holds that place whenever
/// nothing else does, so the undo manager the window hands to `AppModel` is the one a shake asks.
struct UndoResponder: UIViewRepresentable {
    func makeUIView(context: Context) -> Responder { Responder() }
    func updateUIView(_ view: Responder, context: Context) {}

    final class Responder: UIView {
        override var canBecomeFirstResponder: Bool { true }

        /// Stands in for the keyboard, which iOS 26 brings up over an open menu for whatever view
        /// is first responder, even one that takes no text.
        private let noKeyboard = UIView()
        override var inputView: UIView? { noKeyboard }

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            // A text field that was editing gives the place back when its keyboard goes away.
            for name in [UIResponder.keyboardDidHideNotification, UIApplication.didBecomeActiveNotification] {
                NotificationCenter.default.addObserver(self, selector: #selector(claim), name: name, object: nil)
            }
        }

        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            claim()
        }

        @objc private func claim() {
            guard window != nil else { return }
            // Asked on the next turn of the run loop, after a field that is resigning has finished.
            DispatchQueue.main.async { [weak self] in
                // A text field being edited keeps its place.
                guard let self, window != nil, Self.firstResponder() == nil else { return }
                becomeFirstResponder()
            }
        }

        /// The current first responder, found by sending an action along the responder chain.
        private static var found: UIResponder?

        private static func firstResponder() -> UIResponder? {
            found = nil
            UIApplication.shared.sendAction(#selector(UIResponder.noteAsFirstResponder), to: nil, from: nil, for: nil)
            defer { found = nil }
            return found
        }

        fileprivate static func note(_ responder: UIResponder) { found = responder }
    }
}

extension UIResponder {
    @objc fileprivate func noteAsFirstResponder() { UndoResponder.Responder.note(self) }
}
