// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import CloudKit
import Foundation
import Observation

@Observable
@MainActor
final class AppModel {
    let catalog = Catalog.standard
    let store: FileStore
    private let clock: () -> Date

    private(set) var logbook: Logbook
    var selectedID: String
    /// The pilot this device belongs to. The app opens on them. It is kept per device, not in the
    /// logbook, so merging a backup never changes whose phone this is.
    private(set) var meID: String
    private let defaults: UserDefaults
    private static let meKey = "mePilotID"
    /// An alert about the logbook file or iCloud sync, such as a failed save.
    struct Notice: Equatable {
        let title: String
        let message: String
    }

    var notice: Notice?
    /// A validated backup waiting in the import sheet.
    var pendingImport: PendingImport?
    var importFailure: String?
    var exportFailure: String?
    /// Running while this device syncs its logbook through iCloud. Off by default, per device.
    private(set) var sync: LogbookSync?
    static let syncKey = "syncLogbook"
    /// False while the saved file exists but can't be read. The logbook on screen is then a
    /// stand-in, and nothing is saved or synced, so the file is never overwritten.
    private var isOpen: Bool
    /// The last save failed, so the file is older than the logbook on screen.
    private var isUnsaved = false
    /// Sync was asked to resume while the file couldn't be read.
    private var resumeSyncWhenOpen = false
    /// The window's undo manager, which the root view hands over. Shaking the device undoes the
    /// last change made through it.
    @ObservationIgnored var undoManager: UndoManager?

    /// The forecast the plan is flown with, and what the winds row says about it.
    private(set) var windField: WindField?
    private(set) var windStatus: WindStatus = .off
    /// When the pilot plans to leave. It is for this plan only: kept on this device, not in the
    /// logbook, and dropped once it is past.
    private(set) var departure: Date?
    private static let departureKey = "planDeparture"
    @ObservationIgnored private let windFetcher: any WindFetching
    @ObservationIgnored private let windStore: WindStore
    @ObservationIgnored private let windsPause: Duration
    @ObservationIgnored private var lastWindFailure: Date?
    /// Counts the calls to `updateWinds`, so a call can tell whether a later one has replaced it.
    @ObservationIgnored private var windsUpdate = 0

