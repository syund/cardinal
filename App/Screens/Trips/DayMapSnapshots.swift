// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import MapKit
import SwiftUI

/// Where a map drawn flat at `size` puts a place: a known point, and a scale.
struct MapPlacing: Sendable {
    let size: CGSize
    /// Where `center` falls, and how many points one map point covers.
    let origin: CGPoint
    let center: MKMapPoint
    let pointsPerMapPoint: Double

    init(size: CGSize, origin: CGPoint, center: MKMapPoint, pointsPerMapPoint: Double) {
        self.size = size
        self.origin = origin
        self.center = center
        self.pointsPerMapPoint = pointsPerMapPoint
    }

    /// Where the snapshotter will put places in a picture of `region` at `size`, before it is made:
    /// the region's center in the middle, and the region just fitting.
    init(region: MKCoordinateRegion, size: CGSize) {
        self.init(
            size: size, origin: CGPoint(x: size.width / 2, y: size.height / 2), center: MKMapPoint(region.center),
            pointsPerMapPoint: DayMapPlan.mapPointsPerPoint(region: region, size: size).map { 1 / $0 } ?? 0)
    }

    func point(for coordinate: CLLocationCoordinate2D) -> CGPoint { point(for: MKMapPoint(coordinate)) }

    func point(for p: MKMapPoint) -> CGPoint {
        CGPoint(
            x: origin.x + (p.x - center.x) * pointsPerMapPoint, y: origin.y + (p.y - center.y) * pointsPerMapPoint)
    }

    /// The part of the map in view.
    var shown: MKMapRect {
        guard pointsPerMapPoint > 0 else { return .null }
        return MKMapRect(
            x: center.x - origin.x / pointsPerMapPoint, y: center.y - origin.y / pointsPerMapPoint,
            width: size.width / pointsPerMapPoint, height: size.height / pointsPerMapPoint)
    }

    /// Where a map placed by `other` goes, so that its places land on this one's.
    func frame(of other: MapPlacing) -> CGRect {
        guard other.pointsPerMapPoint > 0 else { return .zero }
        let scale = pointsPerMapPoint / other.pointsPerMapPoint
        let center = point(for: other.center)
        return CGRect(
            x: center.x - other.origin.x * scale, y: center.y - other.origin.y * scale,
            width: other.size.width * scale, height: other.size.height * scale)
    }
}

/// The base maps of the still day maps, made by `MKMapSnapshotter` before the Trips list needs
/// them. A live `Map` in every card of a list builds a map view and renders every frame while the
/// list scrolls; a picture costs the list nothing. A picture that appears after its card does
/// shows as a flash, so every day's picture is made as soon as there is a plan, at the size the
/// cards have, and kept in memory and in the Caches folder.
@MainActor
final class DayMapSnapshots {
    static let shared = DayMapSnapshots(
        folder: URL.cachesDirectory.appending(path: "DayMaps", directoryHint: .isDirectory))

    struct Key: Hashable, Sendable {
        let center: CLLocationCoordinate2D
        let span: MKCoordinateSpan
        let size: CGSize
        let scale: CGFloat
        let isDark: Bool

        init(region: MKCoordinateRegion, size: CGSize, scale: CGFloat, isDark: Bool) {
            center = region.center
            span = region.span
            self.size = size
            self.scale = scale
            self.isDark = isDark
        }

        /// The key a picture file names, as `name` writes it.
        init?(name: String) {
            let parts = name.split(separator: "@")
            guard parts.count == 2 else { return nil }
            let numbers = parts[0].split(separator: ",")
            let size = numbers.last?.split(separator: "x").compactMap { Double($0) } ?? []
            let place = numbers.dropLast().compactMap { Double($0) }
            let tail = parts[1]
            guard place.count == 4, size.count == 2, let mode = tail.last, let scale = Double(tail.dropLast())
            else { return nil }
            self.init(
                region: MKCoordinateRegion(
                    center: CLLocationCoordinate2D(latitude: place[0], longitude: place[1]),
                    span: MKCoordinateSpan(latitudeDelta: place[2], longitudeDelta: place[3])),
                size: CGSize(width: size[0], height: size[1]), scale: scale, isDark: mode == "d")
        }

        /// Names the picture's file, and is checked against what the file says it holds.
        var name: String {
            String(
                format: "%.6f,%.6f,%.6f,%.6f,%.1fx%.1f@%.0f%@", center.latitude, center.longitude,
                span.latitudeDelta, span.longitudeDelta, size.width, size.height, scale, isDark ? "d" : "l")
        }

