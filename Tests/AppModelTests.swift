// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import Foundation
import Testing

@testable import Cardinal

@MainActor
struct AppModelTests {
    private let scratch = Scratch()
    /// Shared by every model in one test, as one device's settings are shared across launches.
    private let defaults: UserDefaults

    init() {
        defaults = scratch.defaults()
    }

    func tempStore() -> FileStore { FileStore(url: scratch.folder().appending(path: "logbook.json")) }

    func model(_ store: FileStore) -> AppModel { AppModel(store: store, defaults: defaults) }

    @Test func stampPersistsAcrossModels() {
        let store = tempStore()
        let a = model(store)
        a.toggleStamp(.airport, "KRIC")
        let b = model(store)
        #expect(b.selected.has(.airport, "KRIC"))
        b.toggleStamp(.airport, "KRIC")
        #expect(model(store).selected.has(.airport, "KRIC") == false)
    }

    @Test func meIsKeptPerDeviceAndSurvivesAMerge() throws {
        let store = tempStore()
        let a = model(store)
        a.addPilot(named: "Riley")
        let riley = a.selected.id
        a.setMe(riley)
        a.selectedID = a.pilots[0].id
        #expect(a.meID == riley)
        let b = model(store)
        #expect(b.meID == riley)
        #expect(b.selected.id == riley)
        b.removePilot(riley)
        #expect(b.meID != riley)
        #expect(b.selected.id == b.meID)
    }

    @Test func homeStartsAt0V4AndGroundVisitsPersistIndependently() {
        let store = tempStore()
        let a = model(store)
        #expect(a.home.id == "0V4")
        #expect(a.groundVisits == ["KDCA"])
        a[groundVisit: "KIAD"] = true
        a[groundVisit: "KDCA"] = false
        let b = model(store)
        #expect(b.groundVisits == ["KIAD"])
        #expect(b.anchors["udvar"]?.field.id != "KIAD")
        #expect(b.planner?.groundVisits == ["KIAD"])
    }

    @Test func pilotsSitOutOfTheTrip() {
        let store = tempStore()
        let a = model(store)
        let me = a.meID
        #expect(a.flying.map(\.id) == [me])
        a.setFlying(me, false)
        #expect(a.flying.map(\.id) == [me], "the only pilot always flies")
        a.addPilot(named: "Alex")
        let alex = a.selected.id
        #expect(a.flying.map(\.id) == [alex], "me still sits out; Alex joins")
        #expect(a.planner?.crew.map(\.id) == [alex])
        a.setFlying(alex, false)
        #expect(a.flying.isEmpty)
        #expect(a.planner == nil)
        a.setFlying(me, true)
        #expect(model(store).flying.map(\.id) == [me])
    }

    @Test func damagedFileIsSetAsideNotOverwritten() throws {
        let store = tempStore()
        try FileManager.default.createDirectory(
            at: store.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.url)
        let m = model(store)
        #expect(m.notice != nil)
        let kept = try FileManager.default.contentsOfDirectory(atPath: store.url.deletingLastPathComponent().path)
        #expect(kept.contains { $0.hasPrefix("logbook-damaged-") })
    }

