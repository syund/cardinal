// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import CloudKit
import Foundation
import Observation

/// Keeps the logbook in the user's private iCloud database through `CKSyncEngine`. Every decision
/// is a `SyncReplica` call in CardinalCore; this class turns engine events into those calls and
/// the plan back into pending changes.
@Observable
@MainActor
final class LogbookSync: CKSyncEngineDelegate {
    enum Status: Equatable {
        case syncing
        case synced(Date)
        case failed(String)
    }

    private(set) var status = Status.syncing

    /// What survives a relaunch, next to `logbook.json`.
    private struct Saved: Codable {
        var engineState: CKSyncEngine.State.Serialization?
        var shadow: [String: Data] = [:]
        var systemFields: [String: Data] = [:]
    }

    static let containerID = "iCloud.io.yund.cardinal"
    private static let payloadKey = "payload"

    @ObservationIgnored private let database = CKContainer(identifier: LogbookSync.containerID).privateCloudDatabase
    @ObservationIgnored private let zoneID = CKRecordZone.ID(zoneName: "Logbook")
    @ObservationIgnored private let stateURL: URL
    @ObservationIgnored private var saved: Saved
    @ObservationIgnored private var replica: SyncReplica
    @ObservationIgnored private var engine: CKSyncEngine!
    /// Called with the merged logbook after every event, and returns whether the device has it
    /// saved. While it doesn't, the sync state isn't written either, so a relaunch fetches and
    /// merges the same changes again.
    @ObservationIgnored private let adopt: (Logbook) -> Bool
    /// Called when the user deleted Cardinal's iCloud data.
    @ObservationIgnored private let dataWasDeleted: () -> Void
    /// Called when iCloud signed out or another Apple Account signed in. This sync is then done.
    @ObservationIgnored private let accountChanged: () -> Void
    @ObservationIgnored private var failure: String?
    /// Set by `stop()`. The engine may still deliver an event it had started; it must not write
    /// the sync state that turning sync off deletes.
    @ObservationIgnored private var stopped = false

    init(
        logbook: Logbook, stateURL: URL, adopt: @escaping (Logbook) -> Bool, dataWasDeleted: @escaping () -> Void,
        accountChanged: @escaping () -> Void
    ) {
        self.stateURL = stateURL
        self.adopt = adopt
        self.dataWasDeleted = dataWasDeleted
        self.accountChanged = accountChanged
        let loaded =
            (try? Data(contentsOf: stateURL)).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
        saved = loaded
        replica = SyncReplica(logbook: logbook, shadow: Self.shadow(loaded.shadow))
        // The replica may have taken in what the file lacks.
        if replica.logbook != logbook { writeState() }
        start()
    }

    static func deleteSavedState(at url: URL) { try? FileManager.default.removeItem(at: url) }

    /// The logbook changed on this device.
    func localChanged(_ logbook: Logbook) {
        replica.logbook = logbook
        reconcile()
    }

    /// Cancels what the engine is sending or fetching. Call before letting go of this object; the
    /// engine's later events are dropped with it.
    func stop() {
        stopped = true
        let engine = engine
        Task { await engine?.cancelOperations() }
    }

    // MARK: Engine