        /// The same map in any size.
        var place: String { place(isDark: isDark) }

        func place(isDark: Bool) -> String {
            String(
                format: "%.6f,%.6f,%.6f,%.6f@%.0f%@", center.latitude, center.longitude, span.latitudeDelta,
                span.longitudeDelta, scale, isDark ? "d" : "l")
        }

        static func == (a: Key, b: Key) -> Bool { a.name == b.name }
        func hash(into hasher: inout Hasher) { hasher.combine(name) }
    }

    /// A finished picture and where it puts a place. It never changes.
    final class Picture: Sendable {
        let image: UIImage
        let placing: MapPlacing
        let isDark: Bool

        init(image: UIImage, placing: MapPlacing, isDark: Bool) {
            self.image = image
            self.placing = placing
            self.isDark = isDark
        }

        /// The snapshot's own placing, read from two points: the map is flat (Mercator), so every
        /// other place follows from them.
        convenience init(_ snapshot: MKMapSnapshotter.Snapshot, key: Key) {
            let center = MKMapPoint(key.center)
            let origin = snapshot.point(for: key.center)
            let east = snapshot.point(for: MKMapPoint(x: center.x + 1000, y: center.y).coordinate)
            self.init(
                image: snapshot.image,
                placing: MapPlacing(
                    size: key.size, origin: origin, center: center,
                    pointsPerMapPoint: hypot(east.x - origin.x, east.y - origin.y) / 1000),
                isDark: key.isDark)
        }
    }

    private struct Stored: Codable {
        let key: String
        let png: Data
        let originX, originY, centerX, centerY, pointsPerMapPoint: Double

        func placing(size: CGSize) -> MapPlacing {
            MapPlacing(
                size: size, origin: CGPoint(x: originX, y: originY), center: MKMapPoint(x: centerX, y: centerY),
                pointsPerMapPoint: pointsPerMapPoint)
        }
    }

    private let folder: URL
    private var cache: [Key: Picture] = [:]
    /// Oldest first, so the cache drops what was used longest ago.
    private var order: [Key] = []
    private var making: [Key: Task<Picture?, Never>] = [:]
    /// The newest picture of each map, whatever its size.
    private var latest: [String: Picture] = [:]
    private var hasReadRecent = false
    private var prewarming: Task<Void, Never>?
    private var lastPrewarm: [Key] = []
    private var lastRequest: (regions: [MKCoordinateRegion], sizes: [CGSize], scale: CGFloat, isDark: Bool)?
    /// Card sizes seen on this device, newest first: the other half of an iPhone Duo, or a phone on
    /// its side, which this screen cannot measure ahead.
    private var seen: [CGSize]
    /// The last write of `seen`, which the next one waits for, so the newest list is saved last.
    private var savingSizes: Task<Void, Never>?

    /// Makes a picture that is in neither place.
    private let maker: @MainActor (Key) async -> Picture?

    init(folder: URL, maker: (@MainActor (Key) async -> Picture?)? = nil) {
        self.folder = folder
        self.maker = maker ?? { await Self.make($0, saveTo: folder.appending(path: Self.fileName($0)), in: folder) }
        seen =
            (try? JSONDecoder().decode([CGSize].self, from: Data(contentsOf: folder.appending(path: "sizes.json"))))
            ?? []
    }

    func cached(_ key: Key) -> Picture? { cache[key] }

    /// What a card shows, blurred, until its own picture is ready: the same map at another size, or
    /// else the closest view that takes in the card's area, which the map of the whole state does
    /// for any day in Virginia. A picture in the other appearance serves only when there is none in
    /// this one.
    func standIn(for key: Key) -> Picture? {
        let area = MapPlacing(
            region: MKCoordinateRegion(center: key.center, span: key.span), size: key.size
        ).shown
        for isDark in [key.isDark, !key.isDark] {
            if let same = latest[key.place(isDark: isDark)] { return same }
            let covers = cache.values.filter { $0.isDark == isDark }.map { picture in
                let shown = picture.placing.shown
                let shared = shown.intersection(area)
                let covered = shared.isNull ? 0 : shared.width * shared.height / (area.width * area.height)
                return (picture: picture, covered: min(covered, 0.98), size: shown.width * shown.height)
            }
            let best = covers.min { ($1.covered, $0.size) < ($0.covered, $1.size) }
            if let best, best.covered > 0.5 { return best.picture }
        }
        return nil
    }

