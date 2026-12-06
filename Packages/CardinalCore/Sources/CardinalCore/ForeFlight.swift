// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation

public enum ForeFlight {
    /// ForeFlight's documented URL scheme: a +-separated route in the Maps search box opens the
    /// route editor. Every identifier here contains a letter, so none is read as a speed or burn.
    public static func url(route: [String]) -> URL? {
        let allowed = CharacterSet.alphanumerics
        let q = route.map { $0.addingPercentEncoding(withAllowedCharacters: allowed) ?? $0 }.joined(separator: "+")
        return URL(string: "foreflightmobile://maps/search?q=" + q)
    }

    /// The route as plain text, ready to paste into a route editor.
    public static func text(route: [String]) -> String { route.joined(separator: " ") }
}