    init(
        store: FileStore, defaults: UserDefaults,
        windFetcher: any WindFetching = OpenMeteoFetcher(), windStore: WindStore = .standard(),
        windsPause: Duration = .milliseconds(500),
        clock: @escaping () -> Date = { Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down)) }
    ) {
        self.store = store
        self.defaults = defaults
        self.windFetcher = windFetcher
        self.windStore = windStore
        self.windsPause = windsPause
        self.clock = clock
        departure = (defaults.object(forKey: Self.departureKey) as? Double)
            .map(Date.init(timeIntervalSince1970:)).flatMap { $0 > clock() ? $0 : nil }
        let opened = AppModel.open(store.load(), at: clock())
        logbook = opened.book
        isOpen = opened.isOpen
        notice = opened.notice
        let me = AppModel.storedMe(in: opened.book, defaults: defaults)
        meID = me
        selectedID = me
        if opened.isNew { LogbookSync.deleteSavedState(at: syncStateURL) }
        if isOpen { persist() }
    }

    /// The logbook to show for what the file held. `isNew` when it holds nothing from the file: what
    /// this device knew of iCloud is then forgotten too, or every pilot the file had would look
    /// removed here and sync would remove them from iCloud.
    private static func open(
        _ loaded: FileStore.Loaded, at now: Date
    ) -> (book: Logbook, isOpen: Bool, isNew: Bool, notice: Notice?) {
        var result: (book: Logbook, isOpen: Bool, isNew: Bool, notice: Notice?)
        switch loaded {
        case .logbook(let book): result = (book, true, false, nil)
        case .empty: result = (.firstRun(at: now), true, true, nil)
        case .damaged(let url):
            result = (
                .firstRun(at: now), true, true,
                Notice(
                    title: String(localized: "Couldn't Read Your Logbook"),
                    message: String(
                        localized:
                            "Cardinal set the file aside as \(url.lastPathComponent) and started a new logbook.")
                )
            )
        case .unreadable: result = (.firstRun(at: now), false, false, nil)
        }
        if result.book.pilots.isEmpty { result.book.pilots.append(Pilot(name: Pilot.startingName, at: now)) }
        return result
    }

    private static func storedMe(in book: Logbook, defaults: UserDefaults) -> String {
        defaults.string(forKey: meKey).flatMap { id in book.pilots.first { $0.id == id }?.id } ?? book.pilots[0].id
    }

    /// Tries the saved file again if it couldn't be read at launch or written since. Call when the
    /// app comes to the front, which is after the device has been unlocked.
    func retryFile() {
        if isOpen {
            if isUnsaved { save() }
            return
        }
        let opened = AppModel.open(store.load(), at: clock())
        guard opened.isOpen else {
            notice = Notice(
                title: String(localized: "Couldn't Open Your Logbook"),
                message: String(
                    localized: "Changes you make now won't be saved. Quit and reopen Cardinal to try again."))
            return
        }
        logbook = opened.book
        if opened.isNew { LogbookSync.deleteSavedState(at: syncStateURL) }
        isOpen = true
        notice = opened.notice
        meID = AppModel.storedMe(in: logbook, defaults: defaults)
        selectedID = meID
        persist()
        if resumeSyncWhenOpen { resumeSync() }
    }

    var now: Date { clock() }
    var today: CalendarDay { CalendarDay(clock()) }
    var pilots: [Pilot] { logbook.pilots }
    var selected: Pilot { pilots.first { $0.id == selectedID } ?? pilots[0] }
    var home: Airport { catalog.homeField(logbook.settings.home) ?? catalog.airports[0] }
    /// The trip settings, with the numbers the plan is made with. Setting them stamps the settings
    /// and saves.
    var planOptions: PlanOptions {
        get { logbook.settings.plan.usable }
        set { updatePlan { $0 = newValue.usable } }
    }

    var homeID: String {
        get { home.id }
        set {
            logbook.settings.home = newValue
            logbook.settings.updatedAt = time(after: logbook.settings.updatedAt)
            persist()
        }
    }

    /// Whether the field is reached by car instead of flown to.
    subscript(groundVisit id: String) -> Bool {
        get { groundVisits.contains(id) }
        set {
            logbook.settings.groundVisits[id] = newValue
            logbook.settings.updatedAt = time(after: logbook.settings.updatedAt)
            persist()
        }
    }

    var groundVisits: Set<String> { catalog.groundVisits(overrides: logbook.settings.groundVisits) }
    var anchors: [String: MuseumAnchor] { MuseumAnchors.compute(catalog, groundVisits: groundVisits) }
    var status: LevelStatus { selected.status(in: catalog) }

    /// The pilots the trip is planned for. The only pilot always flies.
    var flying: [Pilot] {
        pilots.count == 1 ? pilots : pilots.filter { !planOptions.sittingOut.contains($0.id) }
    }

    /// Nil when no one is flying.
    var planner: Planner? {
        Planner(
            catalog: catalog, crew: flying, home: home.id,
            options: logbook.settings.plan, groundVisits: groundVisits, airspace: .standard, winds: windContext)
    }

    /// The forecast, read at the cruising altitudes from the departure on. Nil without all three.
    var windContext: WindContext? {
        guard let windField, let departure, let cruise = planOptions.cruise else { return nil }
        return WindContext(field: windField, departure: departure, cruise: cruise)
    }

    /// The last trip plan made. While `isPlanning` it is still the plan from before the change, so
    /// the screen keeps showing one.
    private(set) var planReport: PlanReport?
    private var plannedInputs: PlanInputs?

    /// The crew or the settings changed since `planReport` was made.
    var isPlanning: Bool { plannedInputs != planInputs }

    /// Makes the plan for the crew and settings as they are now, if it isn't made yet, and puts it in
    /// `planReport`. Planning searches routes, which can take seconds from a home field far away, so
    /// it runs off the main thread. Calls for the same plan share one search.
    @discardableResult
    func preparePlan() async -> PlanReport? {
        let inputs = planInputs
        if plannedInputs == inputs { return planReport }
        let search: Task<PlanReport?, Never>
        if let planSearch, planSearch.inputs == inputs {
            search = planSearch.task
        } else {
            let planner = planner
            let makeReport = makeReport
            // Low priority until a screen waits for it, which raises it.
            search = Task.detached(priority: .utility) {
                if let planner { await makeReport(planner) } else { nil }
            }
            planSearch = (inputs, search)
        }
        let report = await search.value
        if planInputs == inputs, plannedInputs != inputs {
            planReport = report
            plannedInputs = inputs
            planSearch = nil
        }
        return report
    }

    /// Makes a plan. A test can hold one back.
    @ObservationIgnored var makeReport: @Sendable (Planner) async -> PlanReport = { $0.report() }

    /// What the plan is made from: a cheap way to notice that it will change, without making it.
    var planInputs: PlanInputs {
        PlanInputs(
            crew: flying, settings: logbook.settings, windsFetched: windContext?.field.fetchedAt,
            departure: windContext == nil ? nil : departure)
    }

    struct PlanInputs: Equatable {
        let crew: [Pilot]
        let settings: Settings
        let windsFetched: Date?
        let departure: Date?
    }

    @ObservationIgnored private var planSearch: (inputs: PlanInputs, task: Task<PlanReport?, Never>)?

    // MARK: Winds

    /// A forecast this recent is used as it is, whatever the plan's settings do.
    static let windsFreshFor: TimeInterval = 3 * 3600
    /// After a failed request the app waits this long before it asks again on its own.
    static let windsRetryAfter: TimeInterval = 15 * 60

    func setDeparture(_ date: Date?) {
        departure = date
        defaults.set(date?.timeIntervalSince1970, forKey: Self.departureKey)
    }

    /// The grid covers Virginia, the home field and the way between them, so it is the same for every
    /// plan from one home.
    private var windBounds: (minLat: Double, maxLat: Double, minLon: Double, maxLon: Double) {
        Geo.bounds(from: home, to: catalog.airports)
    }

    /// Reads the forecast for the departure and altitudes now set: from the copy kept on this device
    /// when it is recent and covers them, otherwise from the forecast service, once. A failure is
    /// not tried again until `windsRetryAfter` has passed or the pilot asks (`force`).
    ///
    /// Only the latest call changes anything once it has waited: an older reply can arrive after a
    /// newer one. A cancelled call is not a failure. It leaves the winds loading, and whatever
    /// cancelled it (a new departure, or Trips opening again) calls this again.
    func updateWinds(force: Bool = false) async {
        windsUpdate += 1
        let update = windsUpdate
        if force { lastWindFailure = nil }
        let now = clock()
        if let d = departure, d <= now { setDeparture(nil) }
        guard let departure else { return setWinds(nil, .off) }
        guard let cruise = planOptions.cruise else { return setWinds(nil, .needsAltitude) }
        let b = windBounds
        guard
            let request = WindRequest.make(
                minLat: b.minLat, maxLat: b.maxLat, minLon: b.minLon, maxLon: b.maxLon, cruise: cruise,
                departure: departure, now: now)
        else { return setWinds(nil, .beyondForecast) }

        func fresh(_ f: WindField) -> Bool { now.timeIntervalSince(f.fetchedAt) < Self.windsFreshFor }
        func answers(_ f: WindField) -> Bool { request.isCovered(by: f, endSlack: Self.windsFreshFor) }
        if let f = windField, answers(f), fresh(f) { return setWinds(f, .ready(fetched: f.fetchedAt)) }
        let kept = await windStore.load()
        guard update == windsUpdate else { return }
        if let f = kept, answers(f), fresh(f) { return setWinds(f, .ready(fetched: f.fetchedAt)) }
        // An older copy still stands in when a new one cannot be had, as far as it reaches.
        let saved = kept.flatMap {
            request.isCovered(by: $0, endSlack: Double(WindRequest.horizonHours) * 3600, allowingCoarser: true)
                ? $0 : nil
        }

        if !force, let failed = lastWindFailure, now.timeIntervalSince(failed) < Self.windsRetryAfter {
            return setWinds(saved, saved.map { .savedCopy(fetched: $0.fetchedAt) } ?? .failed)
        }
        setWinds(nil, .loading)
        do {
            // A departure being picked passes through others; only the one it stops at is asked for.
            if !force { try await Task.sleep(for: windsPause) }
            guard update == windsUpdate else { return }
            let data = try await windFetcher.fetch(request)
            let field = try await Self.parse(data, for: request, fetchedAt: clock())
            guard update == windsUpdate else { return }
            lastWindFailure = nil
            setWinds(field, .ready(fetched: field.fetchedAt))
            await windStore.save(field)
        } catch {
            guard update == windsUpdate, !Task.isCancelled else { return }
            lastWindFailure = clock()
            if let f = saved { return setWinds(f, .savedCopy(fetched: f.fetchedAt)) }
            setWinds(nil, (error as? WindFetchError) == .offline ? .offline : .failed)
        }
    }

    @concurrent
    nonisolated private static func parse(
        _ data: Data, for request: WindRequest, fetchedAt: Date
    ) async throws -> WindField {
        try request.parse(data, fetchedAt: fetchedAt)
    }

    private func setWinds(_ field: WindField?, _ status: WindStatus) {
        windField = field
        windStatus = status
    }

    func setFlying(_ id: String, _ on: Bool) {
        let ids = pilots.map(\.id)  // read before updatePlan takes write access to the logbook
        updatePlan { options in
            var out = Set(options.sittingOut).intersection(ids)
            if on { out.remove(id) } else { out.insert(id) }
            options.sittingOut = out.sorted()
        }
    }

    // MARK: Changes. Every change is saved at once; the file is a few kilobytes.

    private func persist() {
        guard isOpen else { return }
        save()
        sync?.localChanged(logbook)
    }

    private func save() {
        do {
            try store.save(logbook, at: clock())
            isUnsaved = false
        } catch {
            isUnsaved = true
            notice = Notice(title: String(localized: "Couldn't Save"), message: error.localizedDescription)
        }
    }

    // MARK: iCloud

    var syncsLogbook: Bool { defaults.bool(forKey: AppModel.syncKey) }

    var syncStateURL: URL { store.url.deletingLastPathComponent().appendingPathComponent("sync-state.json") }

    /// Starts syncing when this device has it turned on. Call once at launch.
    func resumeSync() {
        guard isOpen else {
            resumeSyncWhenOpen = true
            return
        }
        if syncsLogbook, sync == nil, ICloudAccount.canUseICloud { startSync() }
    }

    func setSyncsLogbook(_ on: Bool) {
        defaults.set(on, forKey: AppModel.syncKey)
        if on {
            startSync()
        } else {
            sync?.stop()
            sync = nil
        }
    }

    private func startSync() {
        guard isOpen else {
            resumeSyncWhenOpen = true
            return
        }
        sync = LogbookSync(
            logbook: logbook, stateURL: syncStateURL, adopt: { [weak self] in self?.adoptRemote($0) ?? false },
            dataWasDeleted: { [weak self] in self?.syncDataWasDeleted() },
            accountChanged: { [weak self] in self?.iCloudAccountChanged() })
    }

    /// Takes the logbook as sync has it and saves it without sending it back. Returns whether the
    /// file now holds it. Until it does, sync must keep nothing: a sync state ahead of the file would
    /// make what the file lacks look removed on this device.
    func adoptRemote(_ book: Logbook) -> Bool {
        if book != logbook {
            logbook = book
            settleSelection()
            save()
        } else if isUnsaved {
            // The pilot has been told. Try again without another alert.
            isUnsaved = (try? store.save(logbook, at: clock())) == nil
        }
        return !isUnsaved
    }

    private func syncDataWasDeleted() {
        stopSyncing()
        notice = Notice(
            title: String(localized: "iCloud Data Deleted"),
            message: String(
                localized:
                    "This device stopped syncing pilots and stamps. To upload them again, turn on Sync pilots and stamps in Settings."
            ))
    }

    /// iCloud signed out or another Apple Account signed in. Sync turns off, so the logbook reaches
    /// another account only when the user turns sync on again.
    private func iCloudAccountChanged() {
        stopSyncing()
        notice = Notice(
            title: String(localized: "iCloud Account Changed"),
            message: String(
                localized:
                    "Sync pilots and stamps is off. Your pilots and stamps stay on this device. To sync them with the iCloud account signed in now, turn it on in Settings."
            ))
    }

    /// Turns sync off and forgets the sync state, so turning it on again starts over.
    private func stopSyncing() {
        setSyncsLogbook(false)
        LogbookSync.deleteSavedState(at: syncStateURL)
    }

    // MARK: Undo

    /// Registers how to take back the change just made, named for the system's undo alert ("Undo
    /// Stamp KJYO"). Taking it back makes a new change dated now, so a merge treats it like any
    /// edit: a stamp undone is a dated removal, never an older record brought back. It takes back
    /// only this change: what another device changed again since stays as it is.
    private func registerUndo(_ name: String, _ undo: @escaping @MainActor (AppModel) -> Void) {
        guard let undoManager else { return }
        undoManager.registerUndo(withTarget: self) { model in MainActor.assumeIsolated { undo(model) } }
        undoManager.setActionName(name)
        readUndoTitles()
    }

    /// What Undo and Redo would do now, such as "Undo Stamp KJYO", for the menu that offers them.
    private(set) var undoTitle: String?
    private(set) var redoTitle: String?

    /// Reads the titles again. The undo manager can't be observed, so whatever changes it calls this.
    func readUndoTitles() {
        undoTitle = undoManager.flatMap { $0.canUndo ? $0.undoMenuItemTitle : nil }
        redoTitle = undoManager.flatMap { $0.canRedo ? $0.redoMenuItemTitle : nil }
    }

    /// `change` with the pilot's name, when there is more than one to mix up.
    private func undoName(_ change: String, for id: String) -> String {
        guard pilots.count > 1, let pilot = pilots.first(where: { $0.id == id }) else { return change }
        return String(localized: "\(change) for \(pilot.name)")
    }

    /// The time for a change to a record last written at `last`: now, or a second after `last`
    /// when the clock hasn't moved on, so the change always beats the record it replaces.
    private func time(after last: Date?) -> Date {
        let now = clock()
        guard let last, last >= now else { return now }
        return last.addingTimeInterval(1)
    }

    private func placeName(_ kind: StampKind, _ id: String) -> String {
        switch kind {
        case .airport: id
        case .museum: catalog.museums.first { $0.id == id }?.name ?? id
        }
    }

    // MARK: Stamps

    /// Stamps it today, or takes the stamp off.
    func toggleStamp(_ kind: StampKind, _ id: String) {
        if selected.has(kind, id) { removeStamp(kind, id) } else { setStampDay(kind, id, today) }
    }

    /// Stamps the place on `day`, or moves the stamp it has to that day.
    func setStampDay(_ kind: StampKind, _ id: String, _ day: CalendarDay) {
        guard selected.day(kind, id) != day else { return }
        let place = placeName(kind, id)
        let name =
            selected.has(kind, id)
            ? String(localized: "Change Date \(place)") : String(localized: "Stamp \(place)")
        writeStamp(pilot: selectedID, kind, id, day: day, undoName: undoName(name, for: selectedID))
    }

    func removeStamp(_ kind: StampKind, _ id: String) {
        guard selected.has(kind, id) else { return }
        writeStamp(
            pilot: selectedID, kind, id, day: nil,
            undoName: undoName(String(localized: "Remove Stamp \(placeName(kind, id))"), for: selectedID))
    }

    /// Writes one stamp, on `day` or removed when `day` is nil, and registers its undo.
    private func writeStamp(pilot pilotID: String, _ kind: StampKind, _ id: String, day: CalendarDay?, undoName: String)
    {
        guard let i = logbook.pilots.firstIndex(where: { $0.id == pilotID }) else { return }
        let was = (stamped: logbook.pilots[i].has(kind, id), day: logbook.pilots[i].day(kind, id))
        let record = kind == .airport ? logbook.pilots[i].airports[id] : logbook.pilots[i].museums[id]
        logbook.pilots[i].setStamp(
            kind, id, stamped: day != nil, day: day, at: time(after: record?.updatedAt))
        persist()
        registerUndo(undoName) { model in
            guard let now = model.pilots.first(where: { $0.id == pilotID }),
                now.has(kind, id) == (day != nil), now.day(kind, id) == day
            else { return }
            // A stamp that had no date, which only an old backup holds, comes back dated today.
            let day = was.stamped ? (was.day ?? model.today) : nil
            model.writeStamp(pilot: pilotID, kind, id, day: day, undoName: undoName)
        }
    }

    func setSeminar(_ n: Int) {
        let name = undoName(String(localized: "Change Safety Seminars"), for: selectedID)
        writeCount(pilot: selectedID, \.seminar, to: n, undoName: name)
    }
    func setFlyIn(_ n: Int) {
        let name = undoName(String(localized: "Change Fly-Ins"), for: selectedID)
        writeCount(pilot: selectedID, \.flyIn, to: n, undoName: name)
    }

    private func writeCount(
        pilot pilotID: String, _ count: WritableKeyPath<Pilot, Counter>, to n: Int, undoName: String
    ) {
        guard let i = logbook.pilots.firstIndex(where: { $0.id == pilotID }) else { return }
        let was = logbook.pilots[i][keyPath: count]
        let new = max(0, n)
        guard was.value != new else { return }
        logbook.pilots[i][keyPath: count] = Counter(value: new, updatedAt: time(after: was.updatedAt))
        persist()
        registerUndo(undoName) { model in
            guard model.pilots.first(where: { $0.id == pilotID })?[keyPath: count].value == new else { return }
            model.writeCount(pilot: pilotID, count, to: was.value, undoName: undoName)
        }
    }

    // MARK: Pilots

    /// A name another pilot already has gets a number: "Riley 2".
    func addPilot(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = Pilot(name: logbook.unusedName(trimmed.isEmpty ? "Pilot" : trimmed), at: clock())
        insertPilot(p, at: pilots.count, selecting: true, asMe: false, undoName: Self.addName(p))
    }

    private static func addName(_ pilot: Pilot) -> String { String(localized: "Add \(pilot.name)") }

    /// A blank name, or one another pilot has, is not taken.
    func rename(_ id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !logbook.isNameTaken(trimmed, except: id),
            let old = pilots.first(where: { $0.id == id })?.name, old != trimmed
        else { return }
        writeName(pilot: id, trimmed, undoName: String(localized: "Rename \(old)"))
    }

    private func writeName(pilot id: String, _ name: String, undoName: String) {
        guard let i = logbook.pilots.firstIndex(where: { $0.id == id }) else { return }
        let old = logbook.pilots[i].name
        logbook.pilots[i].rename(name, at: time(after: logbook.pilots[i].updatedAt))
        persist()
        registerUndo(undoName) { model in
            guard model.pilots.first(where: { $0.id == id })?.name == name,
                !model.logbook.isNameTaken(old, except: id)
            else { return }
            model.writeName(pilot: id, old, undoName: undoName)
        }
    }

    func removePilot(_ id: String) {
        guard let pilot = pilots.first(where: { $0.id == id }) else { return }
        deletePilot(id, undoName: String(localized: "Remove \(pilot.name)"))
    }

    private func deletePilot(_ id: String, undoName: String) {
        guard pilots.count > 1, let i = pilots.firstIndex(where: { $0.id == id }) else { return }
        let pilot = pilots[i]
        let wasSelected = selectedID == id
        let wasMe = meID == id
        logbook.pilots.remove(at: i)
        persist()
        settleSelection()
        registerUndo(undoName) { model in
            model.insertPilot(pilot, at: i, selecting: wasSelected, asMe: wasMe, undoName: undoName)
        }
    }

    /// Puts a pilot in the logbook, written again now so no older copy undoes it.
    private func insertPilot(_ pilot: Pilot, at index: Int, selecting: Bool, asMe: Bool, undoName: String) {
        guard !pilots.contains(where: { $0.id == pilot.id }) else { return }
        logbook.pilots.insert(pilot.rewritten(at: time(after: pilot.latestChange)), at: min(index, pilots.count))
        if asMe {
            meID = pilot.id
            defaults.set(pilot.id, forKey: AppModel.meKey)
        }
        if selecting { selectedID = pilot.id }
        persist()
        registerUndo(undoName) { model in
            // Another device may have stamped for this pilot since, and removing them takes that too.
            guard let now = model.pilots.first(where: { $0.id == pilot.id }), now.hasSameEntries(as: pilot) else {
                return
            }
            model.deletePilot(pilot.id, undoName: undoName)
        }
    }

    /// The only pilot cannot be removed, so they start over instead.
    func resetPilot(_ id: String) {
        guard let old = pilots.first(where: { $0.id == id }) else { return }
        var fresh = old
        fresh.reset(at: time(after: old.latestChange))
        swapPilot(id, to: fresh, undoName: String(localized: "Clear Name and Stamps"))
    }

    /// Replaces a pilot with another version of themselves, and registers the way back. Undo takes
    /// back only what this changed: stamps that sync or another change brought since stay.
    private func swapPilot(_ id: String, to new: Pilot, undoName: String) {
        guard let i = logbook.pilots.firstIndex(where: { $0.id == id }) else { return }
        let old = logbook.pilots[i]
        logbook.pilots[i] = new
        persist()
        registerUndo(undoName) { model in
            guard let now = model.pilots.first(where: { $0.id == id }) else { return }
            let undone = now.undoing(from: old, to: new, at: model.time(after: now.latestChange))
            model.swapPilot(id, to: undone, undoName: undoName)
        }
    }

    func setMe(_ id: String) {
        guard pilots.contains(where: { $0.id == id }) else { return }
        meID = id
        selectedID = id
        defaults.set(id, forKey: AppModel.meKey)
    }

    /// Keep `meID` and the selection pointing at a pilot who still exists.
    private func settleSelection() {
        if !pilots.contains(where: { $0.id == meID }) {
            meID = pilots[0].id
            defaults.set(meID, forKey: AppModel.meKey)
        }
        if !pilots.contains(where: { $0.id == selectedID }) { selectedID = meID }
    }

    func updatePlan(_ edit: (inout PlanOptions) -> Void) {
        edit(&logbook.settings.plan)
        logbook.settings.updatedAt = time(after: logbook.settings.updatedAt)
        persist()
    }

    // MARK: Scanned passports

    /// A new pilot with what they kept from a scan of their paper passport.
    func addScannedPilot(named name: String, kept: PassportScan.Kept) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let now = clock()
        let empty = Pilot(name: logbook.unusedName(trimmed.isEmpty ? "Pilot" : trimmed), at: now)
        let pilot = PassportScan.apply(kept, to: empty, mode: .merge, scannedDates: false, at: now)
        insertPilot(pilot, at: pilots.count, selecting: true, asMe: false, undoName: Self.addName(pilot))
    }

    /// Puts what was kept from a scan into a pilot already here, merged in or over them, as a
    /// backup import does. Undo takes it back.
    func addScan(_ kept: PassportScan.Kept, to id: String, mode: ScanMode, scannedDates: Bool) {
        guard let old = pilots.first(where: { $0.id == id }) else { return }
        let new = PassportScan.apply(
            kept, to: old, mode: mode, scannedDates: scannedDates, at: time(after: old.latestChange))
        let undoName =
            mode == .merge
            ? String(localized: "Merge Scan into \(old.name)") : String(localized: "Overwrite \(old.name) with Scan")
        swapPilot(id, to: new, undoName: undoName)
        selectedID = id
    }

    // MARK: Whole-logbook changes (import)

    /// Imports with the choices in `plan`, into the logbook as it is now: sync can have changed it
    /// while the sheet was open. Changes from before the import can no longer be undone one by one.
    func applyImport(_ plan: ImportPlan) {
        var plan = plan
        plan.update(current: logbook)
        let (book, me) = plan.apply(at: clock())
        undoManager?.removeAllActions(withTarget: self)
        readUndoTitles()
        logbook = book
        persist()
        setMe(me)
        settleSelection()
    }
}

