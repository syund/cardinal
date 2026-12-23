// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import MapKit
import SwiftUI
import Testing

@testable import Cardinal

/// What each day on the Trips screen puts on its map.
@MainActor
struct DayMapTests {
    private let scratch = Scratch()

    private func model() -> AppModel {
        AppModel(store: FileStore(url: scratch.folder().appending(path: "logbook.json")), defaults: scratch.defaults())
    }

    private func plans(_ m: AppModel) async throws -> [(day: DayReport, map: DayMapPlan)] {
        let report = try #require(await m.preparePlan())
        #expect(!report.days.isEmpty)
        return report.days.map { ($0, DayMapPlan(day: $0, crew: m.flying)) }
    }

    @Test func eachDayShowsEveryFieldItFliesAndEveryMuseumItReaches() async throws {
        let m = model()
        m.planOptions.museums = true
        for (day, map) in try await plans(m) {
            let fields = Set(map.pins.filter { $0.symbol == nil }.map(\.id))
            #expect(fields == Set(day.route))
            #expect(map.route.count == day.legs.count + 1 + day.legs.map(\.via.count).reduce(0, +))
            let museums = Set(map.pins.filter { $0.symbol != nil }.map(\.id))
            #expect(museums == Set(day.museums.values.joined().map { "museum-\($0.museum.id)" }))
        }
        #expect(try await plans(m).contains { !$0.day.museums.isEmpty }, "some day reaches a museum")
    }

    @Test func theMapHoldsEveryPinWithRoomAroundIt() async throws {
        let m = model()
        m.planOptions.target = .all
        for (_, map) in try await plans(m) {
            let r = map.region
            for pin in map.pins {
                #expect(abs(pin.coordinate.latitude - r.center.latitude) <= r.span.latitudeDelta * 0.4 + 1e-9)
                #expect(abs(pin.coordinate.longitude - r.center.longitude) <= r.span.longitudeDelta * 0.4 + 1e-9)
            }
        }
    }

    /// Every day's map under the airspace switches as they are now set on `m`.
    private func zones(_ m: AppModel) async throws -> [[MapZone]] {
        let report = try #require(await m.preparePlan())
        return report.days.map {
            DayMapPlan(day: $0, crew: m.flying, airspace: .standard, rules: m.planOptions.airspaceRules).zones
        }
    }

    @Test func theMapShadesTheAirspaceTheSwitchesAvoid() async throws {
        let m = model()
        m.planOptions.target = .all
        m.planOptions.mode = .tour
        let both = try await zones(m).flatMap { $0 }
        #expect(both.contains { $0.isMOA }, "a Virginia trip passes a MOA")
        #expect(both.contains { !$0.isMOA }, "and a restricted area")

        m.planOptions.avoidMOAs = false
        let noMOAs = try await zones(m).flatMap { $0 }
        #expect(!noMOAs.contains { $0.isMOA }, "a MOA is shaded only while it is avoided")
        #expect(noMOAs.contains { !$0.isMOA })

        m.planOptions.avoidMOAs = true
        m.planOptions.avoidRestricted = false
        let noRestricted = try await zones(m).flatMap { $0 }
        #expect(noRestricted.contains { $0.isMOA })
        #expect(noRestricted.count < both.count)

        m.planOptions.avoidMOAs = false
        let neither = try await zones(m).flatMap { $0 }
        #expect(!neither.contains { $0.isMOA })
        #expect(neither.count < noMOAs.count, "restricted areas leave with their switch")
    }

    @Test func everyMapHoldsTheSameVirginiaAirspace() async throws {
        let m = model()
        let days = try await zones(m)
        #expect(days.count > 1)
        let first = Set(days[0].map(\.name))
        for day in days {
            #expect(Set(day.map(\.name)) == first, "each day's map holds the same areas")
        }
        let everyVirginiaOutline = Set(
            Airspace.standard.blocked(m.planOptions.airspaceRules, inVirginia: true).map(\.ring)
        ).count
        #expect(days[0].count == everyVirginiaOutline + 1, "every outline that touches Virginia, and the FRZ")
        #expect(!first.contains("R-5314"), "an area in North Carolina is left off")
    }

    @Test func aMapWithNoAirspaceGivenShadesNothing() async throws {
        let m = model()
        for (_, map) in try await plans(m) {
            #expect(map.zones.isEmpty)
            #expect(map.sfra == nil && map.key(in: .world).isEmpty)
        }
    }

