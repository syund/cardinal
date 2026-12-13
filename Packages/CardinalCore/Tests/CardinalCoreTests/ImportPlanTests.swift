// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Testing

@testable import CardinalCore

struct ImportPlanTests {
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

    @Test func freshDevicePlaceholderMakesWayAndAsksWhoIsMe() {
        var plan = ImportPlan(current: freshDevice(), incoming: backup(), me: "b1")
        #expect(plan.roster.map(\.name) == ["Riley", "Dana"], "the empty Me is not kept")
        #expect(plan.destinations(for: "a1") == [.new, .skip], "nothing to combine with")
        #expect(plan.resolvedMe == nil, "two pilots in the backup, so the person picks")
        #expect(plan.issues == [.noMe])
        plan.me = .backup("a1")
        #expect(plan.issues == [])
        let (book, me) = plan.apply(at: at(200))
        #expect(book.pilots.map(\.name) == ["Riley", "Dana"])
        #expect(me == "a1")
        #expect(book.settings.home == "KRIC")
    }

    @Test func onePilotBackupOnFreshDeviceNeedsNoChoices() {
        let one = Logbook(pilots: [pilot("a1", "Riley", ["KHEF"])])
        let plan = ImportPlan(current: freshDevice(), incoming: one, me: "b1")
        #expect(plan.resolvedMe == .backup("a1"))
        #expect(plan.issues == [])
    }

    @Test func pickWhoToBringInAndRenameThem() {
        let device = Logbook(pilots: [pilot("b1", "Pat", ["KROA"], at: 100)])
        var plan = ImportPlan(current: device, incoming: backup(), me: "b1")
        plan.choices[0].destination = .skip
        plan.choices[1].name = "  Dana R. "
        let (book, me) = plan.apply(at: at(200))
        #expect(book.pilots.map(\.name) == ["Pat", "Dana R."])
        #expect(me == "b1")
        let dana = book.pilots[1]
        #expect(dana.id == "a2")
        #expect(dana.updatedAt == at(200), "the new name is dated now, so it wins later merges")
    }

    @Test func sameNameHereIsCombinedByDefault() {
        let device = Logbook(pilots: [pilot("b1", "riley", ["KROA"], at: 100)])
        let plan = ImportPlan(current: device, incoming: backup(), me: "b1")
        #expect(plan.choices.map(\.destination) == [.merge("b1"), .new])
        #expect(plan.issues == [])
    }

    @Test func duplicateNameBlocksUntilRenamedOrCombined() {
        let device = Logbook(pilots: [pilot("b1", "riley", ["KROA"], at: 100)])
        var plan = ImportPlan(current: device, incoming: backup(), me: "b1")
        plan.choices[0].destination = .new
        #expect(plan.issues == [.duplicateName("riley")])
        #expect(plan.hasClash(.backup("a1")))
        #expect(plan.hasClash(.device("b1")))

        var renamed = plan
        renamed.choices[0].name = "Riley (iPad)"
        #expect(renamed.issues == [])

        plan.choices[0].destination = .merge("b1")
        #expect(plan.issues == [])
    }

    @Test func duplicateWithinTheBackupIsCaught() {
        var plan = ImportPlan(current: Logbook(pilots: [pilot("b1", "Pat", ["KROA"])]), incoming: backup(), me: "b1")
        plan.choices[1].name = "RILEY"
        #expect(plan.issues == [.duplicateName("Riley")])
    }

