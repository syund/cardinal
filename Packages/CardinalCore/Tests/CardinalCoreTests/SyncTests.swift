// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import XCTest

@testable import CardinalCore

final class SyncTests: XCTestCase {
    func riley() -> Pilot {
        var p = Pilot(id: "p1", name: "Riley", at: t0)
        p.setStamp(.airport, "KHEF", stamped: true, day: CalendarDay(rawValue: "2026-11-01"), at: at(10))
        return p
    }

    func dana() -> Pilot { Pilot(id: "p2", name: "Dana", at: at(5)) }

    func book(_ pilots: Pilot...) -> Logbook { Logbook(pilots: pilots) }

    func payload(_ b: Logbook, _ r: SyncRecord) throws -> Data { try XCTUnwrap(b.syncPayloads()[r]) }

    // MARK: records and payloads

    func testRecordNamesRoundTrip() {
        XCTAssertEqual(SyncRecord.pilot("p1").name, "pilot.p1")
        XCTAssertEqual(SyncRecord.settings.name, "settings")
        XCTAssertEqual(SyncRecord(name: "pilot.p1"), .pilot("p1"))
        XCTAssertEqual(SyncRecord(name: "settings"), .settings)
        XCTAssertNil(SyncRecord(name: "pilot."))
        XCTAssertNil(SyncRecord(name: "other"))
    }

    func testPayloadsAreOnePerPilotPlusSettings() {
        let b = book(riley(), dana())
        XCTAssertEqual(Set(b.syncPayloads().keys), [.pilot("p1"), .pilot("p2"), .settings])
    }

    func testEqualDataGivesEqualBytes() {
        XCTAssertEqual(book(riley(), dana()).syncPayloads(), book(riley(), dana()).syncPayloads())
    }

    func testAnEditChangesOnlyThatPilotsPayload() {
        let a = book(riley(), dana())
        var b = a
        b.pilots[0].setStamp(.airport, "KRIC", stamped: true, at: at(20))
        let (pa, pb) = (a.syncPayloads(), b.syncPayloads())
        XCTAssertNotEqual(pa[.pilot("p1")], pb[.pilot("p1")])
        XCTAssertEqual(pa[.pilot("p2")], pb[.pilot("p2")])
        XCTAssertEqual(pa[.settings], pb[.settings])
    }

    // MARK: applying records

    func testRemotePilotIsInsertedInCreatedAtOrder() throws {
        var local = book(riley(), Pilot(id: "p9", name: "Zed", at: at(100)))
        try local.applyRemote(.pilot("p2"), payload: payload(book(dana()), .pilot("p2")))
        XCTAssertEqual(local.pilots.map(\.id), ["p1", "p2", "p9"])
    }

    func testRemotePilotMergesIntoTheLocalOne() throws {
        var local = book(riley())
        local.pilots[0].setStamp(.airport, "KRIC", stamped: true, at: at(20))
        var remote = book(riley())
        remote.pilots[0].setStamp(.airport, "KORF", stamped: true, at: at(25))
        try local.applyRemote(.pilot("p1"), payload: payload(remote, .pilot("p1")))
        XCTAssertTrue(local.pilots[0].has(.airport, "KRIC"))
        XCTAssertTrue(local.pilots[0].has(.airport, "KORF"))
        XCTAssertTrue(local.pilots[0].has(.airport, "KHEF"))
    }

    func testRemoteSettingsMergeByTimestamp() throws {
        var local = book(riley())
        local.settings = Settings(home: "KHEF", updatedAt: at(10))
        var remote = book(riley())
        remote.settings = Settings(home: "KORF", updatedAt: at(20))
        try local.applyRemote(.settings, payload: payload(remote, .settings))
        XCTAssertEqual(local.settings.home, "KORF")
        remote.settings = Settings(home: "KRIC", updatedAt: at(5))
        try local.applyRemote(.settings, payload: payload(remote, .settings))
        XCTAssertEqual(local.settings.home, "KORF")
    }

    func testUndecodablePayloadThrowsAndChangesNothing() {
        var local = book(riley())
        let before = local
        XCTAssertThrowsError(try local.applyRemote(.pilot("p2"), payload: Data("nope".utf8)))
        XCTAssertThrowsError(try local.applyRemote(.settings, payload: Data("{}".utf8)))
        XCTAssertEqual(local, before)
    }

