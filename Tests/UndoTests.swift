// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import Foundation
import Testing

@testable import Cardinal

/// Shaking the device undoes the last change. Taking a change back is a new change, dated later,
/// so a merge with a copy from before or after it never loses or revives a stamp.
@MainActor
struct UndoTests {
    private let scratch = Scratch()
    private let undo = UndoManager()
    /// Each reading is a second later, as the app's clock is whole seconds.
    private let clock = TickingClock()

    private func model() -> AppModel {
        let store = FileStore(url: scratch.folder().appending(path: "logbook.json"))
        let model = AppModel(store: store, defaults: scratch.defaults(), clock: clock.read)
        model.undoManager = undo
        undo.groupsByEvent = false
        return model
    }

    /// One user action is one undo step.
    private func act(_ body: () -> Void) {
        undo.beginUndoGrouping()
        body()
        undo.endUndoGrouping()
    }

    @Test func undoingAStampRemovesItWithADatedRemovalAndRedoStampsAgain() throws {
        let m = model()
        act { m.toggleStamp(.airport, "KJYO") }
        #expect(undo.undoActionName == "Stamp KJYO")
        let stamped = m.logbook
        undo.undo()
        #expect(m.selected.has(.airport, "KJYO") == false)
        let removal = try #require(m.selected.airports["KJYO"])
        #expect(removal.removed)
        #expect(removal.updatedAt > (try #require(stamped.pilots[0].airports["KJYO"])).updatedAt)
        #expect(undo.redoActionName == "Stamp KJYO")
        undo.redo()
        #expect(m.selected.has(.airport, "KJYO"))
        #expect(m.selected.day(.airport, "KJYO") == stamped.pilots[0].day(.airport, "KJYO"))
    }

    @Test func aMergeNeverBringsBackAStampThatWasUndone() {
        let m = model()
        act { m.toggleStamp(.airport, "KJYO") }
        let stamped = m.logbook
        undo.undo()
        let undone = m.logbook
        #expect(undone.merged(with: stamped) == stamped.merged(with: undone), "commutative")
        #expect(undone.merged(with: stamped).pilots[0].has(.airport, "KJYO") == false)
        #expect(undone.merged(with: undone) == undone, "idempotent")
        undo.redo()
        #expect(m.logbook.merged(with: undone).pilots[0].has(.airport, "KJYO"), "and redo beats the removal")
    }

    @Test func undoingARemovalBringsBackTheStampOnItsDay() throws {
        let m = model()
        let day = try #require(CalendarDay(rawValue: "2026-09-05"))
        act { m.setStampDay(.airport, "KHEF", day) }
        act { m.removeStamp(.airport, "KHEF") }
        #expect(undo.undoActionName == "Remove Stamp KHEF")
        undo.undo()
        #expect(m.selected.day(.airport, "KHEF") == day)
        undo.redo()
        #expect(m.selected.has(.airport, "KHEF") == false)
    }

    @Test func undoingADateChangeRestoresTheOldDate() throws {
        let m = model()
        let first = try #require(CalendarDay(rawValue: "2026-09-05"))
        let second = try #require(CalendarDay(rawValue: "2026-10-12"))
        act { m.setStampDay(.airport, "KHEF", first) }
        act { m.setStampDay(.airport, "KHEF", second) }
        #expect(undo.undoActionName == "Change Date KHEF")
        undo.undo()
        #expect(m.selected.day(.airport, "KHEF") == first)
        undo.redo()
        #expect(m.selected.day(.airport, "KHEF") == second)
    }

    @Test func aMuseumUndoIsNamedForTheMuseum() throws {
        let m = model()
        let museum = try #require(m.catalog.museums.first)
        act { m.toggleStamp(.museum, museum.id) }
        #expect(undo.undoActionName == "Stamp \(museum.name)")
    }

    @Test func undoPutsTheStampBackOnThePilotWhoHadIt() throws {
        let m = model()
        act { m.addPilot(named: "Riley") }
        let riley = m.selectedID
        let me = m.meID
        act { m.toggleStamp(.airport, "KJYO") }
        m.selectedID = me
        undo.undo()
        #expect(m.pilots.first { $0.id == riley }?.has(.airport, "KJYO") == false)
        #expect(m.selected.has(.airport, "KJYO") == false)
    }

