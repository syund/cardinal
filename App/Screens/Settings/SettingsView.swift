// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeSettings.self) private var theme
    @State private var importing = false
    @State private var tips = TipStore()
    @State private var exporting: SettingsExport?
    @State private var account = ICloudAccount()

    var body: some View {
        NavigationStack {
            ThemedList {
                AppearanceSection()
                AppIconSection()
                Section("Home field") {
                    HomeFieldPicker()
                }.themedRow()
                UnitsSection()
                GroundVisitSection()
                ICloudSection(account: account)
                BackupSection(exporting: $exporting, importing: $importing)
                Section {
                    NavigationLink("About Cardinal") { AboutView() }
                }.themedRow()
                TipJarSection(store: tips)
            }
            .navigationTitle("Settings")
            // A matching icon follows every theme change.
            .onChange(of: [
                theme.mode.rawValue, theme.theme.rawValue, theme.dayTheme.rawValue, theme.nightTheme.rawValue,
            ]) {
                AppIconChoice.apply(theme)
            }
            .task { await account.watch() }
            .task { await tips.load() }
            // One exporter for both files: on iOS 26 a view's second .fileExporter never opens.
            .fileExporter(
                isPresented: Binding(whileSet: $exporting),
                document: exporting?.file, contentType: exporting?.contentType ?? .cardinalBackup,
                defaultFilename: model.exportFilename
            ) { result in
                if case .failure(let e) = result { model.exportFailure = e.localizedDescription }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: UTType.importable) { result in
                switch result {
                case .success(let url): model.startImport(from: url)
                case .failure(let e): model.importFailure = e.localizedDescription
                }
            }
        }
    }
}
