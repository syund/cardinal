// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import Observation
import UIKit

/// What the photos of one paper passport hold, and what the pilot keeps of it. Nothing reaches the
/// logbook until the pilot adds it.
@MainActor @Observable
final class PassportScanModel {
    /// Gets one photo, the right way up. It is called only when the photo's turn to be read comes,
    /// so one page is in memory at a time.
    typealias Photo = @Sendable () async throws -> CGImage
    typealias Reader = @Sendable (CGImage, CalendarDay) async throws -> PassportScan.Page
    /// Turns a photo so its text reads left to right.
    typealias Turner = @Sendable (CGImage) async throws -> CGImage

    /// A box the scan found a stamp in, as the pilot has checked it.
    struct Item: Identifiable {
        let finding: PassportScan.Finding
        /// The box, cut from its page.
        let photo: UIImage?
        var kept: Bool { didSet { isChecked = true } }
        var day: CalendarDay? { didSet { isChecked = true } }
        /// Whether the pilot has set what to keep or the date. Another photo doesn't change it then.
        private(set) var isChecked = false
        /// Whether the pilot looked at the photo of the box and was done with it.
        private(set) var isReviewed = false
        var id: PassportPlace { finding.place }

        init(finding: PassportScan.Finding, photo: UIImage?) {
            self.finding = finding
            self.photo = photo
            kept = finding.evidence == .clear
            day = finding.day
        }

        /// The pilot closed the box's photo with what it shows as they want it.
        mutating func review() { (isChecked, isReviewed) = (true, true) }

        /// What the pilot should look at in the box's photo.
        enum Doubt: Equatable {
            /// The box may hold no stamp.
            case faint
            /// The two readers didn't agree on the date.
            case date
            /// Handwriting that makes no date.
            case unclear(String)
        }

        var doubt: Doubt? {
            if isReviewed { return nil }
            let writing = id.isDated && day == nil && finding.day == nil ? finding.dateText : nil
            if finding.evidence == .faint { return writing.map(Doubt.unclear) ?? .faint }
            if let day { return day == finding.day && !finding.dateConfirmed ? .date : nil }
            return writing.map(Doubt.unclear)
        }
    }

    /// What the stamps wait for before they can be added.
    enum Wait { case reading, nothingKept }

    var items: [Item] = []
    /// Photos of a passport page read, whether or not a stamp was found in them.
    private(set) var photosRead = 0
    /// Printed boxes the photos show and no stamp was seen in, in the order they were read.
    var unstamped: [PassportPlace] { seenEmpty.filter { place in !items.contains { $0.id == place } } }
    private var seenEmpty: [PassportPlace] = []
    /// Photos with a stamp in a box that has no printed name.
    private(set) var unnamedStamps = 0
    private(set) var reading: (done: Int, of: Int)?
    /// Photos that could not be loaded or read, and photos in which no box of the passport was seen.
    /// They stay until they are read or left out: an overwrite would remove the stamps on them.
    var failures: Int { unread + withoutPage }
    /// Photos that could not be loaded or read, which may work on another try.
    var unread: Int { failed.count }
    /// Photos in which no box was seen: blurred, dark, or not of a passport page.
    private(set) var withoutPage = 0
    private var failed: [WaitingPhoto] = []

    private let reader: Reader
    private let turner: Turner
    private typealias WaitingPhoto = (photo: Photo, today: CalendarDay)
    @ObservationIgnored private var waiting: [WaitingPhoto] = []
    /// Reads every waiting photo in turn. There is never more than one.
    @ObservationIgnored private var job: Task<Void, Never>?

    init(
        turner: @escaping Turner = { try await PassportReader.upright($0) },
        reader: @escaping Reader = { try await PassportReader.read($0, today: $1) }
    ) {
        self.turner = turner
        self.reader = reader
    }

    var kept: [(place: PassportPlace, day: CalendarDay?)] {
        items.filter(\.kept).map { ($0.finding.place, $0.day) }
    }

    /// An overwrite removes what the photos don't show, so every photo is read before anything is added.
    var wait: Wait? {
        if reading != nil { return .reading }
        return kept.isEmpty ? .nothingKept : nil
    }

    /// Whether closing the scan would lose anything.
    var hasWork: Bool { reading != nil || !items.isEmpty }

    /// Reads these photos after any still waiting.
    func add(_ photos: [Photo], today: CalendarDay) {
        read(photos.map { ($0, today) })
    }

    /// Reads the photos that failed once more, such as after a photo in iCloud was out of reach.
    func retryFailed() {
        let again = failed
        failed = []
        read(again)
    }

    func leaveOutFailed() {
        failed = []
        withoutPage = 0
    }

    private func read(_ photos: [WaitingPhoto]) {
        guard !photos.isEmpty else { return }
        waiting += photos
        reading = (reading?.done ?? 0, (reading?.of ?? 0) + photos.count)
        if job == nil { job = Task { await readWaiting() } }
    }

    /// Stops reading and forgets the photos still waiting.
    func cancel() {
        job?.cancel()
        job = nil
        waiting = []
        reading = nil
    }

    private func readWaiting() async {
        while !waiting.isEmpty {
            let next = waiting.removeFirst()
            let found = try? await Self.read(next.photo, turner: turner, reader: reader, today: next.today)
            // `cancel` has already reset everything, and another job may have started since.
            if Task.isCancelled { return }
            if let found { add(found.page, boxes: found.boxes) } else { failed.append(next) }
            reading?.done += 1
        }
        reading = nil
        job = nil
    }

    /// Loads and reads one photo and cuts out its boxes, then lets the page go.
    @concurrent
    nonisolated private static func read(
        _ photo: Photo, turner: Turner, reader: Reader, today: CalendarDay
    ) async throws -> (page: PassportScan.Page, boxes: [UIImage?]) {
        let image = try await turner(photo())
        try Task.checkCancellation()
        let page = try await reader(image, today)
        return (page, page.findings.map { PassportPhoto.box($0.box, of: image) })
    }

    /// A box seen on two photos keeps the better reading: a clear stamp over a faint one, a date
    /// over none, a date both readers agreed on over one they didn't. One the pilot has checked
    /// stays as it is.
    private func add(_ page: PassportScan.Page, boxes: [UIImage?]) {
        guard !page.findings.isEmpty || !page.empty.isEmpty || page.unnamedStamp else {
            withoutPage += 1
            return
        }
        photosRead += 1
        if page.unnamedStamp { unnamedStamps += 1 }
        seenEmpty += page.empty.filter { !seenEmpty.contains($0) }
        for (finding, photo) in zip(page.findings, boxes) {
            let item = Item(finding: finding, photo: photo)
            guard let i = items.firstIndex(where: { $0.id == item.id }) else {
                items.append(item)
                continue
            }
            let old = items[i].finding
            let better =
                (finding.evidence == .clear && old.evidence == .faint) || (old.day == nil && finding.day != nil)
                || (finding.dateConfirmed && !old.dateConfirmed)
            if better && !items[i].isChecked { items[i] = item }
        }
    }
}
