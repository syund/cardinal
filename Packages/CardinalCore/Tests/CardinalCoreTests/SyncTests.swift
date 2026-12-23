// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation
import Testing

@testable import CardinalCore

struct SyncTests {
    func riley() -> Pilot {
        var p = Pilot(id: "p1", name: "Riley", at: t0)
        p.setStamp(.airport, "KHEF", stamped: true, day: CalendarDay(rawValue: "2026-11-01"), at: at(10))
        return p
    }

    func dana() -> Pilot { Pilot(id: "p2", name: "Dana", at: at(5)) }

    func book(_ pilots: Pilot...) -> Logbook { Logbook(pilots: pilots) }

    func payload(_ b: Logbook, _ r: SyncRecord) throws -> Data { try #require(b.syncPayloads()[r]) }

    // MARK: records and payloads

    @Test func recordNamesRoundTrip() {
        #expect(SyncRecord.pilot("p1").name == "pilot.p1")
        #expect(SyncRecord.settings.name == "settings")
        #expect(SyncRecord(name: "pilot.p1") == .pilot("p1"))
        #expect(SyncRecord(name: "settings") == .settings)
        #expect(SyncRecord(name: "pilot.") == nil)
        #expect(SyncRecord(name: "other") == nil)
    }

    @Test func payloadsAreOnePerPilotPlusSettings() {
        let b = book(riley(), dana())
        #expect(Set(b.syncPayloads().keys) == [.pilot("p1"), .pilot("p2"), .settings])
    }

    @Test func equalDataGivesEqualBytes() {
        #expect(book(riley(), dana()).syncPayloads() == book(riley(), dana()).syncPayloads())
    }

    @Test func anEditChangesOnlyThatPilotsPayload() {
        let a = book(riley(), dana())
        var b = a
        b.pilots[0].setStamp(.airport, "KRIC", stamped: true, at: at(20))
        let (pa, pb) = (a.syncPayloads(), b.syncPayloads())
        #expect(pa[.pilot("p1")] != pb[.pilot("p1")])
        #expect(pa[.pilot("p2")] == pb[.pilot("p2")])
        #expect(pa[.settings] == pb[.settings])
    }

    // MARK: applying records

    @Test func remotePilotIsInsertedInCreatedAtOrder() throws {
        var local = book(riley(), Pilot(id: "p9", name: "Zed", at: at(100)))
        try local.applyRemote(.pilot("p2"), payload: payload(book(dana()), .pilot("p2")))
        #expect(local.pilots.map(\.id) == ["p1", "p2", "p9"])
    }

    @Test func remotePilotMergesIntoTheLocalOne() throws {
        var local = book(riley())
        local.pilots[0].setStamp(.airport, "KRIC", stamped: true, at: at(20))
        var remote = book(riley())
        remote.pilots[0].setStamp(.airport, "KORF", stamped: true, at: at(25))
        try local.applyRemote(.pilot("p1"), payload: payload(remote, .pilot("p1")))
        #expect(local.pilots[0].has(.airport, "KRIC"))
        #expect(local.pilots[0].has(.airport, "KORF"))
        #expect(local.pilots[0].has(.airport, "KHEF"))
    }

    @Test func remoteSettingsMergeByTimestamp() throws {
        var local = book(riley())
        local.settings = Settings(home: "KHEF", updatedAt: at(10))
        var remote = book(riley())
        remote.settings = Settings(home: "KORF", updatedAt: at(20))
        try local.applyRemote(.settings, payload: payload(remote, .settings))
        #expect(local.settings.home == "KORF")
        remote.settings = Settings(home: "KRIC", updatedAt: at(5))
        try local.applyRemote(.settings, payload: payload(remote, .settings))
        #expect(local.settings.home == "KORF")
    }

    @Test func undecodablePayloadThrowsAndChangesNothing() {
        var local = book(riley())
        let before = local
        expectInvalidPayload { try local.applyRemote(.pilot("p2"), payload: Data("nope".utf8)) }
        expectInvalidPayload { try local.applyRemote(.settings, payload: Data("{}".utf8)) }
        #expect(local == before)
    }

    @Test func payloadForAnotherPilotIsRejected() throws {
        var local = book(riley())
        expectInvalidPayload { try local.applyRemote(.pilot("p7"), payload: payload(book(dana()), .pilot("p2"))) }
        #expect(local.pilots.count == 1)
    }

    @Test func payloadWithAnUnknownAirportIsRejected() throws {
        var remote = book(dana())
        remote.pilots[0].setStamp(.airport, "NOWHERE", stamped: true, at: at(9))
        var local = book(riley())
        expectInvalidPayload { try local.applyRemote(.pilot("p2"), payload: payload(remote, .pilot("p2"))) }
        #expect(local.pilots.count == 1)
    }

    @Test func aRemotePilotJoinsALargeRoster() throws {
        var local = Logbook(pilots: (0..<40).map { Pilot(id: "q\($0)", name: "P\($0)", at: at(Double($0))) })
        try local.applyRemote(.pilot("p2"), payload: payload(book(dana()), .pilot("p2")))
        #expect(local.pilots.count == 41)
    }

    @Test func remoteDeletionRemovesThePilotWhateverWasEditedHere() {
        var local = book(riley(), dana())
        local.pilots[1].setStamp(.airport, "KRIC", stamped: true, at: at(500))
        local.applyRemoteDeletion(.pilot("p2"))
        #expect(local.pilots.map(\.id) == ["p1"])
    }

    @Test func remoteDeletionOfSettingsKeepsThem() {
        var local = book(riley())
        local.settings = Settings(home: "KORF", updatedAt: at(10))
        local.applyRemoteDeletion(.settings)
        #expect(local.settings.home == "KORF")
    }

    // MARK: plan

    @Test func nothingToSendWhenShadowMatches() {
        let b = book(riley(), dana())
        #expect(syncPlan(payloads: b.syncPayloads(), shadow: b.syncPayloads()).isEmpty)
    }

    @Test func everythingIsSavedOnFirstSync() {
        let b = book(riley(), dana())
        #expect(
            syncPlan(payloads: b.syncPayloads(), shadow: [:])
                == SyncPlan(saves: [.pilot("p1"), .pilot("p2"), .settings]))
    }

