// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import Foundation

/// The logbook lives in one JSON file in Application Support, written atomically. iOS includes
/// that folder in device backups, and the file is the same format as an exported backup.
struct FileStore {
    let url: URL

    /// `save` creates the folder, so nothing here can fail.
    static func standard() -> FileStore {
        FileStore(url: URL.applicationSupportDirectory.appending(components: "Cardinal", "logbook.json"))
    }

    enum Loaded {
        case empty
        case logbook(Logbook)
        /// The file is not a logbook. It was moved aside, not deleted.
        case damaged(movedTo: URL)
        /// The file is there but can't be read now, such as before the first unlock after a
        /// restart, or is damaged and can't be moved aside. It is left alone.
        case unreadable
    }

    func load() -> Loaded {
        let data: Data
        do { data = try Data(contentsOf: url) } catch let e as CocoaError where e.code == .fileReadNoSuchFile {
            return .empty
        } catch { return .unreadable }
        do {
            return .logbook(try ArchiveCodec.decode(data).logbook)
        } catch {
            let aside = url.deletingLastPathComponent()
                .appendingPathComponent("logbook-damaged-\(Int(Date().timeIntervalSince1970)).json")
            do { try FileManager.default.moveItem(at: url, to: aside) } catch { return .unreadable }
            return .damaged(movedTo: aside)
        }
    }

    func save(_ book: Logbook, at now: Date) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try ArchiveCodec.encode(
            Archive(logbook: book, exportedAt: now, appVersion: Bundle.main.shortVersion))
        try data.write(to: url, options: .atomic)
    }
}

extension Bundle {
    /// The app's version, such as "1.1.0".
    var shortVersion: String? { infoDictionary?["CFBundleShortVersionString"] as? String }
}