    func testPayloadForAnotherPilotIsRejected() throws {
        var local = book(riley())
        XCTAssertThrowsError(try local.applyRemote(.pilot("p7"), payload: payload(book(dana()), .pilot("p2"))))
        XCTAssertEqual(local.pilots.count, 1)
    }

    func testPayloadWithAnUnknownAirportIsRejected() throws {
        var remote = book(dana())
        remote.pilots[0].setStamp(.airport, "NOWHERE", stamped: true, at: at(9))
        var local = book(riley())
        XCTAssertThrowsError(try local.applyRemote(.pilot("p2"), payload: payload(remote, .pilot("p2"))))
        XCTAssertEqual(local.pilots.count, 1)
    }

    func testAFullRosterRejectsAnotherPilot() throws {
        var local = Logbook(
            pilots: (0..<Logbook.maxPilots).map { Pilot(id: "q\($0)", name: "P\($0)", at: at(Double($0))) })
        XCTAssertThrowsError(try local.applyRemote(.pilot("p2"), payload: payload(book(dana()), .pilot("p2")))) {
            XCTAssertEqual($0 as? SyncError, .rosterFull)
        }
        XCTAssertEqual(local.pilots.count, Logbook.maxPilots)
    }

    func testRemoteDeletionRemovesThePilotWhateverWasEditedHere() {
        var local = book(riley(), dana())
        local.pilots[1].setStamp(.airport, "KRIC", stamped: true, at: at(500))
        local.applyRemoteDeletion(.pilot("p2"))
        XCTAssertEqual(local.pilots.map(\.id), ["p1"])
    }

    func testRemoteDeletionOfSettingsKeepsThem() {
        var local = book(riley())
        local.settings = Settings(home: "KORF", updatedAt: at(10))
        local.applyRemoteDeletion(.settings)
        XCTAssertEqual(local.settings.home, "KORF")
    }

    // MARK: plan

    func testNothingToSendWhenShadowMatches() {
        let b = book(riley(), dana())
        XCTAssertTrue(syncPlan(payloads: b.syncPayloads(), shadow: b.syncPayloads()).isEmpty)
    }

    func testEverythingIsSavedOnFirstSync() {
        let b = book(riley(), dana())
        XCTAssertEqual(
            syncPlan(payloads: b.syncPayloads(), shadow: [:]),
            SyncPlan(saves: [.pilot("p1"), .pilot("p2"), .settings]))
    }

    func testOnlyChangedRecordsAreSaved() {
        let shadow = book(riley(), dana()).syncPayloads()
        var b = book(riley(), dana())
        b.pilots[0].rename("Riley J", at: at(30))
        XCTAssertEqual(syncPlan(payloads: b.syncPayloads(), shadow: shadow), SyncPlan(saves: [.pilot("p1")]))
    }

    func testAPilotMissingLocallyIsDeleted() {
        let shadow = book(riley(), dana()).syncPayloads()
        XCTAssertEqual(
            syncPlan(payloads: book(riley()).syncPayloads(), shadow: shadow),
            SyncPlan(deletes: [.pilot("p2")]))
    }

    // MARK: the rules the glue follows

    func synced(_ b: Logbook) -> SyncReplica { SyncReplica(logbook: b, shadow: b.syncPayloads()) }

    func testLocalChangeMakesThePlan() {
        var r = synced(book(riley(), dana()))
        XCTAssertTrue(r.plan.isEmpty)
        r.logbook.pilots[0].setSeminar(1, at: at(40))
        r.logbook.pilots.remove(at: 1)
        XCTAssertEqual(r.plan, SyncPlan(saves: [.pilot("p1")], deletes: [.pilot("p2")]))
        r.logbook.pilots[0].setSeminar(0, at: at(41))
        XCTAssertEqual(r.plan.saves, [.pilot("p1")], "a newer stamp is still a change")
    }

