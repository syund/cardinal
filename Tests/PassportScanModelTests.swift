// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CoreGraphics
import Foundation
import ImageIO
import Synchronization
import Testing
import UniformTypeIdentifiers

@testable import Cardinal
@testable import CardinalCore

/// Reads photos of passport pages into stamps to check. The reader is stood in for: a photo's width
/// says which of the test's pages it shows.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct PassportScanModelTests {
    private let today = CalendarDay(Date(timeIntervalSince1970: 1_800_000_000))
    private static let feb13 = CalendarDay(rawValue: "2022-02-13")
    private static let may1 = CalendarDay(rawValue: "2022-05-01")
    private let charlottesville = PassportPlace.airport("KCHO")
    private let danville = PassportPlace.airport("KDAN")

    private func finding(
        _ place: PassportPlace, _ evidence: PassportScan.Finding.Evidence = .clear, _ day: CalendarDay? = nil,
        written: String? = nil
    ) -> PassportScan.Finding {
        let box = PassportText("", x: 0.25, y: 0.25, width: 0.5, height: 0.5)
        return PassportScan.Finding(
            place: place, evidence: evidence, day: day, dateText: written, dateIsGuess: false, box: box, dateArea: box)
    }

    /// A scan of `pages`, by number from 1, and the numbers read so far.
    private func scan(_ pages: [[PassportScan.Finding]]) -> (model: PassportScanModel, read: ReadLog) {
        let log = ReadLog()
        let model = PassportScanModel(turner: { $0 }) { image, _ in
            log.numbers.withLock { $0.append(image.width) }
            return PassportScan.Page(findings: pages[image.width - 1], empty: [], unnamedStamp: false)
        }
        return (model, log)
    }

    private final class ReadLog: Sendable {
        let numbers = Mutex<[Int]>([])
        var all: [Int] { numbers.withLock { $0 } }
    }

    /// Photo `number`, which opens `started` when its turn comes and then waits for `gate`.
    private func photo(_ number: Int, started: Gate? = nil, after gate: Gate? = nil) -> PassportScanModel.Photo {
        {
            await started?.open()
            await gate?.pass()
            return try blank(width: number, height: 4)
        }
    }

    private func finish(_ model: PassportScanModel) async throws { try await until { model.reading == nil } }

    // MARK: What a later photo changes

    @Test func aBetterPhotoReplacesAReadingThePilotHasNotChecked() async throws {
        let (model, _) = scan([[finding(charlottesville, .faint)], [finding(charlottesville, .clear, Self.feb13)]])
        model.add([photo(1), photo(2)], today: today)
        try await finish(model)
        let item = try #require(model.items.first)
        #expect(model.items.count == 1)
        #expect(item.kept && item.day == Self.feb13)
    }

    enum Edit { case kept, day }

    @Test(arguments: [Edit.kept, .day])
    func aBetterPhotoLeavesWhatThePilotChecked(_ edit: Edit) async throws {
        let (model, _) = scan([[finding(charlottesville, .faint)], [finding(charlottesville, .clear, Self.feb13)]])
        model.add([photo(1)], today: today)
        try await finish(model)
        switch edit {
        case .kept: model.items[0].kept = true
        case .day: model.items[0].day = Self.may1
        }
        let checked = model.items[0]
        model.add([photo(2)], today: today)
        try await finish(model)
        #expect(model.items.count == 1)
        #expect(model.items[0].kept == checked.kept)
        #expect(model.items[0].day == checked.day)
    }

    @Test func onlyWritingThatMakesNoDateIsUnclear() async throws {
        let (model, _) = scan([
            [
                finding(charlottesville, written: "13/45/22"),
                finding(danville, .clear, Self.feb13, written: "2/13/22"),
                finding(.airport("KFYJ"), .faint, written: "14/1/22"), finding(.airport("KRIC"), .faint),
                finding(.flyIn, .faint, written: "13/45/22"),
            ]
        ])
        model.add([photo(1)], today: today)
        try await finish(model)
        #expect(model.items.map(\.doubt) == [.unclear("13/45/22"), .date, .unclear("14/1/22"), .faint, .faint])
        #expect(!model.items[2].kept, "the box may hold no stamp")
        model.items[1].day = nil
        #expect(model.items[1].doubt == nil, "the pilot took the date off")
    }

    // MARK: Reading

    @Test func photosAddedWhileReadingWaitTheirTurn() async throws {
        let (model, read) = scan([
            [finding(charlottesville)], [finding(danville)], [finding(charlottesville)],
        ])
        let gate = Gate()
        model.add([photo(1, after: gate)], today: today)
        model.add([photo(2), photo(3)], today: today)
        #expect(model.reading?.done == 0 && model.reading?.of == 3)
        await gate.open()
        try await finish(model)
        #expect(read.all == [1, 2, 3])
        #expect(model.items.map(\.id) == [charlottesville, danville])
        #expect(model.photosRead == 3)
    }

    @Test func aPhotoThatCannotBeLoadedIsCountedAndTheRestAreRead() async throws {
        let (model, _) = scan([[finding(charlottesville)]])
        model.add([{ throw PassportPhoto.Failure.unreadable }, photo(1)], today: today)
        try await finish(model)
        #expect(model.failures == 1)
        #expect(model.photosRead == 1)
        #expect(model.items.count == 1)
    }

    /// Adding other pages must not make the failure go away: an overwrite would remove its stamps.
    @Test func aFailedPhotoStaysUntilItIsReadOrLeftOut() async throws {
        let (model, _) = scan([[finding(charlottesville)], [finding(danville)]])
        let isReachable = Mutex(false)
        let inICloud: PassportScanModel.Photo = {
            guard isReachable.withLock({ $0 }) else { throw PassportPhoto.Failure.unreadable }
            return try blank(width: 2, height: 4)
        }
        model.add([inICloud], today: today)
        try await finish(model)
        model.add([photo(1)], today: today)
        try await finish(model)
        #expect(model.failures == 1)
        model.retryFailed()
        try await finish(model)
        #expect(model.failures == 1, "it failed again")
        isReachable.withLock { $0 = true }
        model.retryFailed()
        try await finish(model)
        #expect(model.failures == 0)
        #expect(model.items.map(\.id) == [charlottesville, danville])
        model.add([{ throw PassportPhoto.Failure.unreadable }], today: today)
        try await finish(model)
        model.leaveOutFailed()
        #expect(model.failures == 0)
    }

    /// A blurred photo shows no box at all. Nobody has read the stamps on that page.
    @Test func aPhotoWithNoPassportPageIsNotARead() async throws {
        let (model, _) = scan([[finding(charlottesville)], []])
        model.add([photo(1), photo(2)], today: today)
        try await finish(model)
        #expect(model.photosRead == 1)
        #expect(model.failures == 1 && model.withoutPage == 1 && model.unread == 0)
        model.leaveOutFailed()
        #expect(model.failures == 0)
    }

    @Test func cancelStopsReadingAndIsNotAFailure() async throws {
        let (model, read) = scan([[finding(charlottesville)], [finding(charlottesville)], [finding(danville)]])
        let started = Gate()
        let gate = Gate()
        model.add([photo(1, started: started, after: gate), photo(2)], today: today)
        await started.pass()
        model.cancel()
        #expect(model.reading == nil)
        await gate.open()
        model.add([photo(3)], today: today)
        try await finish(model)
        #expect(read.all == [3], "neither the photo loading nor the one waiting is read")
        #expect(model.items.map(\.id) == [danville])
        #expect(model.failures == 0)
    }

    // MARK: Adding and closing

    /// An overwrite removes what the photos don't show, so a page still being read must hold it back.
    @Test func nothingCanBeAddedUntilEveryPhotoIsRead() async throws {
        let (model, _) = scan([[finding(charlottesville)], []])
        #expect(model.wait == .nothingKept)
        #expect(!model.hasWork, "an empty scan closes with a swipe")
        model.add([photo(1)], today: today)
        #expect(model.hasWork)
        try await finish(model)
        #expect(model.wait == nil)
        let gate = Gate()
        model.add([photo(2, after: gate)], today: today)
        #expect(model.wait == .reading)
        await gate.open()
        try await finish(model)
        #expect(model.wait == nil)
        #expect(model.hasWork, "stamps found are lost by closing")
        model.items[0].kept = false
        #expect(model.wait == .nothingKept)
    }

    // MARK: Photos

    /// The picture of a box is small, and does not keep the page it came from in memory.
    @Test func thePageIsLetGoOnceItsBoxesAreCutOut() async throws {
        let freed = Freed()
        let found = finding(charlottesville)
        let model = PassportScanModel(turner: { $0 }) { _, _ in
            PassportScan.Page(findings: [found], empty: [], unnamedStamp: false)
        }
        model.add([{ try page(width: 4000, height: 3000, freed: freed) }], today: today)
        try await finish(model)
        let picture = try #require(model.items.first?.photo?.cgImage)
        #expect(picture.width == 1200 && picture.height == 900)
        try await until { freed.flag.withLock { $0 } }
    }

    @Test func aPhotoTakenSidewaysIsTurnedUpright() async throws {
        let data = NSMutableData()
        let file = try #require(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        let turned = [kCGImagePropertyOrientation: CGImagePropertyOrientation.right.rawValue] as CFDictionary
        CGImageDestinationAddImage(file, try blank(width: 40, height: 30), turned)
        try #require(CGImageDestinationFinalize(file))
        let image = try await PassportPhoto.upright(data as Data)
        #expect(image.width == 30 && image.height == 40)
    }

    @Test func aFileThatIsNotAPhotoIsUnreadable() async {
        await #expect(throws: PassportPhoto.Failure.unreadable) { try await PassportPhoto.upright(Data("no".utf8)) }
    }
}

/// Set once a page's pixels are freed.
private final class Freed: Sendable {
    let flag = Mutex(false)
}

private func blank(width: Int, height: Int) throws -> CGImage {
    let context = try #require(
        CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    return try #require(context.makeImage())
}

/// A blank page that sets `freed` when its pixels go.
private func page(width: Int, height: Int, freed: Freed) throws -> CGImage {
    let bytes = width * height * 4
    let pixels = UnsafeMutableRawPointer.allocate(byteCount: bytes, alignment: 16)
    pixels.initializeMemory(as: UInt8.self, repeating: 255, count: bytes)
    let provider = try #require(
        CGDataProvider(dataInfo: Unmanaged.passRetained(freed).toOpaque(), data: pixels, size: bytes) { info, data, _ in
            data.deallocate()
            if let info { Unmanaged<Freed>.fromOpaque(info).takeRetainedValue().flag.withLock { $0 = true } }
        })
    return try #require(
        CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: provider,
            decode: nil, shouldInterpolate: false, intent: .defaultIntent))
}
