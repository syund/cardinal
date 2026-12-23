// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    /// A backup: JSON in a file ending .cardinal. Declared in project.yml.
    static let cardinalBackup = UTType(exportedAs: "io.yund.cardinal.backup", conformingTo: .json)
    /// What Import accepts. Backups made before the type existed, and some sent through a
    /// messenger, end in .json.
    static let importable: [UTType] = [.cardinalBackup, .json]
}

/// A file for `.fileExporter` (Save to Files): a backup or a CSV of stamps.
struct ExportFile: FileDocument {
    static var readableContentTypes: [UTType] { [.cardinalBackup, .commaSeparatedText] }
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// A backup handed to the share sheet as a named .cardinal file. It is encoded when the share
/// sheet asks for it, not each time the button is drawn.
struct BackupFile: Transferable {
    let archive: Archive
    let name: String

    /// Holds only the file being sent. Each send clears out the one before it.
    private static var outbox: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("Outbox", isDirectory: true)
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .cardinalBackup) { file in
            try? FileManager.default.removeItem(at: outbox)
            try FileManager.default.createDirectory(at: outbox, withIntermediateDirectories: true)
            let url = outbox.appendingPathComponent(file.name).appendingPathExtension(for: .cardinalBackup)
            try ArchiveCodec.encode(file.archive).write(to: url)
            return SentTransferredFile(url)
        }
    }
}

/// A checked backup waiting on the person's choices in the import sheet.
struct PendingImport: Identifiable {
    let id = UUID()
    let exportedAt: Date
    let plan: ImportPlan
}

enum ImportFailure: LocalizedError {
    case unreadable
    case archive(ArchiveError)

    var errorDescription: String? {
        switch self {
        case .unreadable: String(localized: "Couldn't read that file.")
        case .archive(.notAnArchive): String(localized: "That isn't a Cardinal backup.")
        case .archive(.newerVersion):
            String(localized: "This backup came from a newer version of Cardinal. Update Cardinal to open it.")
        case .archive(.unsupportedVersion(let v)): String(localized: "Cardinal can't open backup format \(v).")
        case .archive(.invalid(let why)): String(localized: "The backup looks damaged (\(why)). Nothing was changed.")
        }
    }
}

extension AppModel {
    /// The whole logbook, or just these pilots, as a backup.
    func backup(pilots ids: Set<String>? = nil) -> Archive {
        Archive(
            logbook: ids.map { logbook.including(pilots: $0) } ?? logbook, exportedAt: now,
            appVersion: Bundle.main.shortVersion)
    }

    func exportData() throws -> Data { try ArchiveCodec.encode(backup()) }

    func exportCSV() -> String { CSVExport.stamps(logbook, catalog: catalog) }

    var exportFilename: String { "Cardinal-\(today.rawValue)" }

    /// The backup of just these pilots.
    func exportData(pilots ids: Set<String>) throws -> Data { try ArchiveCodec.encode(backup(pilots: ids)) }

    /// A lone pilot's name is in the file name, so the file says whose it is.
    func exportFilename(pilots ids: Set<String>) -> String {
        guard ids.count == 1, let name = pilots.first(where: { ids.contains($0.id) })?.name else {
            return exportFilename
        }
        let safe = name.split { !$0.isLetter && !$0.isNumber }.joined(separator: "-")
        return safe.isEmpty ? exportFilename : "Cardinal-\(safe)-\(today.rawValue)"
    }

    /// Reads a file and, if it checks out, opens the import sheet. Otherwise queues an error.
    func startImport(from url: URL) {
        do { pendingImport = try prepareImport(from: url) } catch { importFailure = error.localizedDescription }
    }

    /// Reads and validates a file. The logbook is not touched.
    func prepareImport(from url: URL) throws -> PendingImport {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try? Data(contentsOf: url)
        Self.clearInbox(after: url)
        guard let data else { throw ImportFailure.unreadable }
        return try prepareImport(data: data)
    }

    /// iOS copies a file opened in Cardinal from another app into Documents/Inbox and leaves it
    /// there. Once it has been read, the whole folder goes, with any copies left from before.
    private static func clearInbox(after url: URL) {
        let inbox = URL.documentsDirectory.appending(path: "Inbox", directoryHint: .isDirectory)
            .resolvingSymlinksInPath()
        guard url.resolvingSymlinksInPath().path.hasPrefix(inbox.path + "/") else { return }
        try? FileManager.default.removeItem(at: inbox)
    }

    func prepareImport(data: Data) throws -> PendingImport {
        do {
            let archive = try ArchiveCodec.decode(data, catalog: catalog, appVersion: Bundle.main.shortVersion)
            return PendingImport(
                exportedAt: archive.exportedAt,
                plan: ImportPlan(current: logbook, incoming: archive.logbook, me: meID))
        } catch let e as ArchiveError { throw ImportFailure.archive(e) }
    }
}
