// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import Testing
import UIKit

@testable import Cardinal

/// Reads a drawn passport page with the device's own text recognition, one photo at a time: it is slow
/// on a busy simulator.
@Suite(.serialized, .timeLimit(.minutes(3)))
struct PassportReaderTests {
    /// Four boxes in two rows. Leesburg, at the top left, holds a stamp and its date.
    @MainActor
    private func page() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 1500), format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1200, height: 1500))
            func write(_ text: String, _ x: Double, _ y: Double, size: Double) {
                (text as NSString).draw(
                    at: CGPoint(x: x, y: y), withAttributes: [.font: UIFont.systemFont(ofSize: size)])
            }
            for (name, x, y) in [
                ("Leesburg Executive", 80.0, 80.0), ("Lonesome Pine", 680, 80), ("Manassas Regional", 80, 800),
                ("Middle Peninsula", 680, 800),
            ] {
                write(name, x, y, size: 44)
                write("Date", x + 20, y + 560, size: 34)
            }
            write("AMBASSADORS", 100, 330, size: 52)
            write("5/1/2022", 220, 635, size: 48)
        }
    }

    @Test(arguments: [UIImage.Orientation.up, .right, .down, .left])
    @MainActor
    func aPageReadsTheSameWhicheverWayItWasPhotographed(_ way: UIImage.Orientation) async throws {
        let drawn = try #require(page().cgImage)
        let photo = try await PassportPhoto.upright(UIImage(cgImage: drawn, scale: 1, orientation: way))
        let today = CalendarDay(rawValue: "2026-12-17")!
        let read = try await PassportReader.read(try await PassportReader.upright(photo), today: today)
        #expect(read.findings.map(\.place) == [.airport("KJYO")])
        #expect(read.findings.first?.day == CalendarDay(rawValue: "2022-05-01"))
        #expect(Set(read.empty) == [.airport("KLNP"), .airport("KHEF"), .airport("KFYJ")])
    }
}
