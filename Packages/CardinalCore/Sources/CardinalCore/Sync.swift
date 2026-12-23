// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation

/// One CloudKit record's worth of the logbook: a pilot, or the settings.
public enum SyncRecord: Hashable, Codable, Sendable {
    case pilot(String)
    case settings

    static let pilotPrefix = "pilot."

    /// The CloudKit record name.
    public var name: String {
        switch self {
        case .pilot(let id): SyncRecord.pilotPrefix + id
        case .settings: "settings"
        }
    }

    public init?(name: String) {
        if name == "settings" {
            self = .settings
            return
        }
        guard name.hasPrefix(SyncRecord.pilotPrefix), name.count > SyncRecord.pilotPrefix.count else { return nil }
        self = .pilot(String(name.dropFirst(SyncRecord.pilotPrefix.count)))
    }
}

public enum SyncError: Error, Equatable, Sendable {
    /// The payload is not a record of this kind, or is not a valid logbook once applied.
    case invalidPayload(String)
}

extension Logbook {
    private static func syncEncoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = .sortedKeys
        return e
    }

    private static func syncDecoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    /// Deterministic compact JSON per record. Equal data gives equal bytes.
    public func syncPayloads() -> [SyncRecord: Data] {
        let e = Logbook.syncEncoder()
        var out: [SyncRecord: Data] = [.settings: (try? e.encode(settings)) ?? Data()]
        for p in pilots { out[.pilot(p.id)] = (try? e.encode(p)) ?? Data() }
        return out
    }

    /// The settings in a payload. Cardinal 1.0 drops the airspace switches and the cruising
    /// altitudes it doesn't know when it sends the settings on, so a payload without them says
    /// nothing about them, and `local`'s stand. An altitude left blank is missing too; the switches
    /// are always written, so they tell the two apart.
    static func settings(from payload: Data, keeping local: PlanOptions) throws -> Settings {
        var settings = try syncDecoder().decode(Settings.self, from: payload)
        if !hasAirspaceOptions(payload) { settings.plan.takeAirspaceOptions(from: local) }
        return settings
    }

    /// Settings to send without the options Cardinal 1.0 doesn't know, so they say nothing about them.
    static func withoutAirspaceOptions(_ payload: Data) -> Data {
        guard var settings = (try? JSONSerialization.jsonObject(with: payload)) as? [String: Any],
            var plan = settings["plan"] as? [String: Any]
        else { return payload }
        for key in ["avoidRestricted", "avoidMOAs", "eastAltitudeFeet", "westAltitudeFeet"] { plan[key] = nil }
        settings["plan"] = plan
        return (try? JSONSerialization.data(withJSONObject: settings, options: .sortedKeys)) ?? payload
    }

    /// Whether these settings have the airspace switches and cruising altitudes. Cardinal 1.0's don't.
    static func hasAirspaceOptions(_ payload: Data) -> Bool {
        struct Known: Decodable {
            struct Plan: Decodable { let avoidRestricted: Bool? }
            let plan: Plan
        }
        return (try? syncDecoder().decode(Known.self, from: payload))?.plan.avoidRestricted != nil
    }

    /// A record from the server. A pilot merges into the local pilot, or joins in `createdAt`
    /// order. Settings merge with the local settings. On a throw the logbook is unchanged.
    public mutating func applyRemote(_ record: SyncRecord, payload: Data, catalog: Catalog = .standard) throws {
        var next = self
        do {
            switch record {
            case .settings:
                next.settings = next.settings.merged(
                    with: try Logbook.settings(from: payload, keeping: next.settings.plan))
            case .pilot(let id):
                let remote = try Logbook.syncDecoder().decode(Pilot.self, from: payload)
                guard remote.id == id else { throw SyncError.invalidPayload("record and pilot id differ") }
                if let i = next.pilots.firstIndex(where: { $0.id == id }) {
                    next.pilots[i] = next.pilots[i].merged(with: remote)
                } else {
                    let at =
                        next.pilots.firstIndex { ($0.createdAt, $0.id) > (remote.createdAt, remote.id) }
                        ?? next.pilots.count
                    next.pilots.insert(remote, at: at)
                }
            }
            try ArchiveCodec.validate(next, catalog: catalog)
        } catch let e as SyncError {
            throw e
        } catch {
            throw SyncError.invalidPayload(String(describing: error))
        }
        self = next
    }

    /// The server deleted the record. Deletion wins: the pilot goes, whatever was edited here.
    /// The only pilot stays, since two devices that each removed the other's last pilot would
    /// otherwise lose both. The settings are never removed.
    public mutating func applyRemoteDeletion(_ record: SyncRecord) {
        if case .pilot(let id) = record, pilots.contains(where: { $0.id != id }) {
            pilots.removeAll { $0.id == id }
        }
    }
}