    /// Sync takes a pilot it knew and no longer finds here for one the user removed, and removes them
    /// from iCloud. A logbook that starts over must not carry that knowledge along.
    @Test(arguments: [nil, "not json"])
    func aNewLogbookForgetsWhatSyncKnew(file: String?) throws {
        let store = tempStore()
        try FileManager.default.createDirectory(
            at: store.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try file.map { try Data($0.utf8).write(to: store.url) }
        let state = store.url.deletingLastPathComponent().appending(path: "sync-state.json")
        try Data("{}".utf8).write(to: state)
        let m = model(store)
        #expect(m.syncStateURL == state)
        #expect(!FileManager.default.fileExists(atPath: state.path))
        try Data("{}".utf8).write(to: state)
        _ = model(store)
        #expect(FileManager.default.fileExists(atPath: state.path), "a logbook that opens keeps it")
    }

    /// Sync writes its state only once the logbook it matches is on disk.
    @Test func aSaveThatFailedIsTriedAgainAndSyncWaitsForIt() throws {
        let store = tempStore()
        let m = model(store)
        let folder = store.url.deletingLastPathComponent()
        let fm = FileManager.default
        defer { try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }
        try fm.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        var remote = m.logbook
        remote.pilots.append(Pilot(name: "Dana", at: Date(timeIntervalSince1970: 1_800_000_000)))
        #expect(m.adoptRemote(remote) == false)
        #expect(m.notice?.title == "Couldn't Save")
        m.notice = nil
        #expect(m.adoptRemote(remote) == false, "still not saved")
        #expect(m.notice == nil, "said once")
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
        m.retryFile()
        #expect(m.adoptRemote(remote))
        #expect(model(store).pilots.map(\.name) == ["Me", "Dana"])
    }

    /// Before the first unlock after a restart, iOS can launch the app in the background with the
    /// file still locked. Cardinal must not mistake that for a first run and save over the file.
    @Test func unreadableFileIsLeftAloneAndOpenedLater() throws {
        let store = tempStore()
        let a = model(store)
        a.toggleStamp(.airport, "KRIC")
        let saved = try Data(contentsOf: store.url)
        let fm = FileManager.default
        try fm.setAttributes([.posixPermissions: 0o000], ofItemAtPath: store.url.path)
        defer { try? fm.setAttributes([.posixPermissions: 0o644], ofItemAtPath: store.url.path) }

        let b = model(store)
        #expect(b.selected.has(.airport, "KRIC") == false)
        b.toggleStamp(.airport, "KHEF")
        try fm.setAttributes([.posixPermissions: 0o644], ofItemAtPath: store.url.path)
        #expect(try Data(contentsOf: store.url) == saved, "the locked file was not written")

        b.retryFile()
        #expect(b.selected.has(.airport, "KRIC"))
        #expect(b.selected.has(.airport, "KHEF") == false)
        #expect(b.notice == nil)
    }

    @Test func anyNumberOfPilotsCanBeAdded() {
        let m = model(tempStore())
        let before = m.pilots.count
        for i in 0..<40 { m.addPilot(named: "P\(i)") }
        #expect(m.pilots.count == before + 40)
    }

    @Test func pilotNamesStayUnique() {
        let m = model(tempStore())
        let me = m.pilots[0].id
        m.addPilot(named: " Dana ")
        m.addPilot(named: "dána")
        #expect(m.pilots.map(\.name) == ["Me", "Dana", "dána 2"])
        m.rename(me, to: "DANA")
        #expect(m.pilots[0].name == "Me", "a name another pilot has is not taken")
        m.rename(me, to: "  ")
        #expect(m.pilots[0].name == "Me")
        m.rename(me, to: " Riley ")
        #expect(m.pilots[0].name == "Riley")
    }

    @Test func cannotRemoveLastPilot() {
        let m = model(tempStore())
        m.removePilot(m.pilots[0].id)
        #expect(m.pilots.count == 1)
    }

    @Test func removingAPilotDeletesThemFromTheLogbook() {
        let m = model(tempStore())
        m.addPilot(named: "Dana")
        let dana = m.pilots[1].id
        m.removePilot(dana)
        #expect(m.logbook.pilots.map(\.name) == ["Me"])
        #expect(m.logbook.pilots.contains { $0.id == dana } == false)
    }

    @Test func resetClearsTheLastPilotIncludingTheName() {
        let m = model(tempStore())
        let id = m.pilots[0].id
        m.rename(id, to: "Riley")
        m.toggleStamp(.airport, "KRIC")
        m.setSeminar(3)
        #expect(m.pilots[0].airportCount == 1)
        m.resetPilot(id)
        #expect(m.pilots.count == 1)
        #expect(m.pilots[0].name == Pilot.startingName)
        #expect(m.pilots[0].airportCount + m.pilots[0].museumCount + m.pilots[0].seminar.value == 0)
    }
}

@MainActor
struct ExportImportTests {
    private let scratch = Scratch()

    func tempStore() -> FileStore { FileStore(url: scratch.folder().appending(path: "logbook.json")) }

    /// Each model is its own device, with settings of its own.
    func model(_ store: FileStore) -> AppModel { AppModel(store: store, defaults: scratch.defaults()) }

    func source() -> AppModel {
        let a = model(tempStore())
        a.toggleStamp(.airport, "KRIC")
        a.toggleStamp(.airport, "KORF")
        a.toggleStamp(.museum, "udvar")
        a.setSeminar(1)
        a.addPilot(named: "Dana")
        a.toggleStamp(.airport, "KHEF")
        a.updatePlan { $0.museums = true }
        return a
    }