    @Test func onlyChangedRecordsAreSaved() {
        let shadow = book(riley(), dana()).syncPayloads()
        var b = book(riley(), dana())
        b.pilots[0].rename("Riley J", at: at(30))
        #expect(syncPlan(payloads: b.syncPayloads(), shadow: shadow) == SyncPlan(saves: [.pilot("p1")]))
    }

    @Test func aPilotMissingLocallyIsDeleted() {
        let shadow = book(riley(), dana()).syncPayloads()
        #expect(syncPlan(payloads: book(riley()).syncPayloads(), shadow: shadow) == SyncPlan(deletes: [.pilot("p2")]))
    }

    // MARK: the rules the glue follows

    func synced(_ b: Logbook) -> SyncReplica { SyncReplica(logbook: b, shadow: b.syncPayloads()) }

    @Test func localChangeMakesThePlan() {
        var r = synced(book(riley(), dana()))
        #expect(r.plan.isEmpty)
        r.logbook.pilots[0].setSeminar(1, at: at(40))
        r.logbook.pilots.remove(at: 1)
        #expect(r.plan == SyncPlan(saves: [.pilot("p1")], deletes: [.pilot("p2")]))
        r.logbook.pilots[0].setSeminar(0, at: at(41))
        #expect(r.plan.saves == [.pilot("p1")], "a newer stamp is still a change")
    }

    @Test func fetchedModificationIsAppliedAndShadowed() throws {
        var r = synced(book(riley()))
        var remote = book(riley(), dana())
        remote.pilots[0].setSeminar(2, at: at(50))
        for rec in [SyncRecord.pilot("p1"), .pilot("p2")] { try r.fetched(rec, payload: payload(remote, rec)) }
        #expect(r.logbook.pilots.map(\.id) == ["p1", "p2"])
        #expect(r.logbook.pilots[0].seminar.value == 2)
        #expect(r.plan.isEmpty, "what came from the server is not sent back")
    }

    @Test func fetchedModificationOfAPendingDeleteIsIgnored() throws {
        var r = synced(book(riley(), dana()))
        r.logbook.pilots.remove(at: 1)
        var remote = book(riley(), dana())
        remote.pilots[1].setSeminar(3, at: at(60))
        let shadowBefore = r.shadow
        try r.fetched(.pilot("p2"), payload: payload(remote, .pilot("p2")))
        #expect(r.logbook.pilots.map(\.id) == ["p1"])
        #expect(r.shadow == shadowBefore)
        #expect(r.plan == SyncPlan(deletes: [.pilot("p2")]))
    }