/// What to send: records whose payload differs from the shadow, and shadow records that no
/// longer exist locally.
public struct SyncPlan: Equatable, Sendable {
    public var saves: Set<SyncRecord>
    public var deletes: Set<SyncRecord>

    public init(saves: Set<SyncRecord> = [], deletes: Set<SyncRecord> = []) {
        self.saves = saves
        self.deletes = deletes
    }

    public var isEmpty: Bool { saves.isEmpty && deletes.isEmpty }
}

/// `shadow` holds the last payload known to be on the server for each record.
public func syncPlan(payloads: [SyncRecord: Data], shadow: [SyncRecord: Data]) -> SyncPlan {
    SyncPlan(
        saves: Set(payloads.filter { shadow[$0.key] != $0.value }.keys),
        deletes: Set(shadow.keys.filter { payloads[$0] == nil }))
}

/// One device's logbook and its shadow, with the rule for each thing the server can tell it.
/// The CloudKit glue only turns engine events into these calls and sends `plan`.
public struct SyncReplica: Equatable, Sendable {
    public var logbook: Logbook
    public var shadow: [SyncRecord: Data]

    public init(logbook: Logbook, shadow: [SyncRecord: Data] = [:]) {
        self.logbook = logbook
        self.shadow = shadow
        takeOptionsAnOlderVersionDropped()
        offerOptionsAnOlderVersionDropped()
    }

    /// Cardinal 1.0 kept iCloud's settings on this device without the options it doesn't know. An
    /// edit always moves `updatedAt`, so settings as old as iCloud's that lack its options never had
    /// them, and take them now instead of clearing them on every device.
    private mutating func takeOptionsAnOlderVersionDropped() {
        guard logbook.settings.plan.hasStartingAirspaceOptions, let payload = shadow[.settings],
            let theirs = try? Logbook.settings(from: payload, keeping: logbook.settings.plan),
            theirs.updatedAt == logbook.settings.updatedAt
        else { return }
        logbook.settings.plan.takeAirspaceOptions(from: theirs.plan)
    }

    /// iCloud's settings came from Cardinal 1.0 without the options set here. They are offered again
    /// once, when this device starts to sync, for a device that has been updated since.
    private mutating func offerOptionsAnOlderVersionDropped() {
        guard !logbook.settings.plan.hasStartingAirspaceOptions, let theirs = shadow[.settings],
            !Logbook.hasAirspaceOptions(theirs)
        else { return }
        shadow[.settings] = nil
    }

    /// Takes the options from iCloud's settings when nobody has set them here and iCloud's copy never
    /// had them before. The settings here can be newer for another reason, such as a new airspeed,
    /// and sending them whole would clear the options on every device.
    private mutating func takeOptionsNewToThisDevice(from payload: Data) {
        guard logbook.settings.plan.hasStartingAirspaceOptions, Logbook.hasAirspaceOptions(payload),
            shadow[.settings].map(Logbook.hasAirspaceOptions) != true,
            let theirs = try? Logbook.settings(from: payload, keeping: logbook.settings.plan)
        else { return }
        logbook.settings.plan.takeAirspaceOptions(from: theirs.plan)
    }

    /// Everything still to send. Make the engine's pending list equal to this after each change.
    public var plan: SyncPlan {
        var plan = syncPlan(payloads: payloads, shadow: shadow)
        if plan.saves.contains(.settings), sharesSettings { plan.saves.remove(.settings) }
        return plan
    }

