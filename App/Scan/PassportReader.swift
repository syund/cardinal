// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import CoreGraphics
import Foundation
import Vision

/// Reads photos of passport pages with Vision's text recognition, which runs on the device:
/// no photo or text leaves it. `PassportScan` decides what the text means.
enum PassportReader {
    /// Reads one photo, `image`, which `upright` turned the right way up: the whole page, then each date again from a close crop, where Vision
    /// reads handwriting better, then each box by the on-device model as a second reader
    /// (`PassportDateChecker`). Cancelling the task stops it before the next box.
    static func read(_ image: CGImage, today: CalendarDay) async throws -> PassportScan.Page {
        var page = PassportScan.read(try await lines(in: image), today: today)
        for i in page.findings.indices {
            // The second reader takes seconds a box, so a scan the pilot closed stops here.
            try Task.checkCancellation()
            let area = page.findings[i].dateArea
            let crop = try await lines(
                in: image,
                region: NormalizedRect(x: area.x, y: area.y, width: area.width, height: area.height))
            page.findings[i] = PassportScan.reread(page.findings[i], crop: crop, today: today)
            if let box = boxWithDate(page.findings[i].box, in: image) {
                let second = await PassportDateChecker.read(box)
                page.findings[i] = PassportScan.confirm(page.findings[i], secondReading: second, today: today)
            }
        }
        return page
    }

    /// The box from its printed name down past its date line, where the date may be written.
    private static func boxWithDate(_ box: PassportText, in image: CGImage) -> CGImage? {
        let w = Double(image.width)
        let h = Double(image.height)
        let bottom = max(0, box.y - 0.04)
        let rect = CGRect(
            x: box.x * w, y: (1 - box.y - box.height) * h, width: box.width * w,
            height: (box.y + box.height - bottom) * h
        )
        .intersection(CGRect(x: 0, y: 0, width: w, height: h))
        return rect.isEmpty ? nil : image.cropping(to: rect)
    }

    /// The photo turned so its text reads left to right. A photo taken from above has no reliable way
    /// up of its own, and a page read on its side gives stamps to the wrong boxes.
    static func upright(_ image: CGImage) async throws -> CGImage {
        let w = Double(image.width)
        let h = Double(image.height)
        let turns = PassportScan.quarterTurns(
            try await observations(in: image).map { line in
                (
                    dx: (line.topRight.x - line.topLeft.x) * w, dy: (line.topRight.y - line.topLeft.y) * h,
                    letters: line.topCandidates(1).first?.string.count ?? 0
                )
            })
        return turns == 0 ? image : try PassportPhoto.turned(image, quarterTurns: turns)
    }

    private static func lines(in image: CGImage, region: NormalizedRect? = nil) async throws -> [PassportText] {
        try await observations(in: image, region: region).compactMap { observation in
            guard let best = observation.topCandidates(1).first else { return nil }
            let box = observation.boundingBox
            return PassportText(
                best.string, confidence: Double(best.confidence), x: box.origin.x, y: box.origin.y,
                width: box.width, height: box.height)
        }
    }

    private static func observations(
        in image: CGImage, region: NormalizedRect? = nil
    ) async throws -> [RecognizedTextObservation] {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        // Dates and airport names are not words; correction turns "12124" into nonsense.
        request.usesLanguageCorrection = false
        request.recognitionLanguages = [Locale.Language(identifier: "en-US")]
        if let region { request.regionOfInterest = region }
        return try await request.perform(on: image)
    }
}
