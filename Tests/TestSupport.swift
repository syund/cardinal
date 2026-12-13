// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation

/// Settings storage and folders of a test's own, deleted when it goes away. A suite holds one,
/// so each test gets a fresh one. Tests never use the standard settings storage, which belongs
/// to the app they run in.
final class Scratch {
    private var suiteNames: [String] = []
    private var folders: [URL] = []

    /// Settings storage no other test sees.
    func defaults() -> UserDefaults {
        let name = "test-\(UUID().uuidString)"
        suiteNames.append(name)
        guard let defaults = UserDefaults(suiteName: name) else {
            preconditionFailure("UserDefaults refused the suite name \(name)")
        }
        return defaults
    }

    /// A folder no other test sees. It is not created.
    func folder() -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        folders.append(url)
        return url
    }

    deinit {
        for name in suiteNames { UserDefaults.standard.removePersistentDomain(forName: name) }
        for url in folders { try? FileManager.default.removeItem(at: url) }
    }
}
