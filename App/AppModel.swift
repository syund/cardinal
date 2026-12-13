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
    /// Running while this device syncs its logbook through iCloud. Off by default, per device.
    private(set) var sync: LogbookSync?
    static let syncKey = "syncLogbook"
    /// False while the saved file exists but can't be read. The logbook on screen is then a
    /// stand-in, and nothing is saved or synced, so the file is never overwritten.
    private var isOpen: Bool
    /// Sync was asked to resume while the file couldn't be read.
    private var resumeSyncWhenOpen = false

    init(
        store: FileStore, defaults: UserDefaults,
        clock: @escaping () -> Date = { Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down)) }
    ) {
        self.store = store
        self.defaults = defaults
        self.clock = clock
        let opened = AppModel.open(store.load(), at: clock())
        logbook = opened.book
        isOpen = opened.isOpen
        notice = opened.notice
        let me = AppModel.storedMe(in: opened.book, defaults: defaults)
        meID = me
        selectedID = me
        if isOpen { persist() }
    }

    private static func open(_ loaded: FileStore.Loaded, at now: Date) -> (book: Logbook, isOpen: Bool, notice: Notice?)
    {
        var result: (book: Logbook, isOpen: Bool, notice: Notice?)
        switch loaded {
        case .logbook(let book): result = (book, true, nil)
        case .empty: result = (.firstRun(at: now), true, nil)
        case .damaged(let url):
            result = (
                .firstRun(at: now), true,
                Notice(
                    title: String(localized: "Couldn't read your logbook"),
                    message: String(
                        localized:
                            "Cardinal set the file aside as \(url.lastPathComponent) and started a new logbook.")
                )
            )
        case .unreadable: result = (.firstRun(at: now), false, nil)
        }
        if result.book.pilots.isEmpty { result.book.pilots.append(Pilot(name: Pilot.startingName, at: now)) }
        return result
    }

    private static func storedMe(in book: Logbook, defaults: UserDefaults) -> String {
        defaults.string(forKey: meKey).flatMap { id in book.pilots.first { $0.id == id }?.id } ?? book.pilots[0].id
    }

    /// Tries the saved file again if it couldn't be read at launch. Call when the app comes to
    /// the front, which is after the device has been unlocked.
    func reopenIfUnread() {
        guard !isOpen else { return }
        let opened = AppModel.open(store.load(), at: clock())
        guard opened.isOpen else {
            notice = Notice(
                title: String(localized: "Couldn't open your logbook"),
                message: String(
                    localized: "Changes you make now won't be saved. Quit and reopen Cardinal to try again."))
            return
        }
        logbook = opened.book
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
    var home: Airport { catalog.airport(logbook.settings.home) ?? catalog.airports[0] }
    /// The trip settings. Setting them stamps the settings and saves; a negative number, which can
    /// only be pasted in, is taken as 0.
    var planOptions: PlanOptions {
        get { logbook.settings.plan }
        set { updatePlan { $0 = newValue.withoutNegatives } }
    }

    var homeID: String {
        get { home.id }
        set {
            logbook.settings.home = newValue
            logbook.settings.updatedAt = clock()
            persist()
        }
    }

    /// Whether the field is reached by car instead of flown to.
    subscript(groundVisit id: String) -> Bool {
        get { groundVisits.contains(id) }
        set {
            logbook.settings.groundVisits[id] = newValue
            logbook.settings.updatedAt = clock()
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
            catalog: catalog, crew: flying, home: logbook.settings.home,
            options: logbook.settings.plan, groundVisits: groundVisits)
    }

    /// The trip plan, made again only when the crew or the settings change. Planning searches
    /// routes, so it must not run each time a screen redraws.
    var planReport: PlanReport? {
        let key = PlanInputs(crew: flying, settings: logbook.settings)
        if let cached = planCache, cached.inputs == key { return cached.report }
        let report = planner?.report()
        planCache = (key, report)
        return report
    }

    private struct PlanInputs: Equatable {
        let crew: [Pilot]
        let settings: Settings
    }

    @ObservationIgnored private var planCache: (inputs: PlanInputs, report: PlanReport?)?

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
        do { try store.save(logbook, at: clock()) } catch {
            notice = Notice(title: String(localized: "Couldn't save"), message: error.localizedDescription)
        }
    }

    // MARK: iCloud

    var syncsLogbook: Bool { defaults.bool(forKey: AppModel.syncKey) }

    private var syncStateURL: URL { store.url.deletingLastPathComponent().appendingPathComponent("sync-state.json") }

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
            logbook: logbook, stateURL: syncStateURL, adopt: { [weak self] in self?.adoptRemote($0) },
            dataWasDeleted: { [weak self] in self?.syncDataWasDeleted() },
            accountChanged: { [weak self] in self?.iCloudAccountChanged() })
    }

    /// iCloud changed the logbook. Save it without sending it back.
    private func adoptRemote(_ book: Logbook) {
        guard book != logbook else { return }
        logbook = book
        save()
        settleSelection()
    }

    private func syncDataWasDeleted() {
        stopSyncing()
        notice = Notice(
            title: String(localized: "iCloud data deleted"),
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
            title: String(localized: "iCloud account changed"),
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

    private func change(pilot id: String, _ edit: (inout Pilot, Date) -> Void) {
        guard let i = logbook.pilots.firstIndex(where: { $0.id == id }) else { return }
        edit(&logbook.pilots[i], clock())
        persist()
    }

    /// Stamps it today, or takes the stamp off.
    func toggleStamp(_ kind: StampKind, _ id: String) {
        let stamped = selected.has(kind, id)
        let day = today
        change(pilot: selectedID) { $0.setStamp(kind, id, stamped: !stamped, day: stamped ? nil : day, at: $1) }
    }

    func setStampDay(_ kind: StampKind, _ id: String, _ day: CalendarDay) {
        change(pilot: selectedID) { $0.setStamp(kind, id, stamped: true, day: day, at: $1) }
    }

    func removeStamp(_ kind: StampKind, _ id: String) {
        guard selected.has(kind, id) else { return }
        change(pilot: selectedID) { $0.setStamp(kind, id, stamped: false, at: $1) }
    }

    func setSeminar(_ n: Int) { change(pilot: selectedID) { $0.setSeminar(n, at: $1) } }
    func setFlyIn(_ n: Int) { change(pilot: selectedID) { $0.setFlyIn(n, at: $1) } }

    /// A name another pilot already has gets a number: "Riley 2".
    func addPilot(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = Pilot(name: logbook.unusedName(trimmed.isEmpty ? "Pilot" : trimmed), at: clock())
        logbook.pilots.append(p)
        selectedID = p.id
        persist()
    }

    /// A blank name, or one another pilot has, is not taken.
    func rename(_ id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !logbook.isNameTaken(trimmed, except: id) else { return }
        change(pilot: id) { $0.rename(trimmed, at: $1) }
    }

    func removePilot(_ id: String) {
        guard pilots.count > 1 else { return }
        logbook.pilots.removeAll { $0.id == id }
        persist()
        settleSelection()
    }

    /// The only pilot cannot be removed, so they start over instead.
    func resetPilot(_ id: String) {
        change(pilot: id) { $0.reset(at: $1) }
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
        logbook.settings.updatedAt = clock()
        persist()
    }

    // MARK: Whole-logbook changes (import)

    func applyImport(_ plan: ImportPlan) {
        let (book, me) = plan.apply(at: clock())
        logbook = book
        persist()
        setMe(me)
        settleSelection()
    }
}

extension PlanOptions {
    fileprivate var withoutNegatives: PlanOptions {
        var o = self
        o.tas = max(0, tas)
        o.gph = max(0, gph)
        o.groundMinutes = max(0, groundMinutes)
        o.budgetHours = max(0, budgetHours)
        return o
    }
}

#if DEBUG
    extension AppModel {
        /// A crew of three whose stamps are spread over the season, for the App Store screenshots
        /// and the README pictures. Debug builds only, switched on by `-demoData YES`.
        /// `-demoScene reach` plans one pilot's trip to the next level, the others staying home;
        /// any other scene plans one trip for all three.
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
            if LaunchArguments.string("demoScene") == "reach" {
                for pilot in pilots.dropFirst() { setFlying(pilot.id, false) }
                updatePlan { $0.target = .next }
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
