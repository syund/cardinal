// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation

public enum ForeFlight {
    /// A waypoint without a name, in ForeFlight's decimal latitude/longitude form.
    public static func waypoint(_ c: Coordinate) -> String {
        func degrees(_ value: Double, width: Int) -> String {
            let text = String(format: "%.4f", abs(value))
            return String(repeating: "0", count: max(0, width - text.count)) + text
        }
        return degrees(c.lat, width: 7) + (c.lat < 0 ? "S" : "N") + "/" + degrees(c.lon, width: 8)
            + (c.lon < 0 ? "W" : "E")
    }

    /// ForeFlight's documented URL scheme: a +-separated route in the Maps search box opens the
    /// route editor. Every identifier and waypoint here contains a letter, so none is read as a speed or burn.
    public static func url(route: [String]) -> URL? {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "./"))
        let q = route.map { $0.addingPercentEncoding(withAllowedCharacters: allowed) ?? $0 }.joined(separator: "+")
        return URL(string: "foreflightmobile://maps/search?q=" + q)
    }

    /// The route as plain text, ready to paste into a route editor.
    public static func text(route: [String]) -> String { route.joined(separator: " ") }
}