    @Test func fetchedBadPayloadIsIgnoredAndNotShadowed() {
        var r = synced(book(riley()))
        let before = r
        expectInvalidPayload { try r.fetched(.pilot("p2"), payload: Data("x".utf8)) }
        #expect(r == before)
    }

    @Test func fetchedDeletionRemovesThePilotAndItsShadow() {
        var r = synced(book(riley(), dana()))
        r.logbook.pilots[1].setSeminar(1, at: at(70))
        r.fetchedDeletion(.pilot("p2"))
        #expect(r.logbook.pilots.map(\.id) == ["p1"])
        #expect(r.shadow[.pilot("p2")] == nil)
        #expect(r.plan.isEmpty, "the edit made here is not sent")
    }

    @Test func conflictTakesTheServerVersionAndResendsWhatDiffers() throws {
        var r = synced(book(riley()))
        r.logbook.pilots[0].setStamp(.airport, "KRIC", stamped: true, at: at(20))
        var server = book(riley())
        server.pilots[0].setStamp(.airport, "KORF", stamped: true, at: at(25))
        let serverPayload = try payload(server, .pilot("p1"))
        try r.saveConflict(.pilot("p1"), serverPayload: serverPayload)
        #expect(r.shadow[.pilot("p1")] == serverPayload)
        #expect(r.logbook.pilots[0].has(.airport, "KRIC"))
        #expect(r.logbook.pilots[0].has(.airport, "KORF"))
        #expect(r.plan.saves == [.pilot("p1")], "the merged pilot differs from the server's")
    }

    @Test func conflictWhereTheServerHasEverythingSendsNothing() throws {
        var r = synced(book(riley()))
        var server = book(riley())
        server.pilots[0].setSeminar(4, at: at(80))
        r.logbook.pilots[0].setSeminar(1, at: at(20))
        try r.saveConflict(.pilot("p1"), serverPayload: payload(server, .pilot("p1")))
        #expect(r.logbook.pilots[0].seminar.value == 4)
        #expect(r.plan.isEmpty)
    }

    @Test func conflictOnAPilotDeletedHereKeepsItDeleted() throws {
        var r = synced(book(riley(), dana()))
        r.logbook.pilots.remove(at: 1)
        var server = book(riley(), dana())
        server.pilots[1].setSeminar(1, at: at(90))
        try r.saveConflict(.pilot("p2"), serverPayload: payload(server, .pilot("p2")))
        #expect(r.logbook.pilots.map(\.id) == ["p1"])
        #expect(r.plan == SyncPlan(deletes: [.pilot("p2")]))
    }

    @Test func aLostZoneKeepsEverythingAndSendsItAgain() {
        var r = synced(book(riley(), dana()))
        r.logbook.pilots[1].setSeminar(1, at: at(40))
        let before = r.logbook
        r.zoneWasLost()
        #expect(r.logbook == before, "nothing is removed")
        #expect(r.plan == SyncPlan(saves: [.pilot("p1"), .pilot("p2"), .settings]))
    }

    @Test func anotherAccountsPilotsJoinTheLogbookOnThisDevice() throws {
        // Turning sync on starts with no sync state and the device's logbook kept.
        var r = SyncReplica(logbook: book(riley()))
        let theirs = book(dana())
        try r.fetched(.pilot("p2"), payload: payload(theirs, .pilot("p2")))
        #expect(r.logbook.pilots.map(\.id) == ["p1", "p2"], "this device's pilot stays")
        #expect(r.plan == SyncPlan(saves: [.pilot("p1"), .settings]), "and is offered to the account")
    }

    @Test func unknownItemMeansDeletedOnTheServerAndDeletionWins() {
        var r = synced(book(riley(), dana()))
        r.logbook.pilots[1].setSeminar(1, at: at(40))
        r.saveFoundDeleted(.pilot("p2"))
        #expect(r.logbook.pilots.map(\.id) == ["p1"])
        #expect(r.plan.isEmpty)
    }

    @Test func deletedSettingsOnTheServerAreSentAgain() {
        var r = synced(book(riley()))
        r.fetchedDeletion(.settings)
        #expect(r.plan.saves == [.settings])
    }

    @Test func savedShadowsTheSentPayloadAndKeepsLaterEdits() throws {
        var r = SyncReplica(logbook: book(riley()))
        let sent = try payload(r.logbook, .pilot("p1"))
        r.logbook.pilots[0].setSeminar(1, at: at(40))
        r.saved(.pilot("p1"), payload: sent)
        #expect(r.shadow[.pilot("p1")] == sent)
        #expect(r.plan.saves == [.pilot("p1"), .settings])
    }

