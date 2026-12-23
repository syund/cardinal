// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import Foundation

/// Gets a wind forecast. The request holds places, levels and hours, and nothing from the logbook.
protocol WindFetching: Sendable {
    func fetch(_ request: WindRequest) async throws -> Data
}

enum WindFetchError: Error, Equatable {
    /// No connection, or the device is not allowed to use one.
    case offline
    /// The server asked for fewer requests.
    case rateLimited
    case server(Int)
}

/// Open-Meteo's GFS forecast (NOAA's model), a public service that needs no account. One request
/// answers a whole trip, so the app asks rarely (see `AppModel.updateWinds`).
struct OpenMeteoFetcher: WindFetching {
    func fetch(_ request: WindRequest) async throws -> Data {
        var url = URLRequest(url: request.url, timeoutInterval: 25)
        // The server asks clients to say what they are. No device or pilot detail goes with it.
        url.setValue("Cardinal/\(Self.version)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await Self.session.data(for: url)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            switch status {
            case 200: return data
            case 429: throw WindFetchError.rateLimited
            default: throw WindFetchError.server(status)
            }
        } catch let error as URLError
            where [
                .notConnectedToInternet, .dataNotAllowed, .networkConnectionLost, .internationalRoamingOff,
                .cannotFindHost, .cannotConnectToHost, .timedOut,
            ].contains(error.code)
        {
            throw WindFetchError.offline
        }
    }

    private static let session = URLSession(configuration: .ephemeral)

    private static var version: String { Bundle.main.shortVersion ?? "1" }
}

/// The last forecast, kept in the Caches folder: the system may remove it, and a backup never has it. An
/// actor, so the file is read and written off the main thread and a later save always lands last.
actor WindStore {
    private let url: URL

    init(url: URL) { self.url = url }

    static func standard() -> WindStore {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return WindStore(url: caches.appendingPathComponent("winds.json"))
    }

    func load() -> WindField? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WindField.self, from: data)
    }

    func save(_ field: WindField) {
        guard let data = try? JSONEncoder().encode(field) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}

/// What the winds row of the trip settings says.
enum WindStatus: Equatable {
    /// No departure is set, so there is nothing to say.
    case off
    case needsAltitude
    /// The departure is past the days the forecast reaches.
    case beyondForecast
    case loading
    case ready(fetched: Date)
    /// The last forecast, kept because a new one could not be had.
    case savedCopy(fetched: Date)
    case offline
    case failed

    /// Whether asking again could get a newer forecast than the plan has now.
    var canRetry: Bool {
        switch self {
        case .savedCopy, .offline, .failed: true
        case .off, .needsAltitude, .beyondForecast, .loading, .ready: false
        }
    }
}

#if DEBUG
    /// Winds for UI tests and screenshots (`-demoWinds YES`): a steady westerly, at any place and hour.
    struct DemoWindFetcher: WindFetching {
        func fetch(_ request: WindRequest) async throws -> Data {
            let first = Int(request.start.timeIntervalSince1970)
            let times = (0..<request.hourCount).map { first + $0 * 3600 }
            var out: [[String: Any]] = []
            for _ in 0..<(request.latitudes.count * request.longitudes.count) {
                var hourly: [String: Any] = ["time": times]
                for hPa in request.levels {
                    let height = WindRequest.standardLevels.first { $0.hPa == hPa }?.meters ?? 0
                    hourly["wind_speed_\(hPa)hPa"] = times.map { _ in 18.0 + height / 300 }
                    hourly["wind_direction_\(hPa)hPa"] = times.map { _ in 280.0 }
                    hourly["geopotential_height_\(hPa)hPa"] = times.map { _ in height }
                }
                out.append(["hourly": hourly])
            }
            return try JSONSerialization.data(withJSONObject: out)
        }
    }

    /// A device with no connection, which is what UI tests get unless they ask for demo winds.
    struct OfflineWindFetcher: WindFetching {
        func fetch(_ request: WindRequest) async throws -> Data { throw WindFetchError.offline }
    }
#endif
