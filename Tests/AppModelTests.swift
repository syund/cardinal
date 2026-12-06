// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import XCTest

@testable import Cardinal

@MainActor
final class AppModelTests: XCTestCase {
    /// Shared by every model in one test, as one device's settings are shared across launches.
    lazy var defaults = freshDefaults()

    func tempStore() -> FileStore { FileStore(url: temporaryFolder().appendingPathComponent("logbook.json")) }

    func model(_ store: FileStore) -> AppModel { AppModel(store: store, defaults: defaults) }

    func testStampPersistsAcrossModels() {
        let store = tempStore()
        let a = model(store)
        a.toggleStamp(.airport, "KRIC")
        let b = model(store)
        XCTAssertTrue(b.selected.has(.airport, "KRIC"))
        b.toggleStamp(.airport, "KRIC")
        XCTAssertFalse(model(store).selected.has(.airport, "KRIC"))
    }

    func testMeIsKeptPerDeviceAndSurvivesAMerge() throws {
        let store = tempStore()
        let a = model(store)
        a.addPilot(named: "Riley")
        let riley = a.selected.id
        a.setMe(riley)
        a.selectedID = a.pilots[0].id
        XCTAssertEqual(a.meID, riley)
        let b = model(store)
        XCTAssertEqual(b.meID, riley)
        XCTAssertEqual(b.selected.id, riley)
        b.removePilot(riley)
        XCTAssertNotEqual(b.meID, riley)
        XCTAssertEqual(b.selected.id, b.meID)
    }

    func testHomeStartsAt0V4AndGroundVisitsPersistIndependently() {
        let store = tempStore()
        let a = model(store)
        XCTAssertEqual(a.home.id, "0V4")
        XCTAssertEqual(a.groundVisits, ["KDCA"])
        a.setGroundVisit("KIAD", true)
        a.setGroundVisit("KDCA", false)
        let b = model(store)
        XCTAssertEqual(b.groundVisits, ["KIAD"])
        XCTAssertNotEqual(b.anchors["udvar"]?.field.id, "KIAD")
        XCTAssertEqual(b.planner?.groundVisits, ["KIAD"])
    }

    func testPilotsSitOutOfTheTrip() {
        let store = tempStore()
        let a = model(store)
        let me = a.meID
        XCTAssertEqual(a.flying.map(\.id), [me])
        a.setFlying(me, false)
        XCTAssertEqual(a.flying.map(\.id), [me], "the only pilot always flies")
        a.addPilot(named: "Alex")
        let alex = a.selected.id
        XCTAssertEqual(a.flying.map(\.id), [alex], "me still sits out; Alex joins")
        XCTAssertEqual(a.planner?.crew.map(\.id), [alex])
        a.setFlying(alex, false)
        XCTAssertTrue(a.flying.isEmpty)
        XCTAssertNil(a.planner)
        a.setFlying(me, true)
        XCTAssertEqual(model(store).flying.map(\.id), [me])
    }

    func testDamagedFileIsSetAsideNotOverwritten() throws {
        let store = tempStore()
        try FileManager.default.createDirectory(
            at: store.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.url)
        let m = model(store)
        XCTAssertNotNil(m.notice)
        let kept = try FileManager.default.contentsOfDirectory(atPath: store.url.deletingLastPathComponent().path)
        XCTAssertTrue(kept.contains { $0.hasPrefix("logbook-damaged-") })
    }

    /// Before the first unlock after a restart, iOS can launch the app in the background with the
    /// file still locked. Cardinal must not mistake that for a first run and save over the file.
    func testUnreadableFileIsLeftAloneAndOpenedLater() throws {
        let store = tempStore()
        let a = model(store)
        a.toggleStamp(.airport, "KRIC")
        let saved = try Data(contentsOf: store.url)
        let fm = FileManager.default
        try fm.setAttributes([.posixPermissions: 0o000], ofItemAtPath: store.url.path)
        defer { try? fm.setAttributes([.posixPermissions: 0o644], ofItemAtPath: store.url.path) }

        let b = model(store)
        XCTAssertFalse(b.selected.has(.airport, "KRIC"))
        b.toggleStamp(.airport, "KHEF")
        try fm.setAttributes([.posixPermissions: 0o644], ofItemAtPath: store.url.path)
        XCTAssertEqual(try Data(contentsOf: store.url), saved, "the locked file was not written")

        b.reopenIfUnread()
        XCTAssertTrue(b.selected.has(.airport, "KRIC"))
        XCTAssertFalse(b.selected.has(.airport, "KHEF"))
        XCTAssertNil(b.notice)
    }

    func testPilotLimit() {
        let m = model(tempStore())
        for i in 0..<(Logbook.maxPilots + 2) { m.addPilot(named: "P\(i)") }
        XCTAssertEqual(m.pilots.count, Logbook.maxPilots)
    }