    func testFetchedModificationIsAppliedAndShadowed() throws {
        var r = synced(book(riley()))
        var remote = book(riley(), dana())
        remote.pilots[0].setSeminar(2, at: at(50))
        for rec in [SyncRecord.pilot("p1"), .pilot("p2")] { try r.fetched(rec, payload: payload(remote, rec)) }
        XCTAssertEqual(r.logbook.pilots.map(\.id), ["p1", "p2"])
        XCTAssertEqual(r.logbook.pilots[0].seminar.value, 2)
        XCTAssertTrue(r.plan.isEmpty, "what came from the server is not sent back")
    }

    func testFetchedModificationOfAPendingDeleteIsIgnored() throws {
        var r = synced(book(riley(), dana()))
        r.logbook.pilots.remove(at: 1)
        var remote = book(riley(), dana())
        remote.pilots[1].setSeminar(3, at: at(60))
        let shadowBefore = r.shadow
        try r.fetched(.pilot("p2"), payload: payload(remote, .pilot("p2")))
        XCTAssertEqual(r.logbook.pilots.map(\.id), ["p1"])
        XCTAssertEqual(r.shadow, shadowBefore)
        XCTAssertEqual(r.plan, SyncPlan(deletes: [.pilot("p2")]))
    }

    func testFetchedBadPayloadIsIgnoredAndNotShadowed() {
        var r = synced(book(riley()))
        let before = r
        XCTAssertThrowsError(try r.fetched(.pilot("p2"), payload: Data("x".utf8)))
        XCTAssertEqual(r, before)
    }

    func testFetchedDeletionRemovesThePilotAndItsShadow() {
        var r = synced(book(riley(), dana()))
        r.logbook.pilots[1].setSeminar(1, at: at(70))
        r.fetchedDeletion(.pilot("p2"))
        XCTAssertEqual(r.logbook.pilots.map(\.id), ["p1"])
        XCTAssertNil(r.shadow[.pilot("p2")])
        XCTAssertTrue(r.plan.isEmpty, "the edit made here is not sent")
    }

    func testConflictTakesTheServerVersionAndResendsWhatDiffers() throws {
        var r = synced(book(riley()))
        r.logbook.pilots[0].setStamp(.airport, "KRIC", stamped: true, at: at(20))
        var server = book(riley())
        server.pilots[0].setStamp(.airport, "KORF", stamped: true, at: at(25))
        let serverPayload = try payload(server, .pilot("p1"))
        try r.saveConflict(.pilot("p1"), serverPayload: serverPayload)
        XCTAssertEqual(r.shadow[.pilot("p1")], serverPayload)
        XCTAssertTrue(r.logbook.pilots[0].has(.airport, "KRIC"))
        XCTAssertTrue(r.logbook.pilots[0].has(.airport, "KORF"))
        XCTAssertEqual(r.plan.saves, [.pilot("p1")], "the merged pilot differs from the server's")
    }

    func testConflictWhereTheServerHasEverythingSendsNothing() throws {
        var r = synced(book(riley()))
        var server = book(riley())
        server.pilots[0].setSeminar(4, at: at(80))
        r.logbook.pilots[0].setSeminar(1, at: at(20))
        try r.saveConflict(.pilot("p1"), serverPayload: payload(server, .pilot("p1")))
        XCTAssertEqual(r.logbook.pilots[0].seminar.value, 4)
        XCTAssertTrue(r.plan.isEmpty)
    }

    func testConflictOnAPilotDeletedHereKeepsItDeleted() throws {
        var r = synced(book(riley(), dana()))
        r.logbook.pilots.remove(at: 1)
        var server = book(riley(), dana())
        server.pilots[1].setSeminar(1, at: at(90))
        try r.saveConflict(.pilot("p2"), serverPayload: payload(server, .pilot("p2")))
        XCTAssertEqual(r.logbook.pilots.map(\.id), ["p1"])
        XCTAssertEqual(r.plan, SyncPlan(deletes: [.pilot("p2")]))
    }

    func testALostZoneKeepsEverythingAndSendsItAgain() {
        var r = synced(book(riley(), dana()))
        r.logbook.pilots[1].setSeminar(1, at: at(40))
        let before = r.logbook
        r.zoneWasLost()
        XCTAssertEqual(r.logbook, before, "nothing is removed")
        XCTAssertEqual(r.plan, SyncPlan(saves: [.pilot("p1"), .pilot("p2"), .settings]))
    }