#if DEBUG
    extension AppModel {
        /// A crew of three whose stamps are spread over the season, for the App Store screenshots
        /// and the README pictures. Debug builds only, switched on by `-demoData YES`.
        /// `-demoScene reach` plans one pilot's trip to the next level, the others staying home;
        /// `-demoScene winds` is that trip with altitudes and a departure tomorrow at 8, for use
        /// with `-demoWinds YES`; any other scene plans one trip for all three. `-demoHome KCHO`
        /// starts the trip there.
        func loadDemoData() {
            let crew: [(name: String, stamped: (Int) -> Bool, museums: Int, extras: Bool)] = [
                ("Riley", { $0 % 3 != 2 }, 4, true),
                ("Alex", { $0 % 2 == 1 }, 2, true),
                ("Jordan", { $0 % 5 < 2 }, 1, false),
            ]
            for (n, pilot) in crew.enumerated() {
                if n == 0 { rename(selectedID, to: pilot.name) } else { addPilot(named: pilot.name) }
                for (i, airport) in catalog.airports.enumerated() where pilot.stamped(i) {
                    setStampDay(.airport, airport.id, demoDay(i, salt: n))
                }
                for (i, museum) in catalog.museums.prefix(pilot.museums).enumerated() {
                    setStampDay(.museum, museum.id, demoDay(i * 5, salt: n + 3))
                }
                if pilot.extras {
                    setSeminar(1)
                    setFlyIn(1)
                }
            }
            setMe(pilots[0].id)
            if let home = LaunchArguments.string("demoHome") { homeID = home }
            let scene = LaunchArguments.string("demoScene")
            if scene == "reach" || scene == "winds" {
                for pilot in pilots.dropFirst() { setFlying(pilot.id, false) }
                updatePlan { $0.target = .next }
                if scene == "winds" {
                    updatePlan {
                        $0.eastAltitudeFeet = 5500
                        $0.westAltitudeFeet = 4500
                    }
                    setDeparture(
                        Calendar.current.nextDate(
                            after: clock(), matching: DateComponents(hour: 8), matchingPolicy: .nextTime))
                }
            } else {
                updatePlan {
                    $0.coverage = .any
                    $0.target = .next
                }
            }
        }

        /// A day between April and November of 2026, the same for the same inputs.
        private func demoDay(_ i: Int, salt: Int) -> CalendarDay {
            let month = 4 + (i * 7 + salt * 3) % 8
            let day = 1 + (i * 11 + salt * 5) % 27
            return CalendarDay(rawValue: String(format: "2026-%02d-%02d", month, day))!
        }
    }
#endif