    struct SFRARegion: CustomTestStringConvertible, Sendable {
        let name: String
        let lat: Double
        let lon: Double
        let span: Double
        let meets: Bool
        var testDescription: String { name }
    }

    /// The key lists the SFRA only on a map that shows some of it.
    @Test(arguments: [
        SFRARegion(name: "Around Leesburg", lat: 39.08, lon: -77.56, span: 0.3, meets: true),
        SFRARegion(name: "Just outside, west of Warrenton", lat: 38.6, lon: -78.1, span: 0.3, meets: false),
        SFRARegion(name: "Southwest Virginia", lat: 36.9, lon: -81.5, span: 2, meets: false),
        SFRARegion(name: "All of Virginia", lat: 37.9, lon: -79.4, span: 4, meets: true),
    ])
    func theKeyListsTheSFRAOnlyWhenItIsInView(_ c: SFRARegion) throws {
        let sfra = DayMapPlan.sfra(try #require(Airspace.standard.frz))
        let region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: c.lat, longitude: c.lon),
            span: MKCoordinateSpan(latitudeDelta: c.span, longitudeDelta: c.span * 1.3))
        #expect(DayMapPlan.region(region, meets: sfra) == c.meets)
    }

    /// All of Virginia and around, as a map rect.
    private let virginia = DayMapPlan.mapRect(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 37.9, longitude: -79.4),
            span: MKCoordinateSpan(latitudeDelta: 4, longitudeDelta: 8)))

    @Test func theKeyNamesTheSolidAreasForWhatTheyAre() async throws {
        let m = model()
        let day = try #require(await m.preparePlan()?.days.first)
        func key() -> MapKey {
            DayMapPlan(day: day, crew: m.flying, airspace: .standard, rules: m.planOptions.airspaceRules).key(
                in: virginia)
        }
        #expect(key() == MapKey(solid: "Restricted, FRZ", dashed: true, sfra: true))
        m.planOptions.avoidRestricted = false
        #expect(key().solid == "FRZ", "with restricted areas flown through, only the FRZ is solid")
        m.planOptions.avoidMOAs = false
        #expect(key() == MapKey(solid: "FRZ", dashed: false, sfra: true))
    }

    @Test func theKeyListsOnlyWhatIsInView() async throws {
        let m = model()
        let day = try #require(await m.preparePlan()?.days.first)
        let plan = DayMapPlan(day: day, crew: m.flying, airspace: .standard, rules: m.planOptions.airspaceRules)
        // Far southwest Virginia, nowhere near Washington.
        let southwest = DayMapPlan.mapRect(
            MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 36.75, longitude: -82.6),
                span: MKCoordinateSpan(latitudeDelta: 0.3, longitudeDelta: 0.4)))
        #expect(plan.key(in: southwest).isEmpty)
    }

    /// A card is wider than its region, so its picture shows MOAs east and west of the region too,
    /// and they need their dashes.
    @Test func dashesReachEveryMOAThePictureShows() async throws {
        let m = model()
        let day = try #require(await m.preparePlan()?.days.first)
        let plan = DayMapPlan(day: day, crew: m.flying, airspace: .standard, rules: m.planOptions.airspaceRules)
        let size = CGSize(width: 660, height: 170)
        let shown = DayMapPlan.shownRect(region: plan.region, size: size)
        let scale = try #require(DayMapPlan.mapPointsPerPoint(region: plan.region, size: size))
        let dashes = DayMapPlan.dashes(zones: plan.zones, visible: shown, mapPointsPerPoint: scale, dash: 5, gap: 3)
        let inView = plan.zones.filter { $0.isMOA && $0.bounds.intersects(shown) }
        #expect(inView.contains { !$0.bounds.intersects(DayMapPlan.mapRect(plan.region)) }, "a MOA beside the region")
        for zone in inView {
            #expect(dashes.contains { zone.bounds.contains(MKMapPoint($0.ends[0])) }, "\(zone.name) has dashes")
        }
    }

    /// While a card waits for its picture, its pins stand where the picture will put them.
    @Test func theCardsPlacingHoldsTheRegionInTheMiddle() {
        let region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 37.1, longitude: -77.5),
            span: MKCoordinateSpan(latitudeDelta: 1.4, longitudeDelta: 3.1))
        let size = CGSize(width: 427, height: 170)
        let placing = MapPlacing(region: region, size: size)
        #expect(placing.point(for: region.center) == CGPoint(x: size.width / 2, y: size.height / 2))
        let shown = DayMapPlan.shownRect(region: region, size: size)
        #expect(abs(placing.shown.width - shown.width) < 1 && abs(placing.shown.height - shown.height) < 1)
    }

    /// The stand-in, a picture of another size, puts a place where the card's own picture will.
    @Test func aStandInLinesUpWithTheCardsOwnPicture() {
        let region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 37.1, longitude: -77.5),
            span: MKCoordinateSpan(latitudeDelta: 1.4, longitudeDelta: 3.1))
        let own = MapPlacing(region: region, size: CGSize(width: 427, height: 170))
        let other = MapPlacing(region: region, size: CGSize(width: 322, height: 170))
        let frame = own.frame(of: other)
        let field = CLLocationCoordinate2D(latitude: 37.5, longitude: -78.4)
        let inOther = other.point(for: field)
        let x = frame.minX + inOther.x / other.size.width * frame.width
        let y = frame.minY + inOther.y / other.size.height * frame.height
        #expect(abs(x - own.point(for: field).x) < 0.01)
        #expect(abs(y - own.point(for: field).y) < 0.01)
    }

    @Test func aDayWithOneStopStillShowsAShortHopOfSurroundings() {
        let r = DayMapPlan.region(around: [CLLocationCoordinate2D(latitude: 37.5, longitude: -78.5)])
        #expect(r.span.latitudeDelta == 0.3)
        #expect(r.span.longitudeDelta == 0.4)
        // The pin sits a little above the middle, clear of the Apple Maps mark.
        #expect(r.center.latitude < 37.5 && r.center.latitude > 37.5 - r.span.latitudeDelta / 4)
        #expect(r.center.longitude == -78.5)
    }

    @Test func aPinIsFilledOnlyOnceEveryoneFlyingHasIt() async throws {
        let m = model()
        m.planOptions.target = .all
        let home = m.home.id
        let before = try await plans(m).flatMap(\.map.pins)
        #expect(before.allSatisfy { !$0.stamped || $0.id != home }, "home is open before it is stamped")
        m.toggleStamp(.airport, home)
        let alone = try await plans(m).flatMap(\.map.pins)
        #expect(try #require(alone.first { $0.id == home }).stamped)
        #expect(alone.contains { !$0.stamped }, "fields still needed are open")

        m.addPilot(named: "Dana")
        let crew = try await plans(m).flatMap(\.map.pins)
        #expect(try #require(crew.first { $0.id == home }).stamped == false, "Dana still needs home")
    }

    /// A picture of `key`'s size in one color, so a drawn card tells which picture it shows.
    private func plain(_ color: UIColor, _ key: DayMapSnapshots.Key) -> DayMapSnapshots.Picture {
        let region = MKCoordinateRegion(center: key.center, span: key.span)
        let image = UIGraphicsImageRenderer(size: key.size).image {
            color.setFill()
            $0.fill(CGRect(origin: .zero, size: key.size))
        }
        return DayMapSnapshots.Picture(
            image: image, placing: MapPlacing(region: region, size: key.size), isDark: key.isDark)
    }

    /// Shows a day's card in light colors and waits until its bottom corner, which nothing is drawn
    /// over, is red (or blue). With `tintedFirst`, the corner must first be tinted
    /// blue, as a blue stand-in toned to the card is, and then `next` runs.
    private func turns(
        _ color: UIColor, _ snapshots: DayMapSnapshots, plan: DayMapPlan, size: CGSize,
        tintedFirst: Bool = false, then next: () async -> Void = {}
    ) async throws -> Bool {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = UIHostingController(
            rootView: DayMapStill(plan: plan, snapshots: snapshots)
                .frame(width: size.width, height: size.height).ignoresSafeArea())
        window.frame = CGRect(origin: .zero, size: size)
        window.isHidden = false
        defer { window.isHidden = true }
        let parts = CIColor(color: color)
        let wanted = [parts.red, parts.green, parts.blue, 1]
        var waitsForTint = tintedFirst
        for _ in 0..<60 {
            try await Task.sleep(for: .milliseconds(100))
            var pixel: [UInt8] = [0, 0, 0, 0]
            let context = try #require(
                CGContext(
                    data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            let drawn = UIGraphicsImageRenderer(size: size).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
            }
            // Core Graphics counts up from the bottom, so this leaves a point near the bottom right.
            context.draw(
                try #require(drawn.cgImage),
                in: CGRect(x: 12 - size.width, y: -12, width: size.width, height: size.height))
            if waitsForTint {
                guard Int(pixel[2]) - Int(pixel[0]) > 60 else { continue }
                waitsForTint = false
                await next()
            } else if zip(pixel, wanted).allSatisfy({ abs(CGFloat($0) / 255 - $1) < 0.1 }) {
                return true
            }
        }
        return false
    }

    /// A card waiting on the map in the other colors changes to its own when it arrives.
    @Test func aCardShowingAStandInTakesItsOwnPictureWhenItComes() async throws {
        let plan = try #require(await plans(model()).first).map
        let size = CGSize(width: 330, height: 170)
        let gate = Gate()
        let snapshots = DayMapSnapshots(folder: scratch.folder()) { key in
            if !key.isDark { await gate.pass() }
            return plain(key.isDark ? .blue : .red, key)
        }
        let scale = UITraitCollection.current.displayScale
        _ = await snapshots.snapshot(.init(region: plan.region, size: size, scale: scale, isDark: true))
        let turned = try await turns(.red, snapshots, plan: plan, size: size, tintedFirst: true) { await gate.open() }
        await gate.open()
        #expect(turned, "the card shows the stand-in, then its own picture")
    }

    /// A map that could not be made, as when the phone is offline, is tried again while its card shows.
    @Test func aCardTriesAgainForAMapThatFailed() async throws {
        let plan = try #require(await plans(model()).first).map
        let size = CGSize(width: 330, height: 170)
        var tries = 0
        let snapshots = DayMapSnapshots(folder: scratch.folder()) { key in
            tries += 1
            return tries == 1 ? nil : plain(.red, key)
        }
        #expect(try await turns(.red, snapshots, plan: plan, size: size), "the second try's picture shows")
        #expect(tries == 2)
    }

    /// A new day's card, scrolled to before its map is made, shows the map of the state, not an empty card.
    @Test func aNewCardBorrowsTheMapOfTheState() async throws {
        let plan = try #require(await plans(model()).first).map
        let size = CGSize(width: 330, height: 170)
        let snapshots = DayMapSnapshots(folder: scratch.folder()) { key in
            // The card's own map fails, as offline, so the card keeps its stand-in.
            key.size == size ? nil : plain(.blue, key)
        }
        await snapshots.prepareStatewide(isDark: false)
        #expect(try await turns(.blue, snapshots, plan: plan, size: size), "the map of the state shows")
    }

    /// The day map's pictures are read back from the Caches folder once, not on every change of tab.
    @Test func theSavedPicturesAreReadOnce() async throws {
        let folder = scratch.folder()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let region = try #require(await plans(model()).first).map.region
        let keys = [100, 200].map {
            DayMapSnapshots.Key(region: region, size: CGSize(width: $0, height: 100), scale: 2, isDark: false)
        }
        func save(_ key: DayMapSnapshots.Key) throws {
            let png = try #require(plain(.red, key).image.pngData())
            let stored: [String: Any] = [
                "key": key.name, "png": png.base64EncodedString(), "originX": 0, "originY": 0, "centerX": 0,
                "centerY": 0, "pointsPerMapPoint": 1,
            ]
            try JSONSerialization.data(withJSONObject: stored)
                .write(to: folder.appending(path: "\(Int(key.size.width)).json"))
        }
        let snapshots = DayMapSnapshots(folder: folder)
        try save(keys[0])
        await snapshots.readRecent()
        #expect(snapshots.cached(keys[0]) != nil, "the saved picture is read")
        try save(keys[1])
        await snapshots.readRecent()
        #expect(snapshots.cached(keys[1]) == nil, "the folder is not read again")
        let relaunched = DayMapSnapshots(folder: folder)
        await relaunched.readRecent()
        #expect(relaunched.cached(keys[1]) != nil, "the next launch reads it")
    }

    /// Every field in the catalog has the map of the state to stand in for its day.
    @Test(arguments: Catalog.standard.airports.map(\.id))
    func theStateMapStandsInForEveryField(_ id: String) async throws {
        let airport = try #require(Catalog.standard.airport(id))
        let snapshots = DayMapSnapshots(folder: scratch.folder()) { plain(.blue, $0) }
        await snapshots.prepareStatewide(isDark: false)
        let region = DayMapPlan.region(around: [CLLocationCoordinate2D(latitude: airport.lat, longitude: airport.lon)])
        let key = DayMapSnapshots.Key(region: region, size: CGSize(width: 330, height: 170), scale: 3, isDark: false)
        #expect(snapshots.standIn(for: key) != nil)
    }
}