    @Test func deletedDropsTheShadow() {
        var r = synced(book(riley(), dana()))
        r.logbook.pilots.remove(at: 1)
        r.deleted(.pilot("p2"))
        #expect(r.plan.isEmpty)
    }

    /// Each of two devices removed the pilot the other kept. Taking both removals would leave
    /// neither device, nor iCloud, with anyone.
    @Test func theOnlyPilotStaysWhenICloudSaysTheyWereRemoved() {
        let told: [(inout SyncReplica) -> Void] = [
            { $0.fetchedDeletion(.pilot("p1")) }, { $0.saveFoundDeleted(.pilot("p1")) },
        ]
        for tell in told {
            var r = synced(book(riley()))
            tell(&r)
            #expect(r.logbook == book(riley()))
            #expect(r.plan == SyncPlan(saves: [.pilot("p1")]), "and is offered to iCloud again")
        }
    }

    @Test(arguments: [true, false])
    func twoDevicesThatRemovedDifferentPilotsKeepBoth(aFirst: Bool) throws {
        let s = Server()
        let a = Device(book(riley(), dana()))
        let b = Device(Logbook(pilots: []))
        try a.sync(s)
        try b.sync(s)
        a.replica.logbook.pilots.removeAll { $0.id == "p1" }
        b.replica.logbook.pilots.removeAll { $0.id == "p2" }
        for d in aFirst ? [a, b, a, b, a] : [b, a, b, a, b] { try d.sync(s) }
        #expect(!a.replica.logbook.pilots.isEmpty)
        #expect(a.replica.logbook == b.replica.logbook)
        #expect(a.replica.plan.isEmpty && b.replica.plan.isEmpty)
    }

    // MARK: a device on Cardinal 1.0

    /// The settings as Cardinal 1.0 sends them on: without the options it doesn't know.
    func asVersion1(_ payload: Data) throws -> Data {
        var settings = try #require(try JSONSerialization.jsonObject(with: payload) as? [String: Any])
        var plan = try #require(settings["plan"] as? [String: Any])
        for key in ["avoidRestricted", "avoidMOAs", "eastAltitudeFeet", "westAltitudeFeet"] { plan[key] = nil }
        settings["plan"] = plan
        return try JSONSerialization.data(withJSONObject: settings, options: .sortedKeys)
    }

    func bookWithTripOptions() -> Logbook {
        var b = book(riley())
        b.settings.plan.avoidMOAs = false
        b.settings.plan.eastAltitudeFeet = 5500
        b.settings.plan.westAltitudeFeet = 4500
        b.settings.updatedAt = at(20)
        return b
    }

    @Test func settingsAnOlderVersionSentOnAreNotAnswered() throws {
        let b = bookWithTripOptions()
        var r = synced(b)
        try r.fetched(.settings, payload: asVersion1(payload(b, .settings)))
        #expect(r.logbook == b, "the options it doesn't know stand")
        #expect(r.plan.isEmpty, "sending them again would go on without end")
    }

    @Test func anOlderVersionsEditKeepsTheOptionsItDoesNotKnow() throws {
        let b = bookWithTripOptions()
        var r = synced(b)
        var theirs = b
        theirs.settings.plan.tas = 140
        theirs.settings.updatedAt = at(30)
        try r.fetched(.settings, payload: asVersion1(payload(theirs, .settings)))
        #expect(r.logbook == theirs)
        #expect(r.plan.isEmpty)
        r.logbook.settings.plan.eastAltitudeFeet = nil
        r.logbook.settings.updatedAt = at(40)
        #expect(r.plan.saves == [.settings], "an edit here is still sent")
    }

    /// This device ran Cardinal 1.0 until now, which kept the other device's settings without their
    /// altitudes and switches.
    @Test func anUpdatedDeviceTakesTheOptionsTheOldVersionDropped() {
        let theirs = bookWithTripOptions()
        var mine = theirs
        mine.settings.plan = PlanOptions()
        let r = SyncReplica(logbook: mine, shadow: theirs.syncPayloads())
        #expect(r.logbook == theirs)
        #expect(r.plan.isEmpty)
    }