    @Test func withSeveralPilotsAnUndoNamesWhoseItIs() {
        let m = model()
        act { m.toggleStamp(.airport, "KJYO") }
        #expect(m.undoTitle == "Undo Stamp KJYO")
        act { m.addPilot(named: "Dana") }
        act { m.toggleStamp(.airport, "KJYO") }
        #expect(m.undoTitle == "Undo Stamp KJYO for Dana")
    }

    @Test func undoingARenameRestoresTheName() {
        let m = model()
        let id = m.selectedID
        act { m.rename(id, to: "Riley") }
        #expect(undo.undoActionName == "Rename Me")
        undo.undo()
        #expect(m.selected.name == Pilot.startingName)
        #expect(undo.redoActionName == "Rename Me")
        undo.redo()
        #expect(m.selected.name == "Riley")
    }

    @Test func aRefusedRenameRegistersNothing() {
        let m = model()
        act { m.addPilot(named: "Riley") }
        undo.removeAllActions()
        act { m.rename(m.selectedID, to: "  ") }
        act { m.rename(m.selectedID, to: "Riley") }
        act { m.rename(m.pilots[0].id, to: "Riley") }
        #expect(undo.undoActionName.isEmpty, "blank, unchanged and taken names change nothing")
    }

    @Test func undoingAnAddedPilotRemovesThemAndRedoBringsThemBack() {
        let m = model()
        act { m.addPilot(named: "Riley") }
        #expect(undo.undoActionName == "Add Riley")
        let riley = m.selectedID
        undo.undo()
        #expect(m.pilots.map(\.name) == [Pilot.startingName])
        #expect(m.selected.id == m.meID)
        undo.redo()
        #expect(m.pilots.map(\.id).contains(riley))
        #expect(m.selectedID == riley)
    }

    @Test func undoingARemovedPilotBringsBackTheirStampsInPlace() throws {
        let m = model()
        act { m.addPilot(named: "Riley") }
        act { m.addPilot(named: "Alex") }
        let riley = try #require(m.pilots.first { $0.name == "Riley" }).id
        m.selectedID = riley
        act { m.toggleStamp(.airport, "KJYO") }
        act { m.setSeminar(2) }
        let before = try #require(m.pilots.first { $0.id == riley })
        undo.removeAllActions()
        act { m.removePilot(riley) }
        #expect(undo.undoActionName == "Remove Riley")
        #expect(m.pilots.map(\.name) == [Pilot.startingName, "Alex"])
        undo.undo()
        #expect(m.pilots.map(\.name) == [Pilot.startingName, "Riley", "Alex"])
        let back = try #require(m.pilots.first { $0.id == riley })
        #expect(back.has(.airport, "KJYO"))
        #expect(back.seminar.value == 2)
        #expect(back.name == before.name)
        #expect(m.selectedID == riley, "the pilot who was open is open again")
        undo.redo()
        #expect(m.pilots.map(\.name) == [Pilot.startingName, "Alex"])
    }

    /// Removing the pilot would take the stamp from every device.
    @Test func undoingAnAddedPilotKeepsOneStampedElsewhereSince() throws {
        let m = model()
        act { m.addPilot(named: "Riley") }
        act { m.toggleStamp(.airport, "KHEF") }
        var synced = m.logbook
        synced.pilots[1].setStamp(.airport, "KJYO", stamped: true, at: clock.read())
        #expect(m.adoptRemote(synced))
        undo.undo()
        undo.undo()
        #expect(m.pilots.count == 2)
        #expect(m.pilots.last?.has(.airport, "KJYO") == true)
        #expect(m.pilots.last?.has(.airport, "KHEF") == false)
    }

    @Test func undoingARemovedPilotWhoWasMeMakesThemMeAgain() throws {
        let m = model()
        act { m.addPilot(named: "Riley") }
        let riley = m.selectedID
        m.setMe(riley)
        act { m.removePilot(riley) }
        #expect(m.meID != riley)
        undo.undo()
        #expect(m.meID == riley)
    }

    @Test func undoingStartOverBringsBackTheStampsAndBeatsTheResetInAMerge() {
        let m = model()
        let id = m.selectedID
        act { m.toggleStamp(.airport, "KJYO") }
        act { m.setFlyIn(3) }
        let before = m.logbook
        undo.removeAllActions()
        act { m.resetPilot(id) }
        let reset = m.logbook
        #expect(undo.undoActionName == "Clear Name and Stamps")
        #expect(m.selected.airportCount == 0)
        undo.undo()
        #expect(m.selected.has(.airport, "KJYO"))
        #expect(m.selected.flyIn.value == 3)
        #expect(m.logbook.merged(with: reset) == m.logbook, "a device that saw the reset takes the undo")
        #expect(m.logbook.merged(with: before).pilots[0].has(.airport, "KJYO"))
    }

