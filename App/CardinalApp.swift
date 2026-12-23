// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI
import TipKit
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
    @State private var units: UnitSettings

    init() {
        if LaunchArguments.bool("uiTesting") {
            // A UI test starts with this device's units and departure unset.
            for key in ["unitDistance", "unitSpeed", "unitFuel", "unitAltitude", "planDeparture"] {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        let model = AppModel(
            store: CardinalApp.launchStore(), defaults: .standard, windFetcher: CardinalApp.windFetcher(),
            windStore: CardinalApp.windStore())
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
        Tips.start()
        Task { await TipStore.finishInterrupted() }
        _model = State(initialValue: model)
        _theme = State(initialValue: ThemeSettings(defaults: .standard))
        _units = State(initialValue: UnitSettings(defaults: .standard))
    }

    /// UI tests never reach the network: they get no connection, or `-demoWinds YES`'s steady westerly.
    private static func windFetcher() -> any WindFetching {
        #if DEBUG
            if LaunchArguments.bool("demoWinds") { return DemoWindFetcher() }
            if LaunchArguments.bool("uiTesting") { return OfflineWindFetcher() }
        #endif
        return OpenMeteoFetcher()
    }

    /// UI tests start with no saved forecast.
    private static func windStore() -> WindStore {
        guard LaunchArguments.bool("uiTesting") else { return .standard() }
        return WindStore(
            url: FileManager.default.temporaryDirectory.appendingPathComponent("cardinal-ui-test-winds.json"))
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
                .environment(units)
        }
    }
}

struct RootView: View {
    @Bindable var model: AppModel
    @Environment(ThemeSettings.self) private var theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.scenePhase) private var phase
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        let palette = theme.resolved(for: scheme).palette(contrast)
        ContentView()
            .onOpenURL { model.startImport(from: $0) }
            .sheet(item: $model.pendingImport) { ImportSheet(pending: $0) }
            .background { AlertWindow(model: model, tint: palette.accent, scheme: scheme) }
            .background { UndoResponder().frame(width: 0, height: 0) }
            .environment(\.palette, palette)
            .tint(palette.accent)
            .preferredColorScheme(theme.forcedScheme)
            .sceneryHorizon()
            .onChange(of: undoManager, initial: true) { model.undoManager = undoManager }
            .onReceive(NotificationCenter.default.publisher(for: .NSUndoManagerDidUndoChange)) { _ in
                model.readUndoTitles()
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSUndoManagerDidRedoChange)) { _ in
                model.readUndoTitles()
            }
            .onChange(of: phase) { if phase == .active { model.retryFile() } }
            .transaction { if LaunchArguments.bool("uiTesting") { $0.disablesAnimations = true } }
    }
}

struct ContentView: View {
    @State private var tab = LaunchArguments.string("initialTab").flatMap(AppTab.init) ?? .passport
    // UI tests and App Store screenshots start past the notice.
    @AppStorage(UseNotice.acknowledgedKey) private var acknowledgedNotice = LaunchArguments.bool("uiTesting")
    /// Unknown until a tab has been laid out.
    @State private var tabSpace: TabSpace?

    var body: some View {
        if acknowledgedNotice {
            TabView(selection: $tab) {
                Tab("Passport", systemImage: "book.closed", value: .passport) {
                    PassportView().reportsSpace(to: $tabSpace)
                }
                Tab("Museums", systemImage: "building.columns", value: .museums) {
                    MuseumsView().reportsSpace(to: $tabSpace)
                }
                Tab("Trips", systemImage: "airplane", value: .trips) { TripsView().reportsSpace(to: $tabSpace) }
                Tab("Crew", systemImage: "person.2", value: .crew) { CrewView().reportsSpace(to: $tabSpace) }
                Tab("Settings", systemImage: "gearshape", value: .settings) {
                    SettingsView().reportsSpace(to: $tabSpace)
                }
            }
            // Makes the Trips day maps' pictures, so they are ready when Trips opens.
            .background { if let tabSpace { DayMapPrewarm(tabSpace: tabSpace) } }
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
