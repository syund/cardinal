// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import Foundation
import Testing

@testable import Cardinal

/// A forecast service that counts what it is asked, and fails when told to.
private final class ScriptedFetcher: WindFetching, @unchecked Sendable {
    private let lock = NSLock()
    private var _requests: [WindRequest] = []
    private var _failure: WindFetchError?

    var requests: [WindRequest] { lock.withLock { _requests } }
    var failure: WindFetchError? {
        get { lock.withLock { _failure } }
        set { lock.withLock { _failure = newValue } }
    }

    func fetch(_ request: WindRequest) async throws -> Data {
        lock.withLock { _requests.append(request) }
        if let failure { throw failure }
        return try await DemoWindFetcher().fetch(request)
    }
}

/// A forecast service that answers each request only when the test says so, with the wind it says.
private actor HeldFetcher: WindFetching {
    private var requests: [WindRequest] = []
    private var replies: [Int: CheckedContinuation<Data, any Error>] = [:]
    private var arrivals: [(count: Int, waiter: CheckedContinuation<Void, Never>)] = []

    var count: Int { requests.count }

    func fetch(_ request: WindRequest) async throws -> Data {
        requests.append(request)
        let index = requests.count - 1
        return try await withCheckedThrowingContinuation { reply in
            replies[index] = reply
            for arrival in arrivals where arrival.count <= requests.count { arrival.waiter.resume() }
            arrivals.removeAll { $0.count <= requests.count }
        }
    }

    /// Waits until this many requests have come in.
    func received(_ count: Int) async {
        if requests.count >= count { return }
        await withCheckedContinuation { arrivals.append((count, $0)) }
    }

    func answer(_ index: Int, knots: Double) throws {
        let request = requests[index]
        let first = Int(request.start.timeIntervalSince1970)
        var hourly: [String: Any] = ["time": (0..<request.hourCount).map { first + $0 * 3600 }]
        for hPa in request.levels {
            let height = WindRequest.standardLevels.first { $0.hPa == hPa }?.meters ?? 0
            hourly["wind_speed_\(hPa)hPa"] = Array(repeating: knots, count: request.hourCount)
            hourly["wind_direction_\(hPa)hPa"] = Array(repeating: 280.0, count: request.hourCount)
            hourly["geopotential_height_\(hPa)hPa"] = Array(repeating: height, count: request.hourCount)
        }
        let points = Array(repeating: ["hourly": hourly], count: request.latitudes.count * request.longitudes.count)
        replies.removeValue(forKey: index)?.resume(returning: try JSONSerialization.data(withJSONObject: points))
    }

    func fail(_ index: Int, _ error: any Error) { replies.removeValue(forKey: index)?.resume(throwing: error) }
}

/// When the pilot sets a departure and an altitude, the app asks for the forecast once, keeps it,
/// and does not ask again until it is old.
@MainActor
struct WindModelTests {
    private let scratch = Scratch()
    private let fetcher = ScriptedFetcher()
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let hour: TimeInterval = 3600

    private func model(
        at date: Date? = nil, store: FileStore? = nil, windStore: WindStore? = nil, defaults: UserDefaults? = nil,
        fetcher: (any WindFetching)? = nil, pause: Duration = .zero
    )
        -> AppModel
    {
        let at = date ?? now
        return AppModel(
            store: store ?? FileStore(url: scratch.folder().appending(path: "logbook.json")),
            defaults: defaults ?? scratch.defaults(), windFetcher: fetcher ?? self.fetcher,
            windStore: windStore ?? WindStore(url: scratch.folder().appending(path: "winds.json")), windsPause: pause,
            clock: { at })
    }

    @Test func noDepartureMeansNoRequest() async {
        let m = model()
        m.planOptions.eastAltitudeFeet = 6000
        await m.updateWinds()
        #expect(m.windStatus == .off && fetcher.requests.isEmpty)
        #expect(await m.preparePlan()?.days.allSatisfy { $0.wind == .notPlanned } == true)
    }

    @Test func aDepartureWithoutAnAltitudeAsksForOne() async {
        let m = model()
        m.setDeparture(now + 6 * hour)
        await m.updateWinds()
        #expect(m.windStatus == .needsAltitude && fetcher.requests.isEmpty)
    }