    func testPilotNamesStayUnique() {
        let m = model(tempStore())
        let me = m.pilots[0].id
        m.addPilot(named: " Dana ")
        m.addPilot(named: "dána")
        XCTAssertEqual(m.pilots.map(\.name), ["Me", "Dana", "dána 2"])
        m.rename(me, to: "DANA")
        XCTAssertEqual(m.pilots[0].name, "Me", "a name another pilot has is not taken")
        m.rename(me, to: "  ")
        XCTAssertEqual(m.pilots[0].name, "Me")
        m.rename(me, to: " Riley ")
        XCTAssertEqual(m.pilots[0].name, "Riley")
    }

    func testCannotRemoveLastPilot() {
        let m = model(tempStore())
        m.removePilot(m.pilots[0].id)
        XCTAssertEqual(m.pilots.count, 1)
    }

    func testRemovingAPilotDeletesThemFromTheLogbook() {
        let m = model(tempStore())
        m.addPilot(named: "Dana")
        let dana = m.pilots[1].id
        m.removePilot(dana)
        XCTAssertEqual(m.logbook.pilots.map(\.name), ["Me"])
        XCTAssertFalse(m.logbook.pilots.contains { $0.id == dana })
    }

    func testResetClearsTheLastPilotIncludingTheName() {
        let m = model(tempStore())
        let id = m.pilots[0].id
        m.rename(id, to: "Riley")
        m.toggleStamp(.airport, "KRIC")
        m.setSeminar(3)
        XCTAssertEqual(m.pilots[0].airportCount, 1)
        m.resetPilot(id)
        XCTAssertEqual(m.pilots.count, 1)
        XCTAssertEqual(m.pilots[0].name, Pilot.startingName)
        XCTAssertEqual(m.pilots[0].airportCount + m.pilots[0].museumCount + m.pilots[0].seminar.value, 0)
    }
}

@MainActor
final class ExportImportTests: XCTestCase {
    func tempStore() -> FileStore { FileStore(url: temporaryFolder().appendingPathComponent("logbook.json")) }

    /// Each model is its own device, with settings of its own.
    func model(_ store: FileStore) -> AppModel { AppModel(store: store, defaults: freshDefaults()) }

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

    func testExportThenImportOnCleanDeviceMatches() throws {
        let a = source()
        let folder = temporaryFolder()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("backup.json")
        try a.exportData().write(to: file)

        let b = model(tempStore())
        var plan = try b.prepareImport(from: file).plan
        XCTAssertEqual(plan.choices.map(\.name), ["Me", "Dana"])
        XCTAssertEqual(plan.issues, [.noMe])
        plan.me = .backup(a.pilots[1].id)
        b.applyImport(plan)
        XCTAssertEqual(b.logbook, a.logbook, "the passports match")
        XCTAssertEqual(b.meID, a.pilots[1].id)
        XCTAssertEqual(b.selected.name, "Dana")

        // and it survives a relaunch of the clean device
        XCTAssertEqual(model(b.store).logbook, a.logbook)
    }

    func testExportingOnePilotLeavesTheOthersOut() throws {
        let a = source()
        let dana = a.pilots[1].id
        let b = model(tempStore())
        let plan = try b.prepareImport(data: try a.exportData(pilots: [dana])).plan
        XCTAssertEqual(plan.choices.map(\.name), ["Dana"])
        XCTAssertEqual(a.exportFilename(pilots: [dana]), "Cardinal-Dana-\(a.today.rawValue)")
        XCTAssertEqual(a.exportFilename(pilots: Set(a.pilots.map(\.id))), a.exportFilename)
    }

    func testDamagedFileIsRejectedAndChangesNothing() throws {
        let b = source()
        let before = b.logbook
        var data = try b.exportData()
        data.removeLast(40)
        XCTAssertThrowsError(try b.prepareImport(data: data))
        XCTAssertThrowsError(try b.prepareImport(data: Data("{}".utf8)))
        XCTAssertEqual(b.logbook, before)
    }

    func testMergeKeepsBothSides() throws {
        let a = source()
        let b = model(tempStore())
        b.toggleStamp(.airport, "KROA")
        let me = b.meID
        var plan = try b.prepareImport(data: try a.exportData()).plan
        XCTAssertEqual(
            plan.choices[0].destination, .merge(me), "both devices call their pilot Me, so they are taken to be one")
        XCTAssertEqual(plan.issues, [])
        plan.choices[0].name = "Riley"
        b.applyImport(plan)
        XCTAssertEqual(b.pilots.map(\.name), ["Riley", "Dana"])
        XCTAssertEqual(b.selected.name, "Riley", "me follows the combined pilot")
        XCTAssertTrue(b.selected.has(.airport, "KROA") && b.selected.has(.airport, "KRIC"))
    }
}
