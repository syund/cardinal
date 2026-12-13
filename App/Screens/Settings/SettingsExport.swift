// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import UniformTypeIdentifiers

/// The file Settings is saving to Files.
enum SettingsExport {
    case backup, stamps

    var contentType: UTType { self == .backup ? .cardinalBackup : .commaSeparatedText }
}