    @Test func altitudesClearedBeforeARelaunchStayCleared() {
        let theirs = bookWithTripOptions()
        var mine = theirs
        mine.settings.plan = PlanOptions()
        mine.settings.updatedAt = at(30)
        let r = SyncReplica(logbook: mine, shadow: theirs.syncPayloads())
        #expect(r.logbook == mine)
        #expect(r.plan.saves == [.settings])
    }

    @Test func anUpdatedDevicesEditSaysNothingAboutOptionsItNeverHad() throws {
        var other = synced(bookWithTripOptions())
        var mine = bookWithTripOptions()
        mine.settings.plan = PlanOptions()
        var shadow = mine.syncPayloads()
        shadow[.settings] = try asVersion1(payload(mine, .settings))
        var r = SyncReplica(logbook: mine, shadow: shadow)
        #expect(r.plan.isEmpty)
        r.logbook.settings.plan.tas = 140
        r.logbook.settings.updatedAt = at(30)
        #expect(r.plan.saves == [.settings])
        try other.fetched(.settings, payload: #require(r.payloads[.settings]))
        #expect(other.logbook.settings.plan.tas == 140)
        #expect(other.logbook.settings.plan.eastAltitudeFeet == 5500)
        #expect(other.logbook.settings.plan.avoidMOAs == false)

        r.logbook.settings.plan.eastAltitudeFeet = 7500
        r.logbook.settings.updatedAt = at(40)
        try other.fetched(.settings, payload: #require(r.payloads[.settings]))
        #expect(other.logbook.settings == r.logbook.settings, "options set here are sent")
    }

    /// The updated device changes its airspeed before it hears of the options the other one has set.
    @Test(arguments: [false, true])
    func anEditMadeBeforeTheOptionsArriveKeepsThem(asConflict: Bool) throws {
        var other = synced(bookWithTripOptions())
        var mine = bookWithTripOptions()
        mine.settings.plan = PlanOptions()
        mine.settings.updatedAt = at(10)
        var shadow = mine.syncPayloads()
        shadow[.settings] = try asVersion1(payload(mine, .settings))
        var r = SyncReplica(logbook: mine, shadow: shadow)
        r.logbook.settings.plan.tas = 140
        r.logbook.settings.updatedAt = at(30)
        let theirs = try #require(other.payloads[.settings])
        if asConflict {
            try r.saveConflict(.settings, serverPayload: theirs)
        } else {
            try r.fetched(.settings, payload: theirs)
        }
        #expect(r.logbook.settings.plan.tas == 140)
        #expect(r.logbook.settings.plan.eastAltitudeFeet == 5500)
        try other.fetched(.settings, payload: #require(r.payloads[.settings]))
        #expect(other.logbook.settings == r.logbook.settings)
        #expect(other.logbook.settings.plan.avoidMOAs == false)
    }

    /// One device set its options, version 1.0 on the other sent the settings back without them, and
    /// then the other was updated.
    @Test func optionsReachADeviceUpdatedAfterTheyWereSet() throws {
        let set = bookWithTripOptions()
        var shadow = set.syncPayloads()
        shadow[.settings] = try asVersion1(payload(set, .settings))
        var plain = set
        plain.settings.plan = PlanOptions()
        var first = SyncReplica(logbook: set, shadow: shadow)
        var second = SyncReplica(logbook: plain, shadow: shadow)
        #expect(first.plan.saves == [.settings])
        #expect(second.plan.isEmpty)
        let sent = try #require(first.payloads[.settings])
        first.saved(.settings, payload: sent)
        try second.fetched(.settings, payload: sent)
        #expect(second.logbook == first.logbook)
        #expect(first.plan.isEmpty && second.plan.isEmpty)
        #expect(SyncReplica(logbook: first.logbook, shadow: first.shadow).plan.isEmpty, "offered only once")
    }

    @Test func anAltitudeClearedOnAnotherDeviceIsClearedHere() throws {
        var r = synced(bookWithTripOptions())
        var theirs = bookWithTripOptions()
        theirs.settings.plan.eastAltitudeFeet = nil
        theirs.settings.updatedAt = at(30)
        try r.fetched(.settings, payload: payload(theirs, .settings))
        #expect(r.logbook.settings.plan.eastAltitudeFeet == nil)
    }

    // MARK: the starting pilot

    /// A fresh install starts with one untouched "Me".
    func fresh() -> Logbook { .firstRun(at: at(50)) }

    @Test func anUntouchedStartingPilotIsNotSent() {
        let r = SyncReplica(logbook: fresh())
        #expect(r.plan.saves == [.settings])
    }

    @Test func theStartingPilotIsSentOnceEdited() {
        var r = SyncReplica(logbook: fresh())
        r.logbook.pilots[0].setStamp(.airport, "KRIC", stamped: true, at: at(60))
        #expect(r.plan.saves == [.pilot(r.logbook.pilots[0].id), .settings])
    }

    @Test func aResetPilotIsNotUntouched() {
        var p = riley()
        p.reset(at: at(60))
        #expect(p.isUntouched == false)
        #expect(Logbook.firstRun(at: t0).pilots[0].isUntouched)
    }

    @Test func pilotsFromICloudReplaceTheUntouchedStartingPilot() throws {
        var r = SyncReplica(logbook: fresh())
        try r.fetched(.pilot("p1"), payload: payload(book(riley()), .pilot("p1")))
        #expect(r.logbook.pilots.map(\.id) == ["p1"])
        #expect(r.plan.deletes.isEmpty)
    }

    @Test func anEditedStartingPilotStaysWhenPilotsArrive() throws {
        var r = SyncReplica(logbook: fresh())
        r.logbook.pilots[0].rename("Sam", at: at(60))
        try r.fetched(.pilot("p1"), payload: payload(book(riley()), .pilot("p1")))
        #expect(Set(r.logbook.pilots.map(\.name)) == ["Sam", "Riley"])
    }

    /// An untouched pilot that iCloud already has syncs like any other, so it is never deleted.
    @Test func anUntouchedPilotAlreadyInICloudIsKept() throws {
        let b = fresh()
        var r = synced(b)
        try r.fetched(.pilot("p1"), payload: payload(book(riley()), .pilot("p1")))
        #expect(r.logbook.pilots.count == 2)
        #expect(r.plan.isEmpty)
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
                // Saving over a removed record fails once; the record can then be made anew.
                if s.gone.contains(r), tags[r] != nil {
                    replica.saveFoundDeleted(r)
                    tags[r] = nil
                } else if let have = s.records[r], have.tag != tags[r] {
                    try replica.saveConflict(r, serverPayload: have.payload)
                    tags[r] = have.tag
                } else {
                    s.tag += 1
                    s.gone.remove(r)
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
                    tags[r] = nil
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
        #expect(a.replica.logbook == b.replica.logbook, "both start from the same logbook")

        // Offline. A edits Riley and deletes Dana. B edits Dana and renames Riley.
        a.replica.logbook.pilots[0].setStamp(.airport, "KRIC", stamped: true, at: at(100))
        a.replica.logbook.pilots.remove(at: 1)
        b.replica.logbook.pilots[1].setStamp(.airport, "KORF", stamped: true, at: at(110))
        b.replica.logbook.pilots[0].rename("Riley J", at: at(120))

        let order = aFirst ? [a, b, a, b] : [b, a, b, a]
        for d in order { try d.sync(s) }
        return (a, b)
    }

    @Test(arguments: [true, false])
    func twoDevicesConvergeWithDeletionWinning(aFirst: Bool) throws {
        let (a, b) = try runTwoDevices(aFirst: aFirst)
        #expect(a.replica.logbook == b.replica.logbook)
        let pilots = a.replica.logbook.pilots
        #expect(pilots.map(\.id) == ["p1"], "the deleted pilot is gone")
        let riley = try #require(pilots.first)
        #expect(riley.name == "Riley J")
        #expect(riley.has(.airport, "KRIC"))
        #expect(riley.has(.airport, "KHEF"))
        #expect(a.replica.plan.isEmpty && b.replica.plan.isEmpty, "nothing left to send")
        #expect(a.replica.shadow == b.replica.shadow)
    }

    @Test func bothOrdersGiveTheSameLogbook() throws {
        let (a1, _) = try runTwoDevices(aFirst: true)
        let (a2, _) = try runTwoDevices(aFirst: false)
        #expect(a1.replica.logbook == a2.replica.logbook)
    }
}

/// Expects `body` to throw `SyncError.invalidPayload`, whatever its detail says.
private func expectInvalidPayload(sourceLocation: SourceLocation = #_sourceLocation, _ body: () throws -> Void) {
    let error = #expect(throws: SyncError.self, sourceLocation: sourceLocation, performing: body)
    guard case .invalidPayload? = error else {
        Issue.record("expected an invalid payload, got \(String(describing: error))", sourceLocation: sourceLocation)
        return
    }
}
