// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI
import UIKit

/// Starts Cardinal, or an empty app when unit tests run inside it, so the tests start without
/// opening the real logbook, iCloud or the App Store.
@main
enum Launch {
    static func main() {
        #if DEBUG
            if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
                TestHost.main()
                return
            }
        #endif
        CardinalApp.main()
    }
}

#if DEBUG
    /// The app the unit tests run in: one empty window, which a test purchase needs to show its sheet.
    struct TestHost: App {
        var body: some Scene { WindowGroup { EmptyView() } }
    }
#endif

struct CardinalApp: App {
    @State private var model: AppModel
    @State private var theme: ThemeSettings

    init() {
        let model = AppModel(store: CardinalApp.launchStore(), defaults: .standard)
        // UI tests run faster and steadier without animations.
        if LaunchArguments.bool("uiTesting") { UIView.setAnimationsEnabled(false) }
        #if DEBUG
            if LaunchArguments.bool("demoData") { model.loadDemoData() }
            if LaunchArguments.bool("mapAudit") { MapAudit.run(model.catalog) }
            if let path = LaunchArguments.string("importFile") {  // UI tests: skip the Files picker
                model.startImport(from: URL(fileURLWithPath: path))
            }
        #endif
        if !LaunchArguments.bool("uiTesting") { model.resumeSync() }
        Task { await TipStore.finishInterrupted() }
        _model = State(initialValue: model)
        _theme = State(initialValue: ThemeSettings(defaults: .standard))
    }

    /// UI tests pass -uiTesting to get a fresh private folder.
    private static func launchStore() -> FileStore {
        guard LaunchArguments.bool("uiTesting") else { return .standard() }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cardinal-ui-test", isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        return FileStore(url: dir.appendingPathComponent("logbook.json"))
    }

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                .environment(model)
                .environment(theme)
        }
    }
}

struct RootView: View {
    @Bindable var model: AppModel
    @Environment(ThemeSettings.self) private var theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let palette = theme.resolved(for: scheme).palette(contrast)
        ContentView()
            .onOpenURL { model.startImport(from: $0) }
            .sheet(item: $model.pendingImport) { ImportSheet(pending: $0) }
            .background { AlertWindow(model: model, tint: palette.accent, scheme: scheme) }
            .environment(\.palette, palette)
            .tint(palette.accent)
            .preferredColorScheme(theme.forcedScheme)
            .sceneryHorizon()
            .onChange(of: phase) { if phase == .active { model.reopenIfUnread() } }
            .transaction { if LaunchArguments.bool("uiTesting") { $0.disablesAnimations = true } }
    }
}

struct ContentView: View {
    @State private var tab = LaunchArguments.string("initialTab") ?? "passport"
    // UI tests and App Store screenshots start past the notice.
    @AppStorage(UseNotice.acknowledgedKey) private var acknowledgedNotice = LaunchArguments.bool("uiTesting")

    var body: some View {
        if acknowledgedNotice {
            TabView(selection: $tab) {
                PassportView().tag("passport").tabItem { Label("Passport", systemImage: "book.closed") }
                MuseumsView().tag("museums").tabItem { Label("Museums", systemImage: "building.columns") }
                TripsView().tag("trips").tabItem { Label("Trips", systemImage: "airplane") }
                CrewView().tag("crew").tabItem { Label("Crew", systemImage: "person.2") }
                SettingsView().tag("settings").tabItem { Label("Settings", systemImage: "gearshape") }
            }
        } else {
            NavigationStack {
                UseNotice { acknowledgedNotice = true }
            }
        }
    }
}

/// Launch arguments from the UI tests and the App Store screenshot script, such as
/// `-uiTesting YES`. Release builds ignore them, so a shipped app always uses its real logbook.
enum LaunchArguments {
    static func bool(_ key: String) -> Bool {
        #if DEBUG
            UserDefaults.standard.bool(forKey: key)
        #else
            false
        #endif
    }

    static func string(_ key: String) -> String? {
        #if DEBUG
            UserDefaults.standard.string(forKey: key)
        #else
            nil
        #endif
    }
}
