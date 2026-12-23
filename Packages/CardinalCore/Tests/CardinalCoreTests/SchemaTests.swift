// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation
import Testing

@testable import CardinalCore

/// Keeps `Schema/cardinal-backup.schema.json` and the Archive types in step. Other programs read
/// backups by the schema, so a field added on one side only must fail here.
/// The checker below covers the subset the schema uses: $ref, type, const, enum, pattern, minimum,
/// minLength, properties, required, additionalProperties and items.
struct SchemaTests {
    private static let schemaURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Schema/cardinal-backup.schema.json")

    private func schema() throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: Data(contentsOf: Self.schemaURL)) as? [String: Any])
    }

    /// An archive that uses every field: a stamp with a day, a tombstone, both counters, ground visits,
    /// and a pilot sitting out of the trip.
    private func full() -> Logbook {
        var a = Pilot(id: "p1", name: "Riley", at: t0)
        a.setStamp(.airport, "KHEF", stamped: true, day: CalendarDay(rawValue: "2026-11-10"), at: at(1))
        a.setStamp(.airport, "KRIC", stamped: false, at: at(2))
        a.setStamp(.museum, "udvar", stamped: true, day: CalendarDay(rawValue: "2026-11-11"), at: at(3))
        a.setSeminar(2, at: at(4))
        a.setFlyIn(1, at: at(5))
        var b = Logbook(pilots: [a])
        var plan = PlanOptions()
        plan.sittingOut = ["p1"]
        plan.avoidMOAs = false
        plan.eastAltitudeFeet = 5500
        plan.westAltitudeFeet = 6500
        b.settings = Settings(home: "KRIC", plan: plan, groundVisits: ["KFYJ": true], updatedAt: at(9))
        return b
    }

    @Test func encodedArchiveFollowsTheSchemaAndUsesEveryField() throws {
        let data = try ArchiveCodec.encode(Archive(logbook: full(), exportedAt: at(100), appVersion: "1.1.0"))
        var check = Checker(root: try schema())
        try check.validate(JSONSerialization.jsonObject(with: data), against: ["$ref": "#"], at: "$")
        #expect(check.errors == [])
        #expect(check.unused == [], "the schema declares fields the app never writes")
    }

    @Test func fixtureFollowsTheSchema() throws {
        var check = Checker(root: try schema())
        try check.validate(
            JSONSerialization.jsonObject(with: fixtureData("archive-v2")), against: ["$ref": "#"], at: "$")
        #expect(check.errors == [])
    }

    /// The app still reads version 1 backups.
    @Test func versionOneBackupReadsInTheApp() throws {
        let archive = try ArchiveCodec.decode(try fixtureData("backup-v1"))
        #expect(archive.logbook.pilots.map(\.name) == ["Riley", "Jordan"])
        #expect(archive.logbook.pilots[1].has(.museum, "udvar"))
    }

    @Test func checkerRejectsWhatTheSchemaForbids() throws {
        var book = try #require(
            JSONSerialization.jsonObject(
                with: ArchiveCodec.encode(Archive(logbook: full(), exportedAt: at(100)))) as? [String: Any])
        book["extra"] = 1
        var check = Checker(root: try schema())
        try check.validate(book, against: ["$ref": "#"], at: "$")
        #expect(check.errors.count == 1)
    }

    struct Checker {
        let root: [String: Any]
        var errors: [String] = []
        private var declared: [String: Set<String>] = [:]
        private var seen: [String: Set<String>] = [:]
        init(root: [String: Any]) { self.root = root }

        /// Property names a schema object declares but no instance used.
        var unused: [String] {
            declared.flatMap { node, keys in keys.subtracting(seen[node] ?? []).map { "\(node).\($0)" } }.sorted()
        }

        mutating func validate(_ v: Any, against node: [String: Any], at path: String, name: String = "#") throws {
            if let ref = node["$ref"] as? String {
                let target = ref == "#" ? root : try #require(resolve(ref))
                var merged = target
                for (k, x) in node where k != "$ref" { merged[k] = x }
                return try validate(v, against: merged, at: path, name: ref)
            }
            if let c = node["const"] {
                if !equal(c, v) { errors.append("\(path): expected \(c)") }
                return
            }
            if let e = node["enum"] as? [Any] {
                if !e.contains(where: { equal($0, v) }) { errors.append("\(path): not in enum") }
                return
            }
            switch node["type"] as? String {
            case "object":
                guard let o = v as? [String: Any] else { return errors.append("\(path): not an object") }
                let props = node["properties"] as? [String: Any] ?? [:]
                declared[name, default: []].formUnion(props.keys)
                for r in node["required"] as? [String] ?? [] where o[r] == nil {
                    errors.append("\(path): missing \(r)")
                }
                let extra = node["additionalProperties"]
                for (k, x) in o {
                    seen[name, default: []].insert(k)
                    if let p = props[k] as? [String: Any] {
                        try validate(x, against: p, at: "\(path).\(k)", name: "\(name).\(k)")
                    } else if let s = extra as? [String: Any] {
                        try validate(x, against: s, at: "\(path).\(k)", name: name + ".*")
                    } else {
                        errors.append("\(path): unexpected \(k)")
                    }
                }
            case "array":
                guard let a = v as? [Any] else { return errors.append("\(path): not an array") }
                for (i, x) in a.enumerated() {
                    try validate(
                        x, against: node["items"] as? [String: Any] ?? [:], at: "\(path)[\(i)]", name: name + "[]")
                }
            case "string":
                guard let s = v as? String else { return errors.append("\(path): not a string") }
                if let n = node["minLength"] as? Int, s.count < n { errors.append("\(path): too short") }
                if let p = node["pattern"] as? String, s.range(of: p, options: .regularExpression) == nil {
                    errors.append("\(path): \(s) does not match \(p)")
                }
            case "integer", "number":
                guard let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else {
                    return errors.append("\(path): not a number")
                }
                if node["type"] as? String == "integer", n.doubleValue != n.doubleValue.rounded() {
                    errors.append("\(path): not an integer")
                }
                if let m = node["minimum"] as? Double, n.doubleValue < m { errors.append("\(path): below minimum") }
            case "boolean":
                guard let n = v as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() else {
                    errors.append("\(path): not a boolean")
                    return
                }
            default: break
            }
        }

        private func resolve(_ ref: String) -> [String: Any]? {
            var node: Any = root
            for part in ref.dropFirst(2).split(separator: "/") { node = (node as? [String: Any])?[String(part)] as Any }
            return node as? [String: Any]
        }

        private func equal(_ a: Any, _ b: Any) -> Bool { (a as? NSObject)?.isEqual(b) ?? false }
    }
}
