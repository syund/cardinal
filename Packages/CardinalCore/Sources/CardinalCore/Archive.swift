// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation

/// The versioned file Cardinal writes for backup, export and its own storage.
public struct Archive: Codable, Equatable, Sendable {
    public static let format = "cardinal-backup"
    public static let currentVersion = 2

    public let format: String
    public let version: Int
    public let exportedAt: Date
    /// The version of Cardinal that wrote the file, such as "1.1.0". Files from before 1.1.0 lack it.
    public let appVersion: String?
    public let logbook: Logbook

    public init(logbook: Logbook, exportedAt: Date, appVersion: String? = nil) {
        self.format = Archive.format
        self.version = Archive.currentVersion
        self.exportedAt = exportedAt
        self.appVersion = appVersion
        self.logbook = logbook
    }
}

public enum ArchiveError: Error, Equatable, Sendable {
    case notAnArchive
    /// A newer version of Cardinal wrote the file, and this one can't open it.
    case newerVersion
    case unsupportedVersion(Int)
    case invalid(String)
}

public enum ArchiveCodec {
    static func makeEncoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }

    static func makeDecoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    public static func encode(_ archive: Archive) throws -> Data {
        try makeEncoder().encode(archive)
    }

    /// Read a backup. Nothing is returned unless the whole file checks out, so a damaged or
    /// foreign file can be rejected before anything changes. A file that doesn't check out and came
    /// from a newer version than `appVersion`, the one reading it, is not called damaged: it can
    /// name an airport, say, that only the newer version knows.
    public static func decode(
        _ data: Data, catalog: Catalog = .standard, appVersion: String? = nil
    ) throws -> Archive {
        struct Header: Decodable {
            let format: String
            let version: Int
            let appVersion: String?
        }
        guard let header = try? makeDecoder().decode(Header.self, from: data),
            header.format == Archive.format
        else { throw ArchiveError.notAnArchive }
        guard header.version <= Archive.currentVersion else { throw ArchiveError.newerVersion }
        guard header.version >= 1 else { throw ArchiveError.unsupportedVersion(header.version) }

        do {
            var archive = try makeDecoder().decode(Archive.self, from: data)
            if header.version == 1 { archive = try dropRemovedPilots(from: archive, data) }
            try validate(archive.logbook, catalog: catalog)
            return archive
        } catch {
            if let appVersion, let writer = header.appVersion,
                writer.compare(appVersion, options: .numeric) == .orderedDescending
            {
                throw ArchiveError.newerVersion
            }
            throw error as? ArchiveError ?? .invalid(String(describing: error))
        }
    }

    /// Version 1 kept a removed pilot with `removed: true`. Version 2 has no such pilots, so they
    /// are dropped here, and the result is a current archive.
    private static func dropRemovedPilots(from archive: Archive, _ data: Data) throws -> Archive {
        struct V1: Decodable {
            struct Book: Decodable {
                struct Flag: Decodable {
                    let id: String
                    let removed: Bool
                }
                let pilots: [Flag]
            }
            let logbook: Book
        }
        let gone = Set(try makeDecoder().decode(V1.self, from: data).logbook.pilots.filter(\.removed).map(\.id))
        var book = archive.logbook
        book.pilots.removeAll { gone.contains($0.id) }
        return Archive(logbook: book, exportedAt: archive.exportedAt)
    }

    static func validate(_ book: Logbook, catalog: Catalog) throws {
        let ids = book.pilots.map(\.id)
        guard Set(ids).count == ids.count else { throw ArchiveError.invalid("duplicate pilot ids") }
        for p in book.pilots {
            for k in p.airports.keys where catalog.airport(k) == nil {
                throw ArchiveError.invalid("unknown airport \(k)")
            }
            for k in p.museums.keys where catalog.museum(k) == nil { throw ArchiveError.invalid("unknown museum \(k)") }
            guard p.seminar.value >= 0, p.flyIn.value >= 0 else { throw ArchiveError.invalid("negative count") }
        }
        guard catalog.homeField(book.settings.home) != nil else { throw ArchiveError.invalid("unknown home field") }
    }
}

public enum CSVExport {
    /// One row per live stamp: pilot, kind, id, name, date. Opens in Numbers or Excel.
    public static func stamps(_ book: Logbook, catalog: Catalog = .standard) -> String {
        var rows = ["pilot,kind,id,name,date"]
        for p in book.pilots {
            for a in catalog.airports where p.has(.airport, a.id) {
                rows.append(row(p.name, "airport", a.id, a.name, p.day(.airport, a.id)))
            }
            for m in catalog.museums where p.has(.museum, m.id) {
                rows.append(row(p.name, "museum", m.id, m.name, p.day(.museum, m.id)))
            }
            if p.seminar.value > 0 {
                rows.append(row(p.name, "seminar", "", "Safety seminar", nil, count: p.seminar.value))
            }
            if p.flyIn.value > 0 { rows.append(row(p.name, "flyin", "", "Fly-in", nil, count: p.flyIn.value)) }
        }
        return rows.joined(separator: "\n") + "\n"
    }

    private static func row(
        _ pilot: String, _ kind: String, _ id: String, _ name: String,
        _ day: CalendarDay?, count: Int? = nil
    ) -> String {
        [pilot, kind, id, name, day?.rawValue ?? count.map { "x\($0)" } ?? ""].map(escape).joined(separator: ",")
    }

    /// Quote fields with commas, quotes or line breaks, looking at scalars since Swift reads CR LF
    /// as one character. A leading =, +, -, @, tab or line break is prefixed with an apostrophe so
    /// a spreadsheet never runs a pilot's name as a formula.
    static func escape(_ field: String) -> String {
        var f = field
        if let first = f.unicodeScalars.first, "=+-@\t\n\r".unicodeScalars.contains(first) { f = "'" + f }
        guard f.unicodeScalars.contains(where: { ",\"\n\r".unicodeScalars.contains($0) }) else { return f }
        return "\"" + f.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
