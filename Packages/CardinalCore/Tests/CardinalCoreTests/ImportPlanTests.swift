// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import XCTest

@testable import CardinalCore

final class ImportPlanTests: XCTestCase {
    func pilot(_ id: String, _ name: String, _ airports: [String] = [], at t: Double = 0) -> Pilot {
        var p = Pilot(id: id, name: name, at: at(t))
        for (i, a) in airports.enumerated() { p.setStamp(.airport, a, stamped: true, at: at(t + Double(i) + 1)) }
        return p
    }

    /// The other device: Riley and Dana.
    func backup() -> Logbook {
        var b = Logbook(pilots: [pilot("a1", "Riley", ["KHEF", "KRIC"]), pilot("a2", "Dana", ["KORF"])])
        b.settings = Settings(home: "KRIC", updatedAt: at(50))
        return b
    }

    func freshDevice() -> Logbook { Logbook(pilots: [pilot("b1", "Me", at: 100)]) }

    func testFreshDevicePlaceholderMakesWayAndAsksWhoIsMe() {
        var plan = ImportPlan(current: freshDevice(), incoming: backup(), me: "b1")
        XCTAssertEqual(plan.roster.map(\.name), ["Riley", "Dana"], "the empty Me is not kept")
        XCTAssertEqual(plan.destinations(for: "a1"), [.new, .skip], "nothing to combine with")
        XCTAssertNil(plan.resolvedMe, "two pilots in the backup, so the person picks")
        XCTAssertEqual(plan.issues, [.noMe])
        plan.me = .backup("a1")
        XCTAssertEqual(plan.issues, [])
        let (book, me) = plan.apply(at: at(200))
        XCTAssertEqual(book.pilots.map(\.name), ["Riley", "Dana"])
        XCTAssertEqual(me, "a1")
        XCTAssertEqual(book.settings.home, "KRIC")
    }

    func testOnePilotBackupOnFreshDeviceNeedsNoChoices() {
        let one = Logbook(pilots: [pilot("a1", "Riley", ["KHEF"])])
        let plan = ImportPlan(current: freshDevice(), incoming: one, me: "b1")
        XCTAssertEqual(plan.resolvedMe, .backup("a1"))
        XCTAssertEqual(plan.issues, [])
    }

    func testPickWhoToBringInAndRenameThem() {
        let device = Logbook(pilots: [pilot("b1", "Pat", ["KROA"], at: 100)])
        var plan = ImportPlan(current: device, incoming: backup(), me: "b1")
        plan.choices[0].destination = .skip
        plan.choices[1].name = "  Dana R. "
        let (book, me) = plan.apply(at: at(200))
        XCTAssertEqual(book.pilots.map(\.name), ["Pat", "Dana R."])
        XCTAssertEqual(me, "b1")
        let dana = book.pilots[1]
        XCTAssertEqual(dana.id, "a2")
        XCTAssertEqual(dana.updatedAt, at(200), "the new name is dated now, so it wins later merges")
    }

    func testSameNameHereIsCombinedByDefault() {
        let device = Logbook(pilots: [pilot("b1", "riley", ["KROA"], at: 100)])
        let plan = ImportPlan(current: device, incoming: backup(), me: "b1")
        XCTAssertEqual(plan.choices.map(\.destination), [.merge("b1"), .new])
        XCTAssertEqual(plan.issues, [])
    }

    func testDuplicateNameBlocksUntilRenamedOrCombined() {
        let device = Logbook(pilots: [pilot("b1", "riley", ["KROA"], at: 100)])
        var plan = ImportPlan(current: device, incoming: backup(), me: "b1")
        plan.choices[0].destination = .new
        XCTAssertEqual(plan.issues, [.duplicateName("riley")])
        XCTAssertTrue(plan.hasClash(.backup("a1")))
        XCTAssertTrue(plan.hasClash(.device("b1")))

        var renamed = plan
        renamed.choices[0].name = "Riley (iPad)"
        XCTAssertEqual(renamed.issues, [])

        plan.choices[0].destination = .merge("b1")
        XCTAssertEqual(plan.issues, [])
    }

    func testDuplicateWithinTheBackupIsCaught() {
        var plan = ImportPlan(current: Logbook(pilots: [pilot("b1", "Pat", ["KROA"])]), incoming: backup(), me: "b1")
        plan.choices[1].name = "RILEY"
        XCTAssertEqual(plan.issues, [.duplicateName("Riley")])
    }