    /// A stamp another device moved to another day since, or a count it raised, stays as it is.
    @Test func undoLeavesWhatWasChangedAgainSince() throws {
        let m = model()
        let day = try #require(CalendarDay(rawValue: "2026-09-05"))
        let theirs = try #require(CalendarDay(rawValue: "2026-10-12"))
        act { m.setSeminar(1) }
        act { m.setStampDay(.airport, "KHEF", day) }
        var synced = m.logbook
        synced.pilots[0].setStamp(.airport, "KHEF", stamped: true, day: theirs, at: clock.read())
        synced.pilots[0].setSeminar(4, at: clock.read())
        #expect(m.adoptRemote(synced))
        undo.undo()
        undo.undo()
        #expect(m.logbook == synced)
    }

    @Test func pickingTheSameDayAgainChangesNothing() {
        let m = model()
        act { m.toggleStamp(.airport, "KHEF") }
        undo.removeAllActions()
        let before = m.logbook
        act { m.setStampDay(.airport, "KHEF", m.selected.day(.airport, "KHEF")!) }
        #expect(m.logbook == before)
        #expect(undo.undoActionName.isEmpty)
    }

    /// Undo takes back what the scan did and leaves what sync brought to the same pilot since.
    @Test(arguments: [ScanMode.merge, .overwrite])
    func undoingAScanKeepsStampsThatArrivedSince(_ mode: ScanMode) throws {
        let m = model()
        let id = m.selectedID
        act { m.toggleStamp(.airport, "KJYO") }
        undo.removeAllActions()
        act { m.addScan([(.airport("KRIC"), nil)], to: id, mode: mode, scannedDates: false) }
        #expect(m.selected.has(.airport, "KRIC"))
        #expect(m.selected.has(.airport, "KJYO") == (mode == .merge))
        var synced = m.logbook
        synced.pilots[0].setStamp(.airport, "KROA", stamped: true, at: clock.read())
        #expect(m.adoptRemote(synced))
        undo.undo()
        #expect(m.selected.has(.airport, "KJYO") && m.selected.has(.airport, "KROA"))
        #expect(!m.selected.has(.airport, "KRIC"))
        #expect(m.logbook.merged(with: synced) == m.logbook, "a device that saw the scan takes the undo")
        undo.redo()
        #expect(m.selected.has(.airport, "KRIC") && m.selected.has(.airport, "KROA"))
        #expect(m.selected.has(.airport, "KJYO") == (mode == .merge))
    }

    @Test func anImportEndsTheUndosBeforeIt() throws {
        let m = model()
        act { m.toggleStamp(.airport, "KJYO") }
        m.applyImport(try m.prepareImport(data: try m.exportData()).plan)
        #expect(!undo.canUndo)
        #expect(m.selected.has(.airport, "KJYO"))
    }

    @Test func undoingACounterRestoresIt() {
        let m = model()
        act { m.setSeminar(1) }
        act { m.setSeminar(2) }
        #expect(undo.undoActionName == "Change Safety Seminars")
        undo.undo()
        #expect(m.selected.seminar.value == 1)
        undo.redo()
        #expect(m.selected.seminar.value == 2)
    }

    @Test func undoIsSavedLikeAnyChange() {
        let store = FileStore(url: scratch.folder().appending(path: "logbook.json"))
        let defaults = scratch.defaults()
        let m = AppModel(store: store, defaults: defaults, clock: clock.read)
        m.undoManager = undo
        act { m.toggleStamp(.airport, "KJYO") }
        undo.undo()
        #expect(AppModel(store: store, defaults: defaults).selected.has(.airport, "KJYO") == false)
    }

    @Test func withoutAnUndoManagerChangesStillWork() {
        let m = model()
        m.undoManager = nil
        act { m.toggleStamp(.airport, "KJYO") }
        #expect(m.selected.has(.airport, "KJYO"))
        #expect(undo.undoActionName.isEmpty)
    }
}

/// Reads a second later each time, so changes made in a test never share a timestamp.
final class TickingClock: @unchecked Sendable {
    private var next = Date(timeIntervalSince1970: 1_800_000_000)
    func read() -> Date {
        defer { next.addTimeInterval(1) }
        return next
    }
}
