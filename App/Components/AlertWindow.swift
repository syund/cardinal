// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI
import UIKit

/// The app's own alerts (a failed save, an iCloud change, a backup that won't open or save) can come at
/// any time. Presented from the app's views, one would close whatever sheet is open. They show in
/// a window above the app instead, which lets every touch outside an alert through, so a sheet
/// stays open under them.
struct AlertWindow: UIViewRepresentable {
    let model: AppModel
    let tint: Color
    let scheme: ColorScheme

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeUIView(context: Context) -> SceneProbe {
        let probe = SceneProbe()
        probe.found = { [coordinator = context.coordinator] in coordinator.attach(to: $0) }
        return probe
    }

    func updateUIView(_ probe: SceneProbe, context: Context) {
        context.coordinator.style(tint: tint, scheme: scheme == .dark ? .dark : .light)
    }

    @MainActor
    final class Coordinator {
        private let model: AppModel
        private let host: UIHostingController<AlertHost>
        private var window: UIWindow?
        private var scheme = UIUserInterfaceStyle.unspecified

        init(model: AppModel) {
            self.model = model
            host = UIHostingController(rootView: AlertHost(model: model, tint: nil))
            host.view.backgroundColor = .clear
        }

        func attach(to scene: UIWindowScene) {
            guard window == nil else { return }
            let w = PassthroughWindow(windowScene: scene)
            w.windowLevel = .normal + 1
            w.backgroundColor = .clear
            w.rootViewController = host
            w.isHidden = false
            w.overrideUserInterfaceStyle = scheme
            window = w
        }

        func style(tint: Color, scheme: UIUserInterfaceStyle) {
            host.rootView = AlertHost(model: model, tint: tint)
            self.scheme = scheme
            window?.overrideUserInterfaceStyle = scheme
        }
    }

    /// Reports the window scene once the view is on screen.
    final class SceneProbe: UIView {
        var found: (UIWindowScene) -> Void = { _ in }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let scene = window?.windowScene { found(scene) }
        }
    }

    /// Touches that land on its empty background go to the app below.
    private final class PassthroughWindow: UIWindow {
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            let hit = super.hitTest(point, with: event)
            return hit === rootViewController?.view ? nil : hit
        }
    }
}

struct AlertHost: View {
    @Bindable var model: AppModel
    let tint: Color?

    var body: some View {
        Color.clear
            .alert(
                model.notice?.title ?? "", isPresented: Binding(whileSet: $model.notice), presenting: model.notice
            ) { _ in
            } message: {
                Text($0.message)
            }
            .background {
                Color.clear.alert(
                    "Couldn't Import", isPresented: Binding(whileSet: $model.importFailure),
                    presenting: model.importFailure
                ) { _ in
                } message: {
                    Text($0)
                }
            }
            .background {
                Color.clear.alert(
                    "Couldn't Save the File", isPresented: Binding(whileSet: $model.exportFailure),
                    presenting: model.exportFailure
                ) { _ in
                } message: {
                    Text($0)
                }
            }
            .tint(tint)
    }
}

extension Binding where Value == Bool {
    /// True while `item` holds a value; setting it to false clears `item`. For the
    /// `isPresented:presenting:` alerts and dialogs: the `item:` forms need the iOS 27 SDK, and
    /// CI builds for iOS 26 and 18 with older Xcodes.
    init<Item>(whileSet item: Binding<Item?>) {
        self.init(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
    }
}
