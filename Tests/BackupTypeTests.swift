// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Testing
import UniformTypeIdentifiers

@testable import Cardinal

/// How other apps see a backup file. Messengers send a file with its MIME type and name the copy
/// they receive from it, so a backup must keep its .cardinal name through the round trip.
struct BackupTypeTests {
    @Test func aBackupSentWithItsMIMETypeArrivesAsACardinalFile() throws {
        let mime = try #require(UTType.cardinalBackup.preferredMIMEType)
        #expect(mime != UTType.json.preferredMIMEType)
        let received = try #require(UTType(mimeType: mime))
        #expect(received == .cardinalBackup)
        #expect(received.preferredFilenameExtension == "cardinal")
    }
}