    /// Makes, or reads, the map of the whole state in both appearances, this one first. It needs no
    /// plan, so it is there before any card is, and it is never dropped from memory.
    func prepareStatewide(isDark: Bool) async {
        for dark in [isDark, !isDark] { _ = await snapshot(Self.statewide(isDark: dark)) }
    }

    private static func statewide(isDark: Bool) -> Key {
        Key(
            region: MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 37.9, longitude: -79.4),
                span: MKCoordinateSpan(latitudeDelta: 5, longitudeDelta: 11)),
            size: CGSize(width: 600, height: 340), scale: 2, isDark: isDark)
    }

    /// Whether a card has held this size, so it is not one a rotation or fold only passes through.
    func hasSeen(_ size: CGSize) -> Bool { seen.contains(size) }

    /// Makes, or reads from the Caches folder, every day's picture, day 1 first: at `sizes`, then at
    /// every other size seen here, then the first size in the other appearance, for a switch at
    /// dusk. A new request replaces the one before.
    func prewarm(regions: [MKCoordinateRegion], sizes: [CGSize], scale: CGFloat, isDark: Bool) {
        lastRequest = (regions, sizes, scale, isDark)
        var wanted = sizes.map { ($0, isDark) } + seen.filter { !sizes.contains($0) }.map { ($0, isDark) }
        if let first = sizes.first { wanted.append((first, !isDark)) }
        let keys = wanted.flatMap { size, dark in
            regions.map { Key(region: $0, size: size, scale: scale, isDark: dark) }
        }
        guard keys != lastPrewarm else { return }
        lastPrewarm = keys
        prewarming?.cancel()
        prewarming = Task {
            for key in keys {
                if Task.isCancelled { return }
                _ = await snapshot(key)
            }
        }
    }

    /// Lets go of the pictures in memory, except the map of the state. What a card still shows it
    /// keeps, and the others come back from the Caches folder.
    func releaseMemory() {
        prewarming?.cancel()
        lastPrewarm = []
        for key in order { cache[key] = nil }
        order = []
        latest = latest.filter { _, picture in cache.values.contains { $0 === picture } }
    }

    /// Reads the pictures used most recently back from the Caches folder, so a plan unchanged since
    /// the app last ran has its pictures before anything asks for them. They
    /// are read once: whatever is made later is already in memory.
    func readRecent() async {
        if hasReadRecent { return }
        hasReadRecent = true
        let recent = await Self.readRecent(in: folder, count: 12)
        for (key, picture) in recent where cache[key] == nil { keep(picture, for: key) }
    }

    /// A size a card or the layout copy has held. Kept, so later plans are made at it too.
    func saw(_ size: CGSize) {
        guard size.width > 0, size.height > 0, seen.first != size else { return }
        seen.removeAll { $0 == size }
        seen.insert(size, at: 0)
        seen = Array(seen.prefix(6))
        let saved = seen
        let folder = folder
        let previous = savingSizes
        savingSizes = Task {
            await previous?.value
            await Self.save(sizes: saved, in: folder)
        }
        if let last = lastRequest {
            prewarm(regions: last.regions, sizes: last.sizes, scale: last.scale, isDark: last.isDark)
        }
    }

    /// The picture for `key`, from memory, the Caches folder or made now. A request whose card
    /// scrolled away still finishes, so the card has its picture when it comes back.
    func snapshot(_ key: Key) async -> Picture? {
        if let found = cache[key] { return found }
        let task: Task<Picture?, Never>
        if let running = making[key] {
            task = running
        } else {
            let file = folder.appending(path: Self.fileName(key))
            let maker = maker
            task = Task { [weak self] in
                var made = await Self.read(file, key: key)
                if made == nil { made = await maker(key) }
                if let made { self?.keep(made, for: key) }
                self?.making[key] = nil
                return made
            }
            making[key] = task
        }
        return await task.value
    }

    private func keep(_ picture: Picture, for key: Key) {
        cache[key] = picture
        latest[key.place] = picture
        if key == Self.statewide(isDark: key.isDark) { return }
        order.removeAll { $0 == key }
        order.append(key)
        // Room for everything the last prewarm asked for and a little more, so its pictures stay.
        while order.count > max(64, lastPrewarm.count + 16) {
            let old = order.removeFirst()
            if let gone = cache.removeValue(forKey: old), latest[old.place] === gone { latest[old.place] = nil }
        }
    }

    /// A short, stable name for the file: the key itself is checked when the file is read.
    private static func fileName(_ key: Key) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in key.name.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100_0000_01b3
        }
        return String(hash, radix: 16) + ".json"
    }

    @concurrent
    nonisolated private static func readRecent(in folder: URL, count: Int) async -> [(Key, Picture)] {
        recentFiles(in: folder, count: count).compactMap(readAny)
    }

    @concurrent
    nonisolated private static func save(sizes: [CGSize], in folder: URL) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? JSONEncoder().encode(sizes).write(to: folder.appending(path: "sizes.json"), options: .atomic)
    }

    /// The files used most recently, newest first.
    nonisolated private static func recentFiles(in folder: URL, count: Int) -> [URL] {
        let files =
            (try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        let dated = files.filter { $0.lastPathComponent != "sizes.json" }.map { url in
            (
                url,
                (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                    ?? .distantPast
            )
        }
        return dated.sorted { $0.1 > $1.1 }.prefix(count).map(\.0)
    }

    /// A picture file and the key it was made for, read from the key the file holds.
    nonisolated private static func readAny(_ file: URL) -> (Key, Picture)? {
        guard let data = try? Data(contentsOf: file),
            let stored = try? JSONDecoder().decode(Stored.self, from: data),
            let key = Key(name: stored.key),
            let image = UIImage(data: stored.png, scale: key.scale)?.preparingForDisplay()
        else { return nil }
        return (
            key,
            Picture(image: image, placing: stored.placing(size: key.size), isDark: key.isDark)
        )
    }

    @concurrent
    nonisolated private static func read(_ file: URL, key: Key) async -> Picture? {
        guard let data = try? Data(contentsOf: file),
            let stored = try? JSONDecoder().decode(Stored.self, from: data), stored.key == key.name,
            let image = UIImage(data: stored.png, scale: key.scale)?.preparingForDisplay()
        else { return nil }
        // Used again, so pruning keeps it.
        try? FileManager.default.setAttributes([.modificationDate: Date.now], ofItemAtPath: file.path)
        return Picture(image: image, placing: stored.placing(size: key.size), isDark: key.isDark)
    }

    private static func make(_ key: Key, saveTo file: URL, in folder: URL) async -> Picture? {
        let options = MKMapSnapshotter.Options()
        options.region = MKCoordinateRegion(center: key.center, span: key.span)
        options.size = key.size
        options.scale = key.scale
        options.traitCollection = UITraitCollection(userInterfaceStyle: key.isDark ? .dark : .light)
        options.preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .flat)
        options.showsBuildings = false
        guard let snapshot = try? await MKMapSnapshotter(options: options).start() else { return nil }
        let made = Picture(snapshot, key: key)
        let ready = await made.image.byPreparingForDisplay() ?? made.image
        let picture = Picture(image: ready, placing: made.placing, isDark: made.isDark)
        // Saving can finish after the card has its picture.
        Task(priority: .utility) { await save(picture, name: key.name, to: file, in: folder) }
        return picture
    }

    @concurrent
    nonisolated private static func save(_ picture: Picture, name: String, to file: URL, in folder: URL) async {
        guard let png = picture.image.pngData() else { return }
        let placing = picture.placing
        let stored = Stored(
            key: name, png: png, originX: placing.origin.x, originY: placing.origin.y,
            centerX: placing.center.x, centerY: placing.center.y, pointsPerMapPoint: placing.pointsPerMapPoint)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? JSONEncoder().encode(stored).write(to: file, options: .atomic)
        prune(folder)
    }

    /// Room for a long trip's days at every size and appearance a device asks for, or making the last
    /// of them would push out the first.
    nonisolated private static let filesKept = 200

    /// Keeps the pictures used most recently.
    nonisolated private static func prune(_ folder: URL) {
        let manager = FileManager.default
        guard
            let files = try? manager.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: [.contentModificationDateKey])
        else { return }
        let pictures = files.filter { $0.lastPathComponent != "sizes.json" }
        guard pictures.count > filesKept else { return }
        let dated = pictures.map { url in
            (
                url,
                (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                    ?? .distantPast
            )
        }
        for (url, _) in dated.sorted(by: { $0.1 < $1.1 }).prefix(pictures.count - filesKept) {
            try? manager.removeItem(at: url)
        }
    }
}