    @Test func combiningMakesMeFollowAndKeepsBothSidesStamps() {
        let device = Logbook(pilots: [pilot("b1", "Me", ["KROA"], at: 100)])
        var plan = ImportPlan(current: device, incoming: backup(), me: "b1")
        plan.choices[0].destination = .merge("b1")
        #expect(plan.resolvedMe == .backup("a1"), "me follows the device pilot into the combined one")
        #expect(plan.roster.map(\.name) == ["Riley", "Dana"])
        let (book, me) = plan.apply(at: at(200))
        #expect(me == "a1", "the device pilot takes the backup's id so later imports line up")
        let riley = book.pilots[0]
        #expect(riley.name == "Riley")
        #expect(riley.has(.airport, "KROA") && riley.has(.airport, "KHEF") && riley.has(.airport, "KRIC"))
        #expect(book.pilots.contains { $0.id == "b1" } == false, "the old id is gone")

        // Importing the same backup again finds Riley by id and changes nothing.
        let again = ImportPlan(current: book, incoming: backup(), me: me)
        #expect(again.roster[0].changed == false, "shown as unchanged")
        #expect(again.choices[0].destination == .merge("a1"))
        #expect(again.issues == [])
        #expect(again.apply(at: at(300)).logbook == book)
    }

    @Test func samePilotByIDMergesByDefault() {
        var mine = backup()
        mine.pilots[0].setStamp(.airport, "KROA", stamped: true, at: at(60))
        let plan = ImportPlan(current: mine, incoming: backup(), me: "a1")
        #expect(plan.choices.map(\.destination) == [.merge("a1"), .merge("a2")])
        #expect(plan.destinations(for: "a1") == [.merge("a1"), .overwrite("a1"), .new, .skip])
        #expect(plan.issues == [])
        let book = plan.apply(at: at(200)).logbook
        #expect(book.pilots.count == 2)
        #expect(book.pilots[0].has(.airport, "KROA") && book.pilots[0].has(.airport, "KHEF"))
        #expect(book == mine.merged(with: backup()), "with no edits, adding is the plain merge")
    }

    @Test func keepingASecondCopyGetsANewID() {
        var plan = ImportPlan(current: backup(), incoming: backup(), me: "a1")
        plan.choices = [plan.choices[0]]
        plan.choices[0].destination = .new
        plan.choices[0].name = "Riley 2"
        let book = plan.apply(at: at(200)).logbook
        #expect(book.pilots.map(\.name) == ["Riley", "Dana", "Riley 2"])
        #expect(Set(book.pilots.map(\.id)).count == book.pilots.count)
    }

    @Test func aPilotCanOnlyBeCombinedOnce() {
        let device = Logbook(pilots: [pilot("b1", "Pat", ["KROA"])])
        var plan = ImportPlan(current: device, incoming: backup(), me: "b1")
        #expect(plan.destinations(for: "a2") == [.merge("b1"), .overwrite("b1"), .new, .skip])
        plan.choices[0].destination = .merge("b1")
        #expect(plan.destinations(for: "a2") == [.new, .skip])
    }

    @Test func anyNumberOfPilotsCanBeImported() {
        let device = Logbook(pilots: (0..<40).map { pilot("d\($0)", "D\($0)", ["KROA"]) })
        let plan = ImportPlan(current: device, incoming: backup(), me: "d0")
        #expect(plan.roster.count == 42)
        #expect(plan.issues.isEmpty)
    }

    @Test func settingsChoice() {
        let device = Logbook(
            pilots: [pilot("b1", "Pat", ["KROA"])], settings: Settings(home: "KORF", updatedAt: at(90)))
        var plan = ImportPlan(current: device, incoming: backup(), me: "b1")
        #expect(plan.useBackupSettings == false, "this device's settings are newer")
        #expect(plan.apply(at: at(200)).logbook.settings.home == "KORF")
        plan.useBackupSettings = true
        let s = plan.apply(at: at(200)).logbook.settings
        #expect(s.home == "KRIC")
        #expect(s.updatedAt == at(200), "dated now so the choice holds on the next merge")
    }

    @Test func blankNameAndNothingPicked() {
        var plan = ImportPlan(current: freshDevice(), incoming: backup(), me: "b1")
        plan.me = .backup("a1")
        plan.choices[0].name = "  "
        #expect(plan.issues == [.blankName])
        plan.choices[0].destination = .skip
        plan.choices[1].destination = .skip
        #expect(plan.issues == [.noPilots])
    }