    func testAnotherAccountsPilotsJoinTheLogbookOnThisDevice() throws {
        // Turning sync on starts with no sync state and the device's logbook kept.
        var r = SyncReplica(logbook: book(riley()))
        let theirs = book(dana())
        try r.fetched(.pilot("p2"), payload: payload(theirs, .pilot("p2")))
        XCTAssertEqual(r.logbook.pilots.map(\.id), ["p1", "p2"], "this device's pilot stays")
        XCTAssertEqual(r.plan, SyncPlan(saves: [.pilot("p1"), .settings]), "and is offered to the account")
    }

    func testUnknownItemMeansDeletedOnTheServerAndDeletionWins() {
        var r = synced(book(riley(), dana()))
        r.logbook.pilots[1].setSeminar(1, at: at(40))
        r.saveFoundDeleted(.pilot("p2"))
        XCTAssertEqual(r.logbook.pilots.map(\.id), ["p1"])
        XCTAssertTrue(r.plan.isEmpty)
    }

    func testDeletedSettingsOnTheServerAreSentAgain() {
        var r = synced(book(riley()))
        r.fetchedDeletion(.settings)
        XCTAssertEqual(r.plan.saves, [.settings])
    }

    func testSavedShadowsTheSentPayloadAndKeepsLaterEdits() throws {
        var r = SyncReplica(logbook: book(riley()))
        let sent = try payload(r.logbook, .pilot("p1"))
        r.logbook.pilots[0].setSeminar(1, at: at(40))
        r.saved(.pilot("p1"), payload: sent)
        XCTAssertEqual(r.shadow[.pilot("p1")], sent)
        XCTAssertEqual(r.plan.saves, [.pilot("p1"), .settings])
    }

    func testDeletedDropsTheShadow() {
        var r = synced(book(riley(), dana()))
        r.logbook.pilots.remove(at: 1)
        r.deleted(.pilot("p2"))
        XCTAssertTrue(r.plan.isEmpty)
    }

    // MARK: the starting pilot

    /// A fresh install starts with one untouched "Me".
    func fresh() -> Logbook { .firstRun(at: at(50)) }

    func testAnUntouchedStartingPilotIsNotSent() {
        let r = SyncReplica(logbook: fresh())
        XCTAssertEqual(r.plan.saves, [.settings])
    }

    func testTheStartingPilotIsSentOnceEdited() {
        var r = SyncReplica(logbook: fresh())
        r.logbook.pilots[0].setStamp(.airport, "KRIC", stamped: true, at: at(60))
        XCTAssertEqual(r.plan.saves, [.pilot(r.logbook.pilots[0].id), .settings])
    }

    func testAResetPilotIsNotUntouched() {
        var p = riley()
        p.reset(at: at(60))
        XCTAssertFalse(p.isUntouched)
        XCTAssertTrue(Logbook.firstRun(at: t0).pilots[0].isUntouched)
    }

    func testPilotsFromICloudReplaceTheUntouchedStartingPilot() throws {
        var r = SyncReplica(logbook: fresh())
        try r.fetched(.pilot("p1"), payload: payload(book(riley()), .pilot("p1")))
        XCTAssertEqual(r.logbook.pilots.map(\.id), ["p1"])
        XCTAssertTrue(r.plan.deletes.isEmpty)
    }

    func testAnEditedStartingPilotStaysWhenPilotsArrive() throws {
        var r = SyncReplica(logbook: fresh())
        r.logbook.pilots[0].rename("Sam", at: at(60))
        try r.fetched(.pilot("p1"), payload: payload(book(riley()), .pilot("p1")))
        XCTAssertEqual(Set(r.logbook.pilots.map(\.name)), ["Sam", "Riley"])
    }

    /// An untouched pilot that iCloud already has syncs like any other, so it is never deleted.
    func testAnUntouchedPilotAlreadyInICloudIsKept() throws {
        let b = fresh()
        var r = synced(b)
        try r.fetched(.pilot("p1"), payload: payload(book(riley()), .pilot("p1")))
        XCTAssertEqual(r.logbook.pilots.count, 2)
        XCTAssertTrue(r.plan.isEmpty)
    }