    private func start() {
        let config = CKSyncEngine.Configuration(
            database: database, stateSerialization: saved.engineState,
            delegate: self)
        engine = CKSyncEngine(config)
        // Only a first sync makes the zone. Making it at every launch would bring back one the user
        // deleted in iCloud settings, and with it everything they deleted.
        if saved.engineState == nil {
            engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: zoneID))])
        }
        reconcile()
    }

    /// Starts from nothing on the server side. The local logbook is sent again.
    private func restart() {
        saved = Saved()
        replica.shadow = [:]
        writeState()
        start()
    }

    /// Makes the engine's pending list equal to the plan.
    private func reconcile() {
        let plan = replica.plan
        var want = Set<CKSyncEngine.PendingRecordZoneChange>()
        for r in plan.saves { want.insert(.saveRecord(recordID(r))) }
        for r in plan.deletes { want.insert(.deleteRecord(recordID(r))) }
        let have = Set(engine.state.pendingRecordZoneChanges)
        engine.state.remove(pendingRecordZoneChanges: Array(have.subtracting(want)))
        engine.state.add(pendingRecordZoneChanges: Array(want.subtracting(have)))
    }

    private func commit() {
        writeState()
        reconcile()
    }

    /// Writes what the engine and the replica know, after the logbook itself is saved.
    private func writeState() {
        guard adopt(replica.logbook) else { return }
        saved.shadow = Dictionary(uniqueKeysWithValues: replica.shadow.map { ($0.key.name, $0.value) })
        do {
            try FileManager.default.createDirectory(
                at: stateURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(saved).write(to: stateURL, options: .atomic)
        } catch {
            status = .failed(String(localized: "Couldn't save what was synced. \(error.localizedDescription)"))
        }
    }

    private static func shadow(_ named: [String: Data]) -> [SyncRecord: Data] {
        Dictionary(
            named.compactMap { name, data in SyncRecord(name: name).map { ($0, data) } },
            uniquingKeysWith: { a, _ in a })
    }

    // MARK: Records

    private func recordID(_ r: SyncRecord) -> CKRecord.ID { CKRecord.ID(recordName: r.name, zoneID: zoneID) }

    private func record(_ r: SyncRecord, payload: Data) -> CKRecord {
        let record =
            saved.systemFields[r.name].flatMap(Self.decodeSystemFields)
            ?? CKRecord(recordType: r == .settings ? "Settings" : "Pilot", recordID: recordID(r))
        record[Self.payloadKey] = payload
        return record
    }

    private func remember(_ record: CKRecord) {
        saved.systemFields[record.recordID.recordName] = Self.encodeSystemFields(record)
    }

    private static func encodeSystemFields(_ record: CKRecord) -> Data {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: coder)
        coder.finishEncoding()
        return coder.encodedData
    }

    private static func decodeSystemFields(_ data: Data) -> CKRecord? {
        guard let coder = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        coder.requiresSecureCoding = true
        return CKRecord(coder: coder)
    }

    // MARK: CKSyncEngineDelegate

    func nextRecordZoneChangeBatch(
        _ context: CKSyncEngine.SendChangesContext,
        syncEngine: CKSyncEngine
    ) async -> CKSyncEngine.RecordZoneChangeBatch? {
        guard !stopped, syncEngine === engine else { return nil }
        let payloads = replica.payloads
        var records: [CKRecord.ID: CKRecord] = [:]
        var stale: [CKSyncEngine.PendingRecordZoneChange] = []
        let pending = syncEngine.state.pendingRecordZoneChanges.filter { context.options.scope.contains($0) }
        for change in pending {
            guard case .saveRecord(let id) = change else { continue }
            if let r = SyncRecord(name: id.recordName), let payload = payloads[r] {
                records[id] = record(r, payload: payload)
            } else {
                stale.append(change)
            }
        }
        syncEngine.state.remove(pendingRecordZoneChanges: stale)
        let toSend = pending.filter { !stale.contains($0) }
        let byID = records
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: toSend) { byID[$0] }
    }

    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        guard !stopped, syncEngine === engine else { return }
        switch event {
        case .stateUpdate(let e):
            saved.engineState = e.stateSerialization
            writeState()
        case .accountChange(let e):
            switch e.changeType {
            // The logbook stays on the device and goes to no other account unless the user turns
            // sync on again.
            case .signOut, .switchAccounts: accountChanged()
            case .signIn: reconcile()
            @unknown default: break
            }
        case .fetchedDatabaseChanges(let e):
            for d in e.deletions where d.zoneID == zoneID {
                switch d.reason {
                case .deleted, .purged: dataWasDeleted()
                case .encryptedDataReset: restart()
                @unknown default: break
                }
            }
        case .fetchedRecordZoneChanges(let e):
            fetched(e)
        case .didFetchRecordZoneChanges(let e):
            if let error = e.error { failure = SaveFailure(error).message }
        case .sentRecordZoneChanges(let e):
            sent(e)
        case .willFetchChanges, .willSendChanges:
            failure = nil
            status = .syncing
        case .didFetchChanges, .didSendChanges:
            status = failure.map(Status.failed) ?? .synced(Date())
        default:
            break
        }
    }

    private func fetched(_ e: CKSyncEngine.Event.FetchedRecordZoneChanges) {
        for m in e.modifications {
            guard let r = SyncRecord(name: m.record.recordID.recordName) else { continue }
            remember(m.record)
            guard let payload = m.record[Self.payloadKey] as? Data else { continue }
            do { try replica.fetched(r, payload: payload) } catch { failure = SaveFailure.mergeFailed }
        }
        for d in e.deletions {
            guard let r = SyncRecord(name: d.recordID.recordName) else { continue }
            replica.fetchedDeletion(r)
            saved.systemFields[r.name] = nil
        }
        commit()
    }

    private func sent(_ e: CKSyncEngine.Event.SentRecordZoneChanges) {
        var retry = true
        var zoneLost = false
        var zoneDeletedByUser = false
        for record in e.savedRecords {
            guard let r = SyncRecord(name: record.recordID.recordName),
                let payload = record[Self.payloadKey] as? Data
            else { continue }
            remember(record)
            replica.saved(r, payload: payload)
        }
        for id in e.deletedRecordIDs {
            guard let r = SyncRecord(name: id.recordName) else { continue }
            replica.deleted(r)
            saved.systemFields[r.name] = nil
        }
        for f in e.failedRecordSaves {
            guard let r = SyncRecord(name: f.record.recordID.recordName) else { continue }
            switch SaveFailure(f.error) {
            case .conflict:
                guard let server = f.error.serverRecord, let payload = server[Self.payloadKey] as? Data else {
                    continue
                }
                remember(server)
                do { try replica.saveConflict(r, serverPayload: payload) } catch {
                    failure = SaveFailure.mergeFailed
                    retry = false
                }
            case .deletedOnServer:
                replica.saveFoundDeleted(r)
                saved.systemFields[r.name] = nil
            case .zoneLost:
                zoneLost = true
            case .zoneDeletedByUser:
                zoneDeletedByUser = true
            case .engineRetries:
                failure = SaveFailure.engineRetries.message
            case .stop(let message):
                failure = message
                retry = false
            }
        }
        for (id, error) in e.failedRecordDeletes {
            guard let r = SyncRecord(name: id.recordName) else { continue }
            if error.code == .unknownItem {
                replica.deleted(r)
                saved.systemFields[r.name] = nil
            }
        }
        if zoneDeletedByUser {
            dataWasDeleted()
            return
        }
        if zoneLost {
            // The zone is gone, and every record with it. Make it again and send everything as new:
            // saved system fields would ask to update records that no longer exist.
            engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: zoneID))])
            saved.systemFields = [:]
            replica.zoneWasLost()
        }
        if retry {
            commit()
        } else {
            writeState()  // Nothing is re-queued, so a failing record cannot loop. The next edit retries.
        }
    }
}