    @Test func aDepartureAndAnAltitudePlanWithWindsFromOneRequest() async throws {
        let m = model()
        m.setDeparture(now + 6 * hour)
        m.planOptions.eastAltitudeFeet = 6000
        await m.updateWinds()
        #expect(m.windStatus == .ready(fetched: now))
        #expect(fetcher.requests.count == 1)
        let report = try #require(await m.preparePlan())
        #expect(report.windDays >= 1)
        #expect(report.days[0].legs[0].groundSpeed != nil)
        let request = try #require(fetcher.requests.first)
        #expect(request.url.absoluteString.contains("api.open-meteo.com"))
        #expect(!request.url.absoluteString.contains(m.selected.name), "nothing about the logbook is sent")
    }

    @Test func changingTheAltitudeOrTimeInsideWhatIsKeptAsksForNothing() async {
        let m = model()
        m.setDeparture(now + 6 * hour)
        m.planOptions.eastAltitudeFeet = 6000
        await m.updateWinds()
        m.planOptions.eastAltitudeFeet = 6100
        await m.updateWinds()
        m.setDeparture(now + 20 * hour)
        await m.updateWinds()
        await m.updateWinds()
        #expect(fetcher.requests.count == 1)
        m.planOptions.eastAltitudeFeet = 9500
        await m.updateWinds()
        #expect(fetcher.requests.count == 2, "a different pair of levels is a different forecast")
    }

    @Test func aNewLaunchReadsTheCopyKeptOnTheDevice() async {
        let store = WindStore(url: scratch.folder().appending(path: "winds.json"))
        let first = model(windStore: store)
        first.setDeparture(now + 6 * hour)
        first.planOptions.eastAltitudeFeet = 6000
        await first.updateWinds()
        let d = scratch.defaults()
        d.set((now + 6 * hour).timeIntervalSince1970, forKey: "planDeparture")
        let second = model(at: now + hour, windStore: store, defaults: d)
        #expect(second.departure == now + 6 * hour, "the departure is kept on the device")
        second.planOptions.eastAltitudeFeet = 6000
        await second.updateWinds()
        #expect(fetcher.requests.count == 1)
        #expect(second.windStatus == .ready(fetched: now))
    }

    @Test func aForecastGoesStaleAndIsAskedForAgain() async {
        let store = WindStore(url: scratch.folder().appending(path: "winds.json"))
        let first = model(windStore: store)
        first.setDeparture(now + 40 * hour)
        first.planOptions.eastAltitudeFeet = 6000
        await first.updateWinds()
        let d = scratch.defaults()
        d.set((now + 40 * hour).timeIntervalSince1970, forKey: "planDeparture")
        let later = model(at: now + 4 * hour, windStore: store, defaults: d)
        later.planOptions.eastAltitudeFeet = 6000
        await later.updateWinds()
        #expect(fetcher.requests.count == 2)
        #expect(later.windStatus == .ready(fetched: now + 4 * hour))
    }

    @Test func aFailedRequestIsNotRepeatedUntilThePilotAsks() async {
        let m = model()
        fetcher.failure = .server(503)
        m.setDeparture(now + 6 * hour)
        m.planOptions.eastAltitudeFeet = 6000
        await m.updateWinds()
        #expect(m.windStatus == .failed)
        await m.updateWinds()
        await m.updateWinds()
        #expect(fetcher.requests.count == 1, "no retry on its own")
        fetcher.failure = nil
        await m.updateWinds(force: true)
        #expect(fetcher.requests.count == 2)
        #expect(m.windStatus == .ready(fetched: now))
    }

    @Test func noConnectionSaysSoAndPlansWithoutWind() async {
        let m = model()
        fetcher.failure = .offline
        m.setDeparture(now + 6 * hour)
        m.planOptions.eastAltitudeFeet = 6000
        await m.updateWinds()
        #expect(m.windStatus == .offline)
        #expect(await m.preparePlan()?.days.first?.wind == .notPlanned)
        #expect(m.windContext == nil)
    }