    // MARK: two devices

    /// A CloudKit stand-in: records with change tags, an event log, and a save that fails with
    /// serverRecordChanged or unknownItem the way the real one does.
    final class Server {
        enum Event {
            case changed(SyncRecord, Data)
            case deleted(SyncRecord)
        }
        var records: [SyncRecord: (payload: Data, tag: Int)] = [:]
        var gone: Set<SyncRecord> = []
        var events: [Event] = []
        var tag = 0
    }

    final class Device {
        var replica: SyncReplica
        var tags: [SyncRecord: Int] = [:]
        var cursor = 0
        init(_ b: Logbook) { replica = SyncReplica(logbook: b) }

        func push(_ s: Server) throws {
            let plan = replica.plan
            let payloads = replica.logbook.syncPayloads()
            for r in plan.saves.sorted(by: { $0.name < $1.name }) {
                let sent = payloads[r]!
                if s.gone.contains(r) {
                    replica.saveFoundDeleted(r)
                } else if let have = s.records[r], have.tag != tags[r] {
                    try replica.saveConflict(r, serverPayload: have.payload)
                    tags[r] = have.tag
                } else {
                    s.tag += 1
                    s.records[r] = (sent, s.tag)
                    s.events.append(.changed(r, sent))
                    tags[r] = s.tag
                    replica.saved(r, payload: sent)
                }
            }
            for r in plan.deletes.sorted(by: { $0.name < $1.name }) {
                s.records[r] = nil
                s.gone.insert(r)
                s.events.append(.deleted(r))
                replica.deleted(r)
            }
        }

        func pull(_ s: Server) throws {
            for e in s.events[cursor...] {
                switch e {
                case .changed(let r, let p):
                    try replica.fetched(r, payload: p)
                    tags[r] = s.records[r]?.tag
                case .deleted(let r):
                    replica.fetchedDeletion(r)
                }
            }
            cursor = s.events.count
        }

        func sync(_ s: Server) throws {
            try pull(s)
            try push(s)
            try pull(s)
        }
    }

    func runTwoDevices(aFirst: Bool) throws -> (Device, Device) {
        let s = Server()
        let start = book(riley(), dana())
        let a = Device(start)
        let b = Device(Logbook(pilots: []))
        try a.sync(s)
        try b.sync(s)
        XCTAssertEqual(a.replica.logbook, b.replica.logbook, "both start from the same logbook")

        // Offline. A edits Riley and deletes Dana. B edits Dana and renames Riley.
        a.replica.logbook.pilots[0].setStamp(.airport, "KRIC", stamped: true, at: at(100))
        a.replica.logbook.pilots.remove(at: 1)
        b.replica.logbook.pilots[1].setStamp(.airport, "KORF", stamped: true, at: at(110))
        b.replica.logbook.pilots[0].rename("Riley J", at: at(120))

        let order = aFirst ? [a, b, a, b] : [b, a, b, a]
        for d in order { try d.sync(s) }
        return (a, b)
    }

    func testTwoDevicesConvergeWithDeletionWinning() throws {
        for aFirst in [true, false] {
            let (a, b) = try runTwoDevices(aFirst: aFirst)
            XCTAssertEqual(a.replica.logbook, b.replica.logbook, "aFirst \(aFirst)")
            let pilots = a.replica.logbook.pilots
            XCTAssertEqual(pilots.map(\.id), ["p1"], "the deleted pilot is gone, aFirst \(aFirst)")
            XCTAssertEqual(pilots[0].name, "Riley J")
            XCTAssertTrue(pilots[0].has(.airport, "KRIC"))
            XCTAssertTrue(pilots[0].has(.airport, "KHEF"))
            XCTAssertTrue(a.replica.plan.isEmpty && b.replica.plan.isEmpty, "nothing left to send")
            XCTAssertEqual(a.replica.shadow, b.replica.shadow)
        }
    }

    func testBothOrdersGiveTheSameLogbook() throws {
        let (a1, _) = try runTwoDevices(aFirst: true)
        let (a2, _) = try runTwoDevices(aFirst: false)
        XCTAssertEqual(a1.replica.logbook, a2.replica.logbook)
    }
}
