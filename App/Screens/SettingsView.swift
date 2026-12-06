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
    @Environment(\.palette) private var palette
    @State private var importing = false
    @State private var tips = TipStore()
    @State private var icon = AppIconChoice.current
    @State private var exporting: Export?
    @State private var account = ICloudAccount()

    var body: some View {
        @Bindable var theme = theme
        NavigationStack {
            ThemedList {
                Section {
                    MenuPicker("Mode", selection: $theme.mode, value: Text(theme.mode.title)) {
                        ForEach(AppearanceMode.allCases) { Text($0.title).tag($0) }
                    }
                    if theme.mode == .single {
                        themePicker("Theme", selection: $theme.theme, choices: AppTheme.allCases)
                    } else {
                        themePicker("Day theme", selection: $theme.dayTheme, choices: AppTheme.choices(for: .light))
                        themePicker("Night theme", selection: $theme.nightTheme, choices: AppTheme.choices(for: .dark))
                    }
                } header: {
                    Text("Appearance")
                }.themedRow()
                Section {
                    iconRow(.matchTheme) {
                        IconPreview(theme: theme.mode == .dayNight ? theme.dayTheme : theme.theme)
                    } title: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Match theme")
                            Text(
                                theme.mode == .dayNight
                                    ? "\(theme.dayTheme.title) by day, \(theme.nightTheme.title) at night"
                                    : theme.theme.title
                            )
                            .font(.caption).foregroundStyle(palette.inkSecondary)
                        }
                    }
                    ForEach(AppTheme.allCases) { t in
                        iconRow(.fixed(t)) {
                            IconPreview(theme: t)
                        } title: {
                            Text(t.title)
                        }
                    }
                } header: {
                    Text("App icon")
                }.themedRow()
                Section("Home field") {
                    HomeFieldPicker()
                }.themedRow()
                Section {
                    ForEach(model.catalog.groundVisitChoices) { a in
                        Toggle(
                            isOn: Binding(
                                get: { model.groundVisits.contains(a.id) }, set: { model.setGroundVisit(a.id, $0) })
                        ) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(a.id) — \(a.name)")
                                if a.groundVisit {
                                    Text("Inside the DC Flight Restricted Zone").font(.caption).foregroundStyle(
                                        palette.inkSecondary)
                                }
                            }
                        }
                        .accessibilityIdentifier("ground-\(a.id)")
                    }
                } header: {
                    Label("Go by car, not plane", systemImage: "car.fill")
                }.themedRow()
                iCloudSection
                dataSection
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
            // One exporter for both files: on iOS 26 a view's second .fileExporter never opens. The
            // file is made only while the exporter is open, not every time Settings redraws.
            .fileExporter(
                isPresented: Binding(get: { exporting != nil }, set: { if !$0 { exporting = nil } }),
                document: exportFile, contentType: exporting?.contentType ?? .cardinalBackup,
                defaultFilename: model.exportFilename
            ) { _ in }
            .fileImporter(isPresented: $importing, allowedContentTypes: UTType.importable) { result in
                switch result {
                case .success(let url): model.startImport(from: url)
                case .failure(let e): model.importFailure = e.localizedDescription
                }
            }
        }
    }

    // MARK: iCloud

    private var iCloudSection: some View {
        Section {
            syncToggle(
                "Sync pilots and stamps", id: "sync-logbook",
                isOn: Binding(get: { model.sync != nil }, set: { model.setSyncsLogbook($0) }),
                detail: logbookDetail)
        } header: {
            Text("iCloud")
        }.themedRow()
    }

    private var logbookDetail: Text {
        guard let sync = model.sync else { return Text("Share your pilots and stamps with your other devices.") }
        switch sync.status {
        case .syncing: return Text("Syncing…")
        case .synced(let date): return Text("Last synced \(date.formatted(date: .omitted, time: .shortened))")
        case .failed(let message): return Text(verbatim: message)
        }
    }

    /// A switch with its state beside it. When iCloud is unavailable the switch is off and disabled
    /// and the reason replaces the description. A switch that is already on stays usable so it can be turned off.
    private func syncToggle(_ title: LocalizedStringKey, id: String, isOn: Binding<Bool>, detail: Text) -> some View {
        let reason: String? = if case .unavailable(let why) = account.state { why } else { nil }
        return Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                (reason.map { Text(verbatim: $0) } ?? detail).font(.caption).foregroundStyle(palette.inkSecondary)
            }
        }
        .disabled(reason != nil && !isOn.wrappedValue)
        .accessibilityIdentifier(id)
    }

    private enum Export {
        case backup, stamps

        var contentType: UTType { self == .backup ? .cardinalBackup : .commaSeparatedText }
    }

    private var exportFile: ExportFile? {
        switch exporting {
        case .backup: (try? model.exportData()).map(ExportFile.init)
        case .stamps: ExportFile(data: Data(model.exportCSV().utf8))
        case nil: nil
        }
    }

    private var dataSection: some View {
        Section {
            ShareLink(
                item: BackupFile(archive: model.backup(), name: model.exportFilename),
                preview: SharePreview("\(model.exportFilename).cardinal")
            ) {
                RowLabel(title: "Send backup", detail: "AirDrop, Messages, or Mail", icon: "square.and.arrow.up")
            }
            Button {
                exporting = .backup
            } label: {
                RowLabel(title: "Save backup to Files", icon: "folder")
            }
            .accessibilityIdentifier("export-json")
            Button {
                importing = true
            } label: {
                RowLabel(title: "Import backup", detail: "Open a backup file", icon: "square.and.arrow.down")
            }
            .accessibilityIdentifier("import")
            Button {
                exporting = .stamps
            } label: {
                RowLabel(title: "Export stamps as CSV", detail: "For Numbers or Excel", icon: "tablecells")
            }
        } header: {
            Text("Backup")
        } footer: {
            Text("Backups contain all pilots, stamps, and settings.")
        }
        .themedRow()
    }

    private func iconRow<Preview: View, Title: View>(
        _ choice: AppIconChoice, @ViewBuilder preview: () -> Preview,
        @ViewBuilder title: () -> Title
    ) -> some View {
        Button {
            AppIconChoice.choose(choice, themes: theme)
            icon = choice
        } label: {
            HStack {
                preview()
                title()
                Spacer()
                if icon == choice { Image(systemName: "checkmark").foregroundStyle(palette.accent) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(icon == choice ? .isSelected : [])
    }

    private func themePicker(_ title: LocalizedStringKey, selection: Binding<AppTheme>, choices: [AppTheme])
        -> some View
    {
        MenuPicker(title, selection: selection, value: Text(selection.wrappedValue.title)) {
            ForEach(choices) { Text($0.title).tag($0) }
        }
    }
}