    @Test func anOlderCopyIsUsedWhenANewOneCannotBeHad() async {
        let store = WindStore(url: scratch.folder().appending(path: "winds.json"))
        let first = model(windStore: store)
        first.setDeparture(now + 40 * hour)
        first.planOptions.eastAltitudeFeet = 6000
        await first.updateWinds()
        fetcher.failure = .offline
        let d = scratch.defaults()
        d.set((now + 40 * hour).timeIntervalSince1970, forKey: "planDeparture")
        let later = model(at: now + 4 * hour, windStore: store, defaults: d)
        later.planOptions.eastAltitudeFeet = 6000
        await later.updateWinds()
        #expect(later.windStatus == .savedCopy(fetched: now))
        #expect(later.windContext != nil)
    }

    /// A far home field needs a coarser grid. Offline, its forecast still serves a home field nearby.
    @Test func aForecastSavedForAFarHomeFieldStandsInOffline() async {
        let m = model()
        m.setDeparture(now + 40 * hour)
        m.planOptions.eastAltitudeFeet = 6000
        m.homeID = "KRNO"
        await m.updateWinds()
        fetcher.failure = .offline
        m.homeID = "KHEF"
        await m.updateWinds()
        #expect(m.windStatus == .savedCopy(fetched: now))
    }

    /// The way from Reno bends north of both ends, and the wind is read all along it.
    @Test func theForecastCoversTheWayFromAFarHomeField() async throws {
        let m = model()
        m.setDeparture(now + 40 * hour)
        m.planOptions.eastAltitudeFeet = 6000
        m.homeID = "KRNO"
        await m.updateWinds()
        let north = try #require(fetcher.requests.last?.latitudes.last)
        let box = Geo.bounds(from: m.home, to: m.catalog.airports)
        #expect(north >= box.maxLat && box.maxLat > max(m.home.lat, m.catalog.airports.map(\.lat).max()!) + 0.5)
    }

    @Test func aDepartureTooFarOutAsksForNothing() async {
        let m = model()
        m.setDeparture(now + 100 * hour)
        m.planOptions.eastAltitudeFeet = 6000
        await m.updateWinds()
        #expect(m.windStatus == .beyondForecast && fetcher.requests.isEmpty)
    }

    @Test func aDepartureThatHasPassedIsDropped() async {
        let d = scratch.defaults()
        d.set((now + hour).timeIntervalSince1970, forKey: "planDeparture")
        let m = model(at: now + 2 * hour, defaults: d)
        #expect(m.departure == nil)
        let still = model(at: now, defaults: d)
        #expect(still.departure == now + hour)
    }

    @Test func theDepartureIsNotInTheBackup() throws {
        let m = model()
        m.setDeparture(now + hour)
        let text = String(decoding: try m.exportData(), as: UTF8.self)
        #expect(!text.contains("planDeparture") && !text.lowercased().contains("departure"))
    }

    // MARK: Requests that overlap or are cancelled

    /// The wind the plan uses, read where every forecast reaches.
    private func knots(_ field: WindField?) throws -> Double {
        let field = try #require(field)
        return try #require(field.wind(lat: 38, lon: -78, altitudeFeet: 9000, at: now + 7 * hour)).knots
    }

    /// A plan at 6,000 ft whose first request is waiting for its answer.
    private func waiting(_ held: HeldFetcher, windStore: WindStore? = nil) async -> (AppModel, Task<Void, Never>) {
        let m = model(windStore: windStore, fetcher: held)
        m.setDeparture(now + 6 * hour)
        m.planOptions.eastAltitudeFeet = 6000
        let first = Task { await m.updateWinds() }
        await held.received(1)
        return (m, first)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [[0, 1], [1, 0]])
    func theNewestRequestWinsInWhateverOrderTheAnswersCome(order: [Int]) async throws {
        let held = HeldFetcher()
        let store = WindStore(url: scratch.folder().appending(path: "winds.json"))
        let (m, first) = await waiting(held, windStore: store)
        m.planOptions.eastAltitudeFeet = 9500
        let second = Task { await m.updateWinds() }
        await held.received(2)
        for index in order {
            try await held.answer(index, knots: index == 0 ? 10 : 40)
            await [first, second][index].value
        }
        #expect(m.windStatus == .ready(fetched: now))
        #expect(abs(try knots(m.windContext?.field) - 40) < 0.01, "on screen")
        #expect(abs(try knots(await store.load()) - 40) < 0.01, "kept on the device")
    }