    @Test func exportThenImportOnCleanDeviceMatches() throws {
        let a = source()
        let folder = scratch.folder()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("backup.json")
        try a.exportData().write(to: file)

        let b = model(tempStore())
        var plan = try b.prepareImport(from: file).plan
        #expect(plan.choices.map(\.name) == ["Me", "Dana"])
        #expect(plan.issues == [.noMe])
        plan.me = .backup(a.pilots[1].id)
        b.applyImport(plan)
        #expect(b.logbook == a.logbook, "the passports match")
        #expect(b.meID == a.pilots[1].id)
        #expect(b.selected.name == "Dana")

        // and it survives a relaunch of the clean device
        #expect(model(b.store).logbook == a.logbook)
    }

    @Test func exportingOnePilotLeavesTheOthersOut() throws {
        let a = source()
        let dana = a.pilots[1].id
        let b = model(tempStore())
        let plan = try b.prepareImport(data: try a.exportData(pilots: [dana])).plan
        #expect(plan.choices.map(\.name) == ["Dana"])
        #expect(a.exportFilename(pilots: [dana]) == "Cardinal-Dana-\(a.today.rawValue)")
        #expect(a.exportFilename(pilots: Set(a.pilots.map(\.id))) == a.exportFilename)
    }

    enum Damage { case cutShort, otherJSON }

    @Test(arguments: [Damage.cutShort, .otherJSON])
    func damagedFileIsRejectedAndChangesNothing(_ damage: Damage) throws {
        let b = source()
        let before = b.logbook
        let data =
            switch damage {
            case .cutShort: try b.exportData().dropLast(40)
            case .otherJSON: Data("{}".utf8)
            }
        expectNotABackup(data, in: b)
        #expect(b.logbook == before)
    }

    @Test func mergeKeepsBothSides() throws {
        let a = source()
        let b = model(tempStore())
        b.toggleStamp(.airport, "KROA")
        let me = b.meID
        var plan = try b.prepareImport(data: try a.exportData()).plan
        #expect(
            plan.choices[0].destination == .merge(me), "both devices call their pilot Me, so they are taken to be one")
        #expect(plan.issues == [])
        plan.choices[0].name = "Riley"
        b.applyImport(plan)
        #expect(b.pilots.map(\.name) == ["Riley", "Dana"])
        #expect(b.selected.name == "Riley", "me follows the combined pilot")
        #expect(b.selected.has(.airport, "KROA") && b.selected.has(.airport, "KRIC"))
    }

    @Test func aBackupOnlyANewerCardinalCanOpenAsksForAnUpdate() throws {
        let b = model(tempStore())
        let version = try #require(Bundle.main.shortVersion)
        let newer = String(decoding: try source().exportData(), as: UTF8.self)
            .replacingOccurrences(of: "\"appVersion\" : \"\(version)\"", with: "\"appVersion\" : \"99.0.0\"")
        #expect(try b.prepareImport(data: Data(newer.utf8)).plan.incoming.pilots.isEmpty == false, "it opens if it can")
        let unknown = newer.replacingOccurrences(of: "\"KRIC\"", with: "\"KZZZ\"")
        let error = #expect(throws: ImportFailure.self) { try b.prepareImport(data: Data(unknown.utf8)) }
        #expect(
            error?.localizedDescription
                == "This backup came from a newer version of Cardinal. Update Cardinal to open it.")
    }

    @Test func stampsThatArriveWhileTheImportSheetIsOpenAreKept() throws {
        let b = model(tempStore())
        b.toggleStamp(.airport, "KLYH")
        let plan = try b.prepareImport(data: try source().exportData()).plan
        var synced = b.logbook
        synced.pilots[0].setStamp(.airport, "KROA", stamped: true, at: .now)
        synced.pilots.append(Pilot(name: "Alex", at: .now))
        #expect(b.adoptRemote(synced))
        b.applyImport(plan)
        #expect(b.selected.has(.airport, "KROA") && b.selected.has(.airport, "KRIC"))
        #expect(b.pilots.contains { $0.name == "Alex" })
    }
}

/// Expects `model` to refuse `data` as not a Cardinal backup.
@MainActor
private func expectNotABackup(_ data: Data, in model: AppModel, sourceLocation: SourceLocation = #_sourceLocation) {
    let error = #expect(throws: ImportFailure.self, sourceLocation: sourceLocation) {
        try model.prepareImport(data: data)
    }
    guard case .archive(.notAnArchive)? = error else {
        Issue.record("expected \"not a backup\", got \(String(describing: error))", sourceLocation: sourceLocation)
        return
    }
}