    @Test func importNeverRemovesADevicePilot() {
        var device = backup()
        device.pilots.append(pilot("b1", "Pat", ["KROA"], at: 100))
        let one = Logbook(pilots: [pilot("a1", "Riley", ["KHEF"])])
        let plan = ImportPlan(current: device, incoming: one, me: "a1")
        #expect(plan.roster.map(\.name) == ["Dana", "Pat", "Riley"])
        let book = plan.apply(at: at(200)).logbook
        #expect(Set(book.pilots.map(\.id)) == ["a1", "a2", "b1"])
    }

    /// The backup was made, then the pilot here was cleared. Restoring brings every stamp back,
    /// for a pilot matched by name and for the same pilot by id.
    @Test(arguments: [false, true])
    func restoreBringsBackStampsClearedAfterTheBackup(sameID: Bool) {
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
        #expect(plan.choices[0].destination == .merge(here.id))
        let line = plan.roster[0]
        #expect(
            [line.airports, line.airportsAdded, line.airportsRemoved, line.museums, line.museumsAdded] == [
                3, 2, 0, 1, 1,
            ], "the preview shows the count after import and what the backup adds")
        #expect(line.changed)

        let riley = plan.apply(at: at(200)).logbook.pilots[0]
        #expect(Set(riley.airports.filter { !$0.value.removed }.keys) == ["KHEF", "KRIC", "KJYO"])
        #expect(riley.has(.airport, "KROA") == false, "a removal the backup doesn't undo stays")
        #expect(riley.has(.museum, "m1"))
        #expect(riley.seminar.value == 2)
        #expect(riley.airports["KHEF"]?.updatedAt == at(200), "dated now so a sync with the old removal keeps it")
        #expect(
            riley.merged(with: here).airportCount == 3,
            "syncing with a device that still has the removals keeps the restored stamps")
    }

    @Test func importNeverRemovesAStampHere() {
        let device = Logbook(pilots: [pilot("a1", "Riley", ["KHEF"], at: 100)])
        var old = pilot("a1", "Riley", ["KHEF"])
        old.setStamp(.airport, "KHEF", stamped: false, at: at(150))
        let book = ImportPlan(current: device, incoming: Logbook(pilots: [old]), me: "a1").apply(at: at(200)).logbook
        #expect(book.pilots[0].has(.airport, "KHEF"))
    }

    /// Overwrite makes the pilot here match the backup: stamps since are removed, the backup's
    /// come back, and a sync with the old state keeps the result.
    @Test func overwriteMakesThePilotMatchTheBackup() {
        var here = pilot("b1", "Riley", ["KHEF", "KROA"], at: 10)
        here.setStamp(.airport, "KRIC", stamped: false, at: at(100))
        here.setSeminar(3, at: at(100))
        var old = pilot("a1", "Riley", ["KHEF", "KRIC"])
        old.setStamp(.museum, "m1", stamped: true, at: at(5))
        var plan = ImportPlan(current: Logbook(pilots: [here]), incoming: Logbook(pilots: [old]), me: "b1")
        #expect(plan.destinations(for: "a1") == [.merge("b1"), .overwrite("b1"), .new, .skip])
        plan.choices[0].destination = .overwrite("b1")
        let line = plan.roster[0]
        #expect(line.source == .overwritten)
        #expect([line.airports, line.museums] == [2, 1])

        let riley = plan.apply(at: at(200)).logbook.pilots[0]
        #expect(riley.id == "a1")
        #expect(Set(riley.airports.filter { !$0.value.removed }.keys) == ["KHEF", "KRIC"])
        #expect(riley.has(.museum, "m1"))
        #expect(riley.seminar.value == 0)
        #expect(riley.airports["KHEF"] == here.airports["KHEF"], "an unchanged stamp keeps its date")
        let synced = riley.merged(with: here)
        #expect(Set(synced.airports.filter { !$0.value.removed }.keys) == ["KHEF", "KRIC"])
        #expect(synced.seminar.value == 0)
    }
}