    func testCombiningMakesMeFollowAndKeepsBothSidesStamps() {
        let device = Logbook(pilots: [pilot("b1", "Me", ["KROA"], at: 100)])
        var plan = ImportPlan(current: device, incoming: backup(), me: "b1")
        plan.choices[0].destination = .merge("b1")
        XCTAssertEqual(plan.resolvedMe, .backup("a1"), "me follows the device pilot into the combined one")
        XCTAssertEqual(plan.roster.map(\.name), ["Riley", "Dana"])
        let (book, me) = plan.apply(at: at(200))
        XCTAssertEqual(me, "a1", "the device pilot takes the backup's id so later imports line up")
        let riley = book.pilots[0]
        XCTAssertEqual(riley.name, "Riley")
        XCTAssertTrue(riley.has(.airport, "KROA") && riley.has(.airport, "KHEF") && riley.has(.airport, "KRIC"))
        XCTAssertFalse(book.pilots.contains { $0.id == "b1" }, "the old id is gone")

        // Importing the same backup again finds Riley by id and changes nothing.
        let again = ImportPlan(current: book, incoming: backup(), me: me)
        XCTAssertFalse(again.roster[0].changed, "shown as unchanged")
        XCTAssertEqual(again.choices[0].destination, .merge("a1"))
        XCTAssertEqual(again.issues, [])
        XCTAssertEqual(again.apply(at: at(300)).logbook, book)
    }

    func testSamePilotByIDMergesByDefault() {
        var mine = backup()
        mine.pilots[0].setStamp(.airport, "KROA", stamped: true, at: at(60))
        let plan = ImportPlan(current: mine, incoming: backup(), me: "a1")
        XCTAssertEqual(plan.choices.map(\.destination), [.merge("a1"), .merge("a2")])
        XCTAssertEqual(plan.destinations(for: "a1"), [.merge("a1"), .overwrite("a1"), .new, .skip])
        XCTAssertEqual(plan.issues, [])
        let book = plan.apply(at: at(200)).logbook
        XCTAssertEqual(book.pilots.count, 2)
        XCTAssertTrue(book.pilots[0].has(.airport, "KROA") && book.pilots[0].has(.airport, "KHEF"))
        XCTAssertEqual(book, mine.merged(with: backup()), "with no edits, adding is the plain merge")
    }

    func testKeepingASecondCopyGetsANewID() {
        var plan = ImportPlan(current: backup(), incoming: backup(), me: "a1")
        plan.choices = [plan.choices[0]]
        plan.choices[0].destination = .new
        plan.choices[0].name = "Riley 2"
        let book = plan.apply(at: at(200)).logbook
        XCTAssertEqual(book.pilots.map(\.name), ["Riley", "Dana", "Riley 2"])
        XCTAssertEqual(Set(book.pilots.map(\.id)).count, book.pilots.count)
    }

    func testAPilotCanOnlyBeCombinedOnce() {
        let device = Logbook(pilots: [pilot("b1", "Pat", ["KROA"])])
        var plan = ImportPlan(current: device, incoming: backup(), me: "b1")
        XCTAssertEqual(plan.destinations(for: "a2"), [.merge("b1"), .overwrite("b1"), .new, .skip])
        plan.choices[0].destination = .merge("b1")
        XCTAssertEqual(plan.destinations(for: "a2"), [.new, .skip])
    }

    func testPilotLimit() {
        let device = Logbook(pilots: (0..<15).map { pilot("d\($0)", "D\($0)", ["KROA"]) })
        let plan = ImportPlan(current: device, incoming: backup(), me: "d0")
        XCTAssertEqual(plan.issues, [.tooManyPilots(17)])
    }

    func testSettingsChoice() {
        let device = Logbook(
            pilots: [pilot("b1", "Pat", ["KROA"])], settings: Settings(home: "KORF", updatedAt: at(90)))
        var plan = ImportPlan(current: device, incoming: backup(), me: "b1")
        XCTAssertFalse(plan.useBackupSettings, "this device's settings are newer")
        XCTAssertEqual(plan.apply(at: at(200)).logbook.settings.home, "KORF")
        plan.useBackupSettings = true
        let s = plan.apply(at: at(200)).logbook.settings
        XCTAssertEqual(s.home, "KRIC")
        XCTAssertEqual(s.updatedAt, at(200), "dated now so the choice holds on the next merge")
    }

    func testBlankNameAndNothingPicked() {
        var plan = ImportPlan(current: freshDevice(), incoming: backup(), me: "b1")
        plan.me = .backup("a1")
        plan.choices[0].name = "  "
        XCTAssertEqual(plan.issues, [.blankName])
        plan.choices[0].destination = .skip
        plan.choices[1].destination = .skip
        XCTAssertEqual(plan.issues, [.noPilots])
    }