    @Test(.timeLimit(.minutes(1))) func anOlderRequestThatFailsLateChangesNothing() async throws {
        let held = HeldFetcher()
        let (m, first) = await waiting(held)
        m.planOptions.eastAltitudeFeet = 9500
        let second = Task { await m.updateWinds() }
        await held.received(2)
        try await held.answer(1, knots: 40)
        await second.value
        await held.fail(0, WindFetchError.offline)
        await first.value
        #expect(m.windStatus == .ready(fetched: now))
    }

    @Test(.timeLimit(.minutes(1))) func aCancelledRequestIsNotAFailureAndTheNextOneGoesOut() async throws {
        let held = HeldFetcher()
        let (m, first) = await waiting(held)
        first.cancel()
        await held.fail(0, URLError(.cancelled))
        await first.value
        #expect(m.windStatus == .loading)
        let next = Task { await m.updateWinds() }
        await held.received(2)
        try await held.answer(1, knots: 20)
        await next.value
        #expect(m.windStatus == .ready(fetched: now))
    }

    @Test(.timeLimit(.minutes(1))) func aDepartureRemovedWhileTheWindsLoadStaysRemoved() async throws {
        let held = HeldFetcher()
        let (m, first) = await waiting(held)
        m.setDeparture(nil)
        await m.updateWinds()
        try await held.answer(0, knots: 20)
        await first.value
        #expect(m.windStatus == .off)
        #expect(m.windContext == nil)
    }

    /// Picking a departure passes through others. None of those is asked for.
    @Test(.timeLimit(.minutes(1))) func aDepartureChangedDuringThePauseIsNotAskedFor() async throws {
        let m = model(pause: .seconds(3600))
        m.setDeparture(now + 6 * hour)
        m.planOptions.eastAltitudeFeet = 6000
        let passing = Task { await m.updateWinds() }
        try await until { m.windStatus == .loading }
        passing.cancel()
        await passing.value
        #expect(fetcher.requests.isEmpty)
        #expect(m.windStatus == .loading, "not a failure")
    }

    @Test(.timeLimit(.minutes(1))) func tryAgainDoesNotPause() async {
        let m = model(pause: .seconds(3600))
        m.setDeparture(now + 6 * hour)
        m.planOptions.eastAltitudeFeet = 6000
        await m.updateWinds(force: true)
        #expect(m.windStatus == .ready(fetched: now))
    }

    @Test(arguments: [
        (WindStatus.failed, true), (.offline, true), (.savedCopy(fetched: .distantPast), true), (.off, false),
        (.needsAltitude, false), (.beyondForecast, false), (.loading, false), (.ready(fetched: .distantPast), false),
    ])
    func tryAgainIsOfferedWhenAskingAgainCouldHelp(status: WindStatus, offered: Bool) {
        #expect(status.canRetry == offered)
    }

    // MARK: Home and the airspace switches

    @Test func aHomeFieldOutsideTheCatalogIsKeptAndPlannedFrom() async throws {
        let store = FileStore(url: scratch.folder().appending(path: "logbook.json"))
        let m = model(store: store)
        m.homeID = "KHGR"
        #expect(m.home.id == "KHGR" && m.home.name.hasPrefix("Hagerstown"))
        let report = try #require(await m.preparePlan())
        #expect(report.days.first?.day.start.id == "KHGR")
        let again = model(store: store)
        #expect(again.home.id == "KHGR")
    }

    @Test func theSwitchesStayWhereThePilotLeftThem() {
        let store = FileStore(url: scratch.folder().appending(path: "logbook.json"))
        let m = model(store: store)
        #expect(m.planOptions.avoidRestricted && m.planOptions.avoidMOAs)
        m.planOptions.avoidMOAs = false
        m.planOptions.eastAltitudeFeet = 7500
        let again = model(store: store)
        #expect(again.planOptions.avoidRestricted && !again.planOptions.avoidMOAs)
        #expect(again.planOptions.eastAltitudeFeet == 7500)
    }

    @Test func aNegativeAltitudeIsTakenAsZero() {
        let m = model()
        m.planOptions.eastAltitudeFeet = -300
        #expect(m.planOptions.eastAltitudeFeet == 0)
    }
}
