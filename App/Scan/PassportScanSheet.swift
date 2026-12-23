// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import AVFoundation
import CardinalCore
import PhotosUI
import SwiftUI
import TipKit
import VisionKit

/// Photos of a paper passport in, stamps out. Each box found is shown beside its photo, so the
/// pilot checks it before anything reaches the logbook.
struct PassportScanSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var scan = PassportScanModel()
    @State private var picked: [PhotosPickerItem] = []
    @State private var camera = false
    @State private var cameraProblem: CameraProblem?
    @State private var asksToDiscard = false
    @State private var editing: PassportPlace?
    /// The pilot here the stamps go to, or nil for a new pilot. Choosing the pilot and then
    /// merge or overwrite keeps the menu one entry per pilot.
    @State private var pilotID: String?
    @State private var mode: ScanMode
    @State private var name = ""
    /// For a merge: whether a stamp the pilot has takes the passport's date.
    @State private var scannedDates = false
    /// Until stamps are found the sheet opens just tall enough for the ways in and what they
    /// say, at any text size; the grabber still opens it to full height. Found stamps open it
    /// to full height.
    @State private var startContent: CGFloat = 170
    @State private var bars = EdgeInsets(top: 70, leading: 0, bottom: 34, trailing: 0)
    @State private var detent = PresentationDetent.height(274)

    /// Why the camera gave no pages.
    private enum CameraProblem { case notAllowed, stopped }

    private static var cameraIsOff: Bool {
        [.denied, .restricted].contains(AVCaptureDevice.authorizationStatus(for: .video))
    }

    private var startHeight: CGFloat { (startContent + bars.top + bars.bottom).rounded(.up) }

    init(into destination: ImportPlan.Destination = .new) {
        switch destination {
        case .merge(let id): (_pilotID, _mode) = (State(initialValue: id), State(initialValue: .merge))
        case .overwrite(let id): (_pilotID, _mode) = (State(initialValue: id), State(initialValue: .overwrite))
        case .new, .skip: (_pilotID, _mode) = (State(initialValue: nil), State(initialValue: .merge))
        }
    }

    var body: some View {
        NavigationStack {
            ThemedList {
                if scan.items.isEmpty {
                    start
                } else {
                    if let reading = scan.reading { Section { progress(reading) }.themedRow() }
                    if hasProblems { Section { problems }.themedRow() }
                    found
                    addMore
                    target
                    removed
                    confirm
                }
            }
            // Sizes, not positions, so the sheet's own movement doesn't change them.
            .onScrollGeometryChange(for: CGFloat.self) {
                $0.contentSize.height
            } action: { _, height in
                if scan.items.isEmpty && scan.reading == nil && height > 0 { startContent = height }
            }
            .onGeometryChange(for: EdgeInsets.self) {
                $0.safeAreaInsets
            } action: {
                if $0.top > 0 { bars = $0 }
            }
            .navigationTitle("Scan Passport")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    // The list row this opens from sets the text color, which would cover the tint.
                    Button("Cancel") {
                        if scan.items.isEmpty { close() } else { asksToDiscard = true }
                    }
                    .foregroundStyle(palette.accent)
                    .confirmationDialog(
                        "Discard the stamps found in this scan?", isPresented: $asksToDiscard, titleVisibility: .visible
                    ) {
                        Button("Discard Scan", role: .destructive, action: close)
                        Button("Keep Scan", role: .cancel) {}
                    }
                }
            }
            .sheet(item: Binding(get: { editing.map(EditingPlace.init) }, set: { editing = $0?.place })) { e in
                if let i = scan.items.firstIndex(where: { $0.id == e.place }) {
                    ScanItemEditor(
                        item: $scan.items[i], photo: scan.items[i].photo, title: model.catalog.title(e.place))
                }
            }
            .fullScreenCover(isPresented: $camera) {
                DocumentCamera { result in
                    camera = false
                    switch result {
                    case .success(let photos): scan.add(photos, today: model.today)
                    case .failure: cameraProblem = Self.cameraIsOff ? .notAllowed : .stopped
                    }
                }
                .ignoresSafeArea()
            }
            .onChange(of: picked) { _, items in
                guard !items.isEmpty else { return }
                picked = []
                cameraProblem = nil
                scan.add(items.map(Self.photo), today: model.today)
            }
        }
        .presentationDetents([.height(startHeight), .large], selection: $detent)
        .presentationDragIndicator(.visible)
        // Only Cancel throws away stamps the pilot has checked.
        .interactiveDismissDisabled(scan.hasWork)
        .onChange(of: startHeight) { _, height in
            if detent != .large { detent = .height(height) }
        }
        .onChange(of: scan.items.isEmpty) { _, empty in
            if !empty { detent = .large }
        }
        .onChange(of: scan.reading == nil) { _, finished in
            guard finished else { return }
            let result = AttributedString(localized: "^[\(scan.items.count) stamp](inflect: true) found")
            AccessibilityNotification.Announcement(result).post()
        }
    }

    private func close() {
        scan.cancel()
        dismiss()
    }

    /// A picked photo, which may have to come from iCloud first.
    private static func photo(_ item: PhotosPickerItem) -> PassportScanModel.Photo {
        {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                throw PassportPhoto.Failure.unreadable
            }
            return try await PassportPhoto.upright(data)
        }
    }

    // MARK: Sections

    private var start: some View {
        Section {
            sources.disabled(scan.reading != nil)
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                if let reading = scan.reading {
                    progress(reading)
                } else {
                    if hasProblems { problems }
                    unnamedNote
                    if scan.photosRead == 0 && scan.withoutPage == 0 {
                        Text("Take one photo of each open spread. Photos are read on this device and not kept.")
                    } else if scan.photosRead > 0 && scan.unnamedStamps == 0 {
                        Text("No stamps found.")
                    }
                }
            }
        }.themedRow()
    }

    private func progress(_ reading: (done: Int, of: Int)) -> some View {
        ProgressView("Reading photo \(min(reading.done + 1, reading.of)) of \(reading.of)")
    }

    private var hasProblems: Bool { scan.failures > 0 || cameraProblem != nil }

    private var problems: some View {
        VStack(alignment: .leading, spacing: 6) {
            Group {
                if scan.unread > 0 { Text("^[\(scan.unread) photo](inflect: true) could not be read.") }
                if scan.withoutPage > 0 {
                    Text(
                        "No passport page was seen in ^[\(scan.withoutPage) photo](inflect: true). Photograph one open spread at a time, flat and filling the frame."
                    )
                }
                if scan.failures > 0 {
                    FlowLayout(spacing: 20, lineSpacing: 0) {
                        if scan.unread > 0 {
                            Button(action: scan.retryFailed) {
                                Text("Try Again").frame(minHeight: 44).contentShape(.rect)
                            }
                            .accessibilityIdentifier("scan-retry")
                        }
                        Button(action: scan.leaveOutFailed) {
                            Text("Leave Out").frame(minHeight: 44).contentShape(.rect)
                        }
                        .accessibilityIdentifier("scan-leave-out")
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(palette.accent)
                }
                switch cameraProblem {
                case .stopped: Text("The camera stopped before the pages were saved. Scan them again.")
                case .notAllowed: Text("Cardinal isn't allowed to use the camera.")
                case nil: EmptyView()
                }
            }
            .foregroundStyle(palette.error)
            if cameraProblem == .notAllowed, let settings = URL(string: UIApplication.openSettingsURLString) {
                Link("Allow It in Settings", destination: settings).foregroundStyle(palette.accent)
            }
        }
    }

    @ViewBuilder private var sources: some View {
        // Only where there is a camera to scan with.
        if VNDocumentCameraViewController.isSupported && UIImagePickerController.isSourceTypeAvailable(.camera) {
            Button {
                cameraProblem = Self.cameraIsOff ? .notAllowed : nil
                camera = cameraProblem == nil
            } label: {
                RowLabel(title: "Scan Pages", icon: "doc.viewfinder")
            }
            .accessibilityIdentifier("scan-camera")
        }
        // Made here: older SDKs don't run the picker's label closure on the main actor.
        let label = RowLabel(title: "Choose Photos", icon: "photo.on.rectangle")
        PhotosPicker(selection: $picked, matching: .images) { label }
            .accessibilityIdentifier("scan-photos")
    }

    private var found: some View {
        Section {
            ForEach($scan.items) { $item in
                ScanItemRow(
                    item: $item, photo: item.photo, title: model.catalog.title(item.id),
                    change: item.kept && !allNew ? outcome?.changes.first { $0.place == item.id } : nil
                ) { editing = item.id }
            }
            if !scan.unstamped.isEmpty {
                DisclosureGroup("No stamp seen in ^[\(scan.unstamped.count) box](inflect: true)") {
                    ForEach(scan.unstamped, id: \.self) { place in
                        Text(model.catalog.title(place)).font(.subheadline).foregroundStyle(palette.inkSecondary)
                    }
                }
                .foregroundStyle(palette.ink)
                .accessibilityIdentifier("scan-unstamped")
            }
        } header: {
            HStack {
                Text("Stamps")
                Spacer()
                Text("\(scan.kept.count) of \(scan.items.count) kept")
            }
        } footer: {
            unnamedNote
        }.themedRow()
    }

    @ViewBuilder private var unnamedNote: some View {
        if scan.unnamedStamps > 0 {
            Text("A stamp in a box with no printed name was left out. Stamp it by hand.")
                .foregroundStyle(palette.warning)
        }
    }

    private var addMore: some View {
        Section("More Pages") { sources }.themedRow()
    }

    private var target: some View {
        Section {
            Picker("Pilot", selection: $pilotID) {
                Label("New Pilot", systemImage: "plus").tag(String?.none)
                ForEach(model.pilots) { pilot in
                    Label(pilot.name, systemImage: "person").tag(Optional(pilot.id))
                }
            }
            .accessibilityIdentifier("scan-destination")
            if pilotID != nil {
                Picker("Merge or Overwrite", selection: $mode) {
                    Text("Merge").tag(ScanMode.merge)
                    Text("Overwrite").tag(ScanMode.overwrite)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityIdentifier("scan-mode")
            }
            if destination == .new {
                TextField("Name", text: $name)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("scan-name")
            }
            if case .merge(let id) = destination, let pilot = pilot(id),
                PassportScan.datesDiffer(scan.kept, from: pilot)
            {
                Picker("Different Dates", selection: $scannedDates) {
                    Text("Keep Cardinal's").tag(false)
                    Text("Use the Passport's").tag(true)
                }
                .accessibilityIdentifier("scan-dates")
            }
        } header: {
            Text("Add To")
        } footer: {
            if let outcome { Text(summary(outcome)) }
        }.themedRow()
    }

    /// The stamps an overwrite takes away, named, before anything changes.
    @ViewBuilder private var removed: some View {
        if let outcome, case .overwrite = destination {
            let gone = outcome.changes.filter { $0.kind == .removed }
            if !gone.isEmpty {
                Section {
                    ForEach(gone, id: \.place) { change in
                        LossRow(
                            title: model.catalog.title(change.place),
                            detail: change.day?.date()?.formatted(date: .abbreviated, time: .omitted),
                            note: whyRemoved(change.place))
                    }
                } header: {
                    Text("Removed from \(outcome.old.name) (\(gone.count))").foregroundStyle(palette.error)
                } footer: {
                    Text(
                        "Overwrite removes every stamp not kept above. To keep these, add their pages or choose Merge.")
                }.themedRow()
            }
        }
    }

    /// Why a stamp the pilot has isn't among those kept, when its box is in the photos.
    private func whyRemoved(_ place: PassportPlace) -> LocalizedStringKey? {
        if scan.items.contains(where: { $0.id == place }) { return "In the photos, but not kept" }
        return scan.unstamped.contains(place) ? "No stamp seen in its box" : nil
    }

    private var confirm: some View {
        Section {
            Button {
                switch destination {
                case .merge(let id): model.addScan(scan.kept, to: id, mode: .merge, scannedDates: scannedDates)
                case .overwrite(let id): model.addScan(scan.kept, to: id, mode: .overwrite, scannedDates: true)
                case .new, .skip: model.addScannedPilot(named: name, kept: scan.kept)
                }
                ScanPassportTip().invalidate(reason: .actionPerformed)
                dismiss()
            } label: {
                confirmTitle.frame(maxWidth: .infinity)
            }
            .disabled(blocked != nil)
            .accessibilityIdentifier("scan-add")
        } footer: {
            if let blocked { Text(blocked) }
        }.themedRow()
    }

    /// Why the button can't go ahead yet.
    private var blocked: LocalizedStringKey? {
        switch scan.wait {
        case .reading: return "Wait for the photos to be read."
        case .nothingKept: return "Keep at least one stamp."
        case nil: break
        }
        if case .overwrite = destination, scan.failures > 0 {
            return scan.unread > 0
                ? "A photo could not be read, and Overwrite would remove the stamps on it. Try it again, leave it out, or choose Merge."
                : "No passport page was seen in a photo, and Overwrite would remove the stamps on it. Leave it out or choose Merge."
        }
        if destination == .new && name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Enter the pilot's name."
        }
        if let outcome, !outcome.changes.contains(where: { $0.kind != .unchanged }) {
            return "\(outcome.old.name) already has all of these."
        }
        return nil
    }

    private var confirmTitle: Text {
        switch destination {
        case .merge(let id): Text("Merge into \(pilotName(id) ?? "")")
        case .overwrite(let id): Text("Overwrite \(pilotName(id) ?? "")")
        case .new, .skip: Text("Add Pilot with ^[\(scan.kept.count) Stamp](inflect: true)")
        }
    }

    // MARK: The pilot afterward

    private var destination: ImportPlan.Destination {
        guard let pilotID, pilot(pilotID) != nil else { return .new }
        return mode == .merge ? .merge(pilotID) : .overwrite(pilotID)
    }

    /// Whether every stamp kept is new to the pilot, when saying so on each row tells nothing.
    private var allNew: Bool { outcome?.changes.allSatisfy { $0.kind == .added } ?? true }

    private func pilot(_ id: String) -> Pilot? { model.pilots.first { $0.id == id } }
    private func pilotName(_ id: String) -> String? { pilot(id)?.name }

    /// What the scan does to the pilot it goes into, worked out the way adding it will do it.
    private var outcome: (old: Pilot, new: Pilot, changes: [ScanChange])? {
        let mode: ScanMode
        let id: String
        switch destination {
        case .merge(let x): (mode, id) = (.merge, x)
        case .overwrite(let x): (mode, id) = (.overwrite, x)
        case .new, .skip: return nil
        }
        guard let old = pilot(id) else { return nil }
        let new = PassportScan.apply(scan.kept, to: old, mode: mode, scannedDates: scannedDates, at: .now)
        return (old, new, PassportScan.changes(from: old, to: new, kept: scan.kept))
    }

    /// "After merge · 34 airports (+5) · 4 museums (+1)", as the backup import says it.
    private func summary(_ o: (old: Pilot, new: Pilot, changes: [ScanChange])) -> String {
        func count(_ kind: ScanChange.Kind, museums: Bool) -> Int {
            o.changes.filter {
                guard $0.kind == kind else { return false }
                switch $0.place {
                case .airport: return !museums
                case .museum: return museums
                case .seminar, .flyIn: return false
                }
            }.count
        }
        let airports = ImportPlan.withChange(
            String(localized: "\(o.new.airportCount) airports"), added: count(.added, museums: false),
            removed: count(.removed, museums: false))
        let museums = ImportPlan.withChange(
            String(localized: "\(o.new.museumCount) museums"), added: count(.added, museums: true),
            removed: count(.removed, museums: true))
        let dates = o.changes.filter { if case .redated = $0.kind { true } else { false } }.count
        let after =
            if case .overwrite = destination { String(localized: "After overwrite") } else {
                String(localized: "After merge")
            }
        let parts =
            [after, airports, museums]
            + (dates > 0
                ? [String(AttributedString(localized: "^[\(dates) date](inflect: true) changed").characters)] : [])
        return parts.joined(separator: " · ")
    }
}

private struct EditingPlace: Identifiable {
    let place: PassportPlace
    var id: PassportPlace { place }
}