    /// Whether iCloud's settings say all that these do, though Cardinal 1.0 wrote them without the
    /// options it doesn't know. Sending those again would have the two devices answer each other
    /// without end.
    private var sharesSettings: Bool {
        guard let theirs = shadow[.settings] else { return false }
        return (try? Logbook.settings(from: theirs, keeping: logbook.settings.plan)) == logbook.settings
    }

    /// The records this device offers iCloud. A fresh install's untouched starting pilot stays on
    /// the device until someone edits it, so joining an account doesn't add an empty "Me" to it.
    /// One iCloud already has syncs as usual, so leaving it out can never delete it.
    ///
    /// While iCloud's settings come from Cardinal 1.0, options nobody has set here are left out of
    /// them: this device may have been updated last, and another may have set them.
    public var payloads: [SyncRecord: Data] {
        var out = logbook.syncPayloads().filter { record, _ in
            guard case .pilot(let id) = record else { return true }
            return shadow[record] != nil || logbook.pilots.first { $0.id == id }?.isUntouched != true
        }
        if logbook.settings.plan.hasStartingAirspaceOptions, let theirs = shadow[.settings],
            !Logbook.hasAirspaceOptions(theirs)
        {
            out[.settings] = out[.settings].map(Logbook.withoutAirspaceOptions)
        }
        return out
    }

    /// Pilots arrived from iCloud, so an untouched starting pilot it never had is not needed.
    private mutating func dropStandIns() {
        let shadow = shadow
        let standIn = { (p: Pilot) in p.isUntouched && shadow[.pilot(p.id)] == nil }
        guard logbook.pilots.contains(where: { !standIn($0) }) else { return }
        logbook.pilots.removeAll(where: standIn)
    }

    /// A fetched modification. Ignored while the record waits to be deleted: local deletion wins.
    /// Throws when the payload cannot be applied; the record is then left alone.
    public mutating func fetched(_ record: SyncRecord, payload: Data) throws {
        guard !plan.deletes.contains(record) else { return }
        try logbook.applyRemote(record, payload: payload)
        if record == .settings { takeOptionsNewToThisDevice(from: payload) }
        shadow[record] = payload
        dropStandIns()
    }

    /// A fetched deletion. The pilot goes and the shadow forgets it. The only pilot stays and is
    /// offered to iCloud again.
    public mutating func fetchedDeletion(_ record: SyncRecord) {
        logbook.applyRemoteDeletion(record)
        shadow[record] = nil
    }

    /// A save failed with `serverRecordChanged`. Take the server's version in; if this device still
    /// differs, the next plan sends it again. A pilot deleted here meanwhile stays deleted.
    public mutating func saveConflict(_ record: SyncRecord, serverPayload: Data) throws {
        if case .pilot(let id) = record, !logbook.pilots.contains(where: { $0.id == id }) {
            shadow[record] = serverPayload
            return
        }
        try logbook.applyRemote(record, payload: serverPayload)
        if record == .settings { takeOptionsNewToThisDevice(from: serverPayload) }
        shadow[record] = serverPayload
        dropStandIns()
    }

    /// A save failed with `unknownItem`: the server deleted it while it was edited here. Deletion wins.
    public mutating func saveFoundDeleted(_ record: SyncRecord) { fetchedDeletion(record) }

    /// A save succeeded with the payload that was sent. Edits made since stay in the plan.
    public mutating func saved(_ record: SyncRecord, payload: Data) { shadow[record] = payload }

    /// The server lost the zone and every record in it, without anyone deleting the data. Nothing
    /// here is removed, and every record is sent again.
    public mutating func zoneWasLost() { shadow = [:] }

    /// A delete succeeded, or the server already had no such record.
    public mutating func deleted(_ record: SyncRecord) { shadow[record] = nil }
}

/// The trip options Cardinal 1.0 doesn't know.
extension PlanOptions {
    var hasStartingAirspaceOptions: Bool {
        var start = self
        start.takeAirspaceOptions(from: PlanOptions())
        return start == self
    }

    mutating func takeAirspaceOptions(from other: PlanOptions) {
        avoidRestricted = other.avoidRestricted
        avoidMOAs = other.avoidMOAs
        eastAltitudeFeet = other.eastAltitudeFeet
        westAltitudeFeet = other.westAltitudeFeet
    }
}
