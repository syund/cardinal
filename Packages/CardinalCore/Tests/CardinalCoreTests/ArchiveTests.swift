// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation
import Testing

@testable import CardinalCore

struct ArchiveTests {
    func sample() -> Logbook {
        var p = Pilot(id: "p1", name: "Riley, \"Ace\"", at: t0)
        p.setStamp(.airport, "KHEF", stamped: true, day: CalendarDay(rawValue: "2026-11-10"), at: at(1))
        p.setStamp(.airport, "KRIC", stamped: false, at: at(2))
        p.setStamp(.museum, "udvar", stamped: true, at: at(3))
        p.setSeminar(2, at: at(4))
        var d = Pilot(id: "p2", name: "=cmd", at: at(1))
        d.setStamp(.airport, "KORF", stamped: true, at: at(5))
        var b = Logbook(pilots: [p, d])
        b.settings = Settings(home: "KRIC", updatedAt: at(9))
        b.settings.plan.mode = .home
        b.settings.plan.museums = true
        return b
    }

    @Test func roundTrip() throws {
        let archive = Archive(logbook: sample(), exportedAt: at(100), appVersion: "1.1.0")
        let data = try ArchiveCodec.encode(archive)
        #expect(try ArchiveCodec.decode(data) == archive)
    }

    @Test func versionOneFileStillReadsWithoutItsRemovedPilot() throws {
        let a = try ArchiveCodec.decode(try fixtureData("archive-v1"))
        #expect(a.version == Archive.currentVersion)
        #expect(a.logbook.pilots.map(\.name) == ["Riley"], "Pat was marked removed")
        let p = a.logbook.pilots[0]
        #expect(p.has(.airport, "KHEF"))
        #expect(p.has(.airport, "KRIC") == false)
        #expect(p.day(.airport, "KHEF")?.rawValue == "2026-11-10")
        #expect(p.seminar.value == 1)
    }

    @Test func versionTwoFileReads() throws {
        let a = try ArchiveCodec.decode(try fixtureData("archive-v2"))
        #expect(a.version == 2)
        #expect(a.logbook.pilots.map(\.name) == ["Riley"])
    }

    @Test func encodedArchiveIsVersionTwoWithNoRemovedOnPilots() throws {
        let data = try ArchiveCodec.encode(Archive(logbook: sample(), exportedAt: at(100)))
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["version"] as? Int == 2)
        let pilots = try #require((json["logbook"] as? [String: Any])?["pilots"] as? [[String: Any]])
        #expect(pilots.count == 2)
        for p in pilots { #expect(p["removed"] == nil) }
    }

    @Test(arguments: ["hello", #"{"format":"other","version":1}"#])
    func rejectsNonArchives(_ text: String) {
        #expect(throws: ArchiveError.notAnArchive) { try ArchiveCodec.decode(Data(text.utf8)) }
    }

    @Test func rejectsNewerVersion() {
        #expect(throws: ArchiveError.newerVersion) {
            try ArchiveCodec.decode(Data(#"{"format":"cardinal-backup","version":99}"#.utf8))
        }
    }

    @Test func rejectsAnUnknownAirport() throws {
        let text = String(decoding: try fixtureData("archive-v1"), as: UTF8.self)
            .replacingOccurrences(of: "\"KHEF\": {", with: "\"KZZZ\": {")
        #expect(throws: ArchiveError.invalid("unknown airport KZZZ")) { try ArchiveCodec.decode(Data(text.utf8)) }
    }

    /// A backup that version 1.1.0 can't open, as another version wrote it.
    @Test(arguments: [("1.2.0", true), ("1.10.0", true), ("1.1.0", false), ("1.0.1", false), (nil, false)])
    func onlyABackupFromANewerVersionAsksForAnUpdate(writer: String?, asks: Bool) throws {
        var book = sample()
        book.settings.home = "KZZZ"
        let data = try ArchiveCodec.encode(Archive(logbook: book, exportedAt: at(100), appVersion: writer))
        #expect(throws: asks ? ArchiveError.newerVersion : .invalid("unknown home field")) {
            try ArchiveCodec.decode(data, appVersion: "1.1.0")
        }
    }

    @Test func aBackupFromANewerVersionOpensWhenItCan() throws {
        let archive = Archive(logbook: sample(), exportedAt: at(100), appVersion: "9.0.0")
        #expect(try ArchiveCodec.decode(ArchiveCodec.encode(archive), appVersion: "1.1.0") == archive)
    }

    @Test func rejectsATruncatedFile() throws {
        let truncated = try fixtureData("archive-v1").prefix(200)
        #expect(throws: ArchiveError.notAnArchive) { try ArchiveCodec.decode(truncated) }
    }

    @Test func rejectsABadDate() throws {
        let text = String(decoding: try fixtureData("archive-v1"), as: UTF8.self)
            .replacingOccurrences(of: "2026-11-10\"", with: "2026-13-45\"")
        let error = #expect(throws: ArchiveError.self) { try ArchiveCodec.decode(Data(text.utf8)) }
        guard case .invalid? = error else {
            Issue.record("expected an invalid archive, got \(String(describing: error))")
            return
        }
    }

    @Test func csv() {
        let csv = CSVExport.stamps(sample())
        let lines = csv.split(separator: "\n").map(String.init)
        #expect(lines.first == "pilot,kind,id,name,date")
        #expect(lines.contains("\"Riley, \"\"Ace\"\"\",airport,KHEF,Manassas Regional,2026-11-10"))
        #expect(csv.contains("KRIC") == false, "removed stamps are not exported")
        #expect(lines.contains { $0.hasPrefix("'=cmd,airport,KORF") }, "formula prefix is neutralised")
        #expect(lines.contains("\"Riley, \"\"Ace\"\"\",seminar,,Safety seminar,x2"))
    }

    @Test(arguments: [("Bob\r\n=1+1", "\"Bob\r\n=1+1\""), ("\t=1+1", "'\t=1+1"), ("\r\n=1", "\"'\r\n=1\"")])
    func csvNeverStartsARowOrAFormulaFromAName(_ name: String, _ field: String) {
        #expect(CSVExport.escape(name) == field)
    }
}
