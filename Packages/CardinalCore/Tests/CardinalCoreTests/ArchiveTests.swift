// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import XCTest

@testable import CardinalCore

final class ArchiveTests: XCTestCase {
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

    func testRoundTrip() throws {
        let archive = Archive(logbook: sample(), exportedAt: at(100))
        let data = try ArchiveCodec.encode(archive)
        XCTAssertEqual(try ArchiveCodec.decode(data), archive)
    }

    func testVersionOneFileStillReadsWithoutItsRemovedPilot() throws {
        let a = try ArchiveCodec.decode(try fixtureData("archive-v1"))
        XCTAssertEqual(a.version, Archive.currentVersion)
        XCTAssertEqual(a.logbook.pilots.map(\.name), ["Riley"], "Pat was marked removed")
        let p = a.logbook.pilots[0]
        XCTAssertTrue(p.has(.airport, "KHEF"))
        XCTAssertFalse(p.has(.airport, "KRIC"))
        XCTAssertEqual(p.day(.airport, "KHEF")?.rawValue, "2026-11-10")
        XCTAssertEqual(p.seminar.value, 1)
    }

    func testVersionTwoFileReads() throws {
        let a = try ArchiveCodec.decode(try fixtureData("archive-v2"))
        XCTAssertEqual(a.version, 2)
        XCTAssertEqual(a.logbook.pilots.map(\.name), ["Riley"])
    }

    func testEncodedArchiveIsVersionTwoWithNoRemovedOnPilots() throws {
        let data = try ArchiveCodec.encode(Archive(logbook: sample(), exportedAt: at(100)))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(json["version"] as? Int, 2)
        let pilots = try XCTUnwrap((json["logbook"] as? [String: Any])?["pilots"] as? [[String: Any]])
        XCTAssertEqual(pilots.count, 2)
        for p in pilots { XCTAssertNil(p["removed"]) }
    }

    func testRejectsNonArchives() {
        XCTAssertThrowsError(try ArchiveCodec.decode(Data("hello".utf8))) {
            XCTAssertEqual($0 as? ArchiveError, .notAnArchive)
        }
        XCTAssertThrowsError(try ArchiveCodec.decode(Data(#"{"format":"other","version":1}"#.utf8))) {
            XCTAssertEqual($0 as? ArchiveError, .notAnArchive)
        }
    }

    func testRejectsNewerVersion() {
        XCTAssertThrowsError(try ArchiveCodec.decode(Data(#"{"format":"cardinal-backup","version":99}"#.utf8))) {
            XCTAssertEqual($0 as? ArchiveError, .newerVersion(99))
        }
    }

    func testRejectsDamagedFile() throws {
        var text = String(decoding: try fixtureData("archive-v1"), as: UTF8.self)
        text = text.replacingOccurrences(of: "\"KHEF\": {", with: "\"KZZZ\": {")
        XCTAssertThrowsError(try ArchiveCodec.decode(Data(text.utf8)))
        let truncated = Data(text.utf8.prefix(200))
        XCTAssertThrowsError(try ArchiveCodec.decode(truncated))
    }

    func testRejectsBadDate() throws {
        let text = String(decoding: try fixtureData("archive-v1"), as: UTF8.self)
            .replacingOccurrences(of: "2026-11-10\"", with: "2026-13-45\"")
        XCTAssertThrowsError(try ArchiveCodec.decode(Data(text.utf8)))
    }

    func testCSV() {
        let csv = CSVExport.stamps(sample())
        let lines = csv.split(separator: "\n").map(String.init)
        XCTAssertEqual(lines.first, "pilot,kind,id,name,date")
        XCTAssertTrue(lines.contains("\"Riley, \"\"Ace\"\"\",airport,KHEF,Manassas Regional,2026-11-10"))
        XCTAssertFalse(csv.contains("KRIC"), "removed stamps are not exported")
        XCTAssertTrue(lines.contains { $0.hasPrefix("'=cmd,airport,KORF") }, "formula prefix is neutralised")
        XCTAssertTrue(lines.contains("\"Riley, \"\"Ace\"\"\",seminar,,Safety seminar,x2"))
    }
}