    func testImportNeverRemovesADevicePilot() {
        var device = backup()
        device.pilots.append(pilot("b1", "Pat", ["KROA"], at: 100))
        let one = Logbook(pilots: [pilot("a1", "Riley", ["KHEF"])])
        let plan = ImportPlan(current: device, incoming: one, me: "a1")
        XCTAssertEqual(plan.roster.map(\.name), ["Dana", "Pat", "Riley"])
        let book = plan.apply(at: at(200)).logbook
        XCTAssertEqual(Set(book.pilots.map(\.id)), ["a1", "a2", "b1"])
    }

    /// The backup was made, then the pilot here was cleared. Restoring brings every stamp back,
    /// for a pilot matched by name and for the same pilot by id.
    func testRestoreBringsBackStampsClearedAfterTheBackup() {
        for sameID in [false, true] {
            var here = pilot(sameID ? "a1" : "b1", "Riley", ["KHEF", "KRIC", "KROA"], at: 10)
            here.reset(at: at(100))
            here.rename("Riley", at: at(100))
            here.setStamp(.airport, "KJYO", stamped: true, at: at(110))
            here.setSeminar(1, at: at(110))
            var old = pilot("a1", "Riley", ["KHEF", "KRIC"])
            old.setStamp(.museum, "m1", stamped: true, at: at(5))
            old.setSeminar(2, at: at(5))
            let device = Logbook(pilots: [here])
            let plan = ImportPlan(current: device, incoming: Logbook(pilots: [old]), me: here.id)
            XCTAssertEqual(plan.choices[0].destination, .merge(here.id))
            let line = plan.roster[0]
            XCTAssertEqual(
                [line.airports, line.airportsAdded, line.airportsRemoved, line.museums, line.museumsAdded],
                [3, 2, 0, 1, 1], "the preview shows the count after import and what the backup adds")
            XCTAssertTrue(line.changed)

            let riley = plan.apply(at: at(200)).logbook.pilots[0]
            XCTAssertEqual(Set(riley.airports.filter { !$0.value.removed }.keys), ["KHEF", "KRIC", "KJYO"])
            XCTAssertFalse(riley.has(.airport, "KROA"), "a removal the backup doesn't undo stays")
            XCTAssertTrue(riley.has(.museum, "m1"))
            XCTAssertEqual(riley.seminar.value, 2)
            XCTAssertEqual(
                riley.airports["KHEF"]?.updatedAt, at(200), "dated now so a sync with the old removal keeps it")
            XCTAssertEqual(
                riley.merged(with: here).airportCount, 3,
                "syncing with a device that still has the removals keeps the restored stamps")
        }
    }

    func testImportNeverRemovesAStampHere() {
        let device = Logbook(pilots: [pilot("a1", "Riley", ["KHEF"], at: 100)])
        var old = pilot("a1", "Riley", ["KHEF"])
        old.setStamp(.airport, "KHEF", stamped: false, at: at(150))
        let book = ImportPlan(current: device, incoming: Logbook(pilots: [old]), me: "a1").apply(at: at(200)).logbook
        XCTAssertTrue(book.pilots[0].has(.airport, "KHEF"))
    }

    /// Overwrite makes the pilot here match the backup: stamps since are removed, the backup's
    /// come back, and a sync with the old state keeps the result.
    func testOverwriteMakesThePilotMatchTheBackup() {
        var here = pilot("b1", "Riley", ["KHEF", "KROA"], at: 10)
        here.setStamp(.airport, "KRIC", stamped: false, at: at(100))
        here.setSeminar(3, at: at(100))
        var old = pilot("a1", "Riley", ["KHEF", "KRIC"])
        old.setStamp(.museum, "m1", stamped: true, at: at(5))
        var plan = ImportPlan(current: Logbook(pilots: [here]), incoming: Logbook(pilots: [old]), me: "b1")
        XCTAssertEqual(plan.destinations(for: "a1"), [.merge("b1"), .overwrite("b1"), .new, .skip])
        plan.choices[0].destination = .overwrite("b1")
        let line = plan.roster[0]
        XCTAssertEqual(line.source, .overwritten)
        XCTAssertEqual([line.airports, line.museums], [2, 1])

        let riley = plan.apply(at: at(200)).logbook.pilots[0]
        XCTAssertEqual(riley.id, "a1")
        XCTAssertEqual(Set(riley.airports.filter { !$0.value.removed }.keys), ["KHEF", "KRIC"])
        XCTAssertTrue(riley.has(.museum, "m1"))
        XCTAssertEqual(riley.seminar.value, 0)
        XCTAssertEqual(riley.airports["KHEF"], here.airports["KHEF"], "an unchanged stamp keeps its date")
        let synced = riley.merged(with: here)
        XCTAssertEqual(Set(synced.airports.filter { !$0.value.removed }.keys), ["KHEF", "KRIC"])
        XCTAssertEqual(synced.seminar.value, 0)
    }
}
