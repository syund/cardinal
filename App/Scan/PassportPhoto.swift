// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import ImageIO
import UIKit

/// Gets photos of passport pages ready to read, and cuts the boxes out of them. A page is tens of
/// megabytes once decoded, so all of it happens off the main actor.
enum PassportPhoto {
    enum Failure: Error { case unreadable }

    /// The longest side Vision needs, in pixels.
    private static let longestPage = 6000.0
    /// The longest side a box is shown at, in pixels.
    private static let longestBox = 1200.0

    /// A photo's file, decoded the right way up.
    @concurrent
    static func upright(_ data: Data) async throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: longestPage,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw Failure.unreadable }
        return image
    }

    /// A photo from the camera, drawn the right way up.
    @concurrent
    static func upright(_ image: UIImage) async throws -> CGImage {
        guard let drawn = draw(image, longest: longestPage).cgImage else { throw Failure.unreadable }
        return drawn
    }

    /// The page turned clockwise.
    static func turned(_ image: CGImage, quarterTurns: Int) throws -> CGImage {
        let orientation: UIImage.Orientation = [.up, .right, .down, .left][quarterTurns % 4]
        let page = UIImage(cgImage: image, scale: 1, orientation: orientation)
        guard let drawn = draw(page, longest: longestPage).cgImage else { throw Failure.unreadable }
        return drawn
    }

    /// A box cut from its page, for the pilot to check. It is compressed: a `CGImage` cropped from
    /// the page would keep the whole page in memory.
    static func box(_ box: PassportText, of page: CGImage) -> UIImage? {
        let w = Double(page.width)
        let h = Double(page.height)
        let rect = CGRect(x: box.x * w, y: (1 - box.y - box.height) * h, width: box.width * w, height: box.height * h)
            .intersection(CGRect(x: 0, y: 0, width: w, height: h))
        guard !rect.isEmpty, let cut = page.cropping(to: rect) else { return nil }
        return draw(UIImage(cgImage: cut), longest: longestBox).jpegData(compressionQuality: 0.85)
            .flatMap(UIImage.init(data:))
    }

    private static func draw(_ image: UIImage, longest: Double) -> UIImage {
        let scale = min(1, longest / max(image.size.width, image.size.height, 1))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