/// What to do about a record iCloud didn't save.
enum SaveFailure: Equatable {
    /// Another device changed the record first. Merge its copy and send the result.
    case conflict
    /// The record is gone from iCloud.
    case deletedOnServer
    /// The zone is gone, and every record with it. Make it again and send everything.
    case zoneLost
    /// The user deleted Cardinal's data in iCloud settings. Stop syncing.
    case zoneDeletedByUser
    /// A passing problem, such as no network. CKSyncEngine sends the record again by itself.
    case engineRetries
    /// Show this in Settings and stop sending until the next edit, so a failing record can't loop.
    case stop(String)

    /// What Settings says while the problem lasts. Nil for one that Cardinal settles by itself.
    var message: String? {
        switch self {
        case .conflict, .deletedOnServer, .zoneLost, .zoneDeletedByUser: nil
        case .engineRetries: String(localized: "Couldn't reach iCloud. Cardinal will try again.")
        case .stop(let message): message
        }
    }

    static let mergeFailed = String(
        localized: "Couldn't merge a change from iCloud. Update Cardinal on your other devices.")

    init(_ error: CKError) {
        switch error.code {
        case .serverRecordChanged: self = .conflict
        case .unknownItem: self = .deletedOnServer
        case .zoneNotFound: self = .zoneLost
        case .userDeletedZone: self = .zoneDeletedByUser
        case .networkFailure, .networkUnavailable, .zoneBusy, .serviceUnavailable, .notAuthenticated,
            .operationCancelled:
            self = .engineRetries
        case .quotaExceeded: self = .stop(String(localized: "Your iCloud storage is full."))
        default:
            self = .stop(
                String(localized: "iCloud refused a change (error \(error.errorCode)). Your next change tries again."))
        }
    }
}
