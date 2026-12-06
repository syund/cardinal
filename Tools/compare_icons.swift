// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

// Compares the pixels of the app icon images in two builds. Tools/app_manifest.py uses it for the
// images the asset compiler renders from Icon Composer files, which can differ by a level or two
// between Macs. Prints one line per image, "MAX_LEVELS PIXELS_CHANGED LABEL": the largest
// difference in any color channel, out of 255, and how many pixels differ at all.
//
// Usage: xcrun swift Tools/compare_icons.swift A.car B.car NAME...   images with these names
//        xcrun swift Tools/compare_icons.swift A.png B.png             two image files

import CoreGraphics
import Foundation
import ImageIO

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("compare_icons: \(message)\n".utf8))
    exit(1)
}

/// Each image's pixels as 8-bit sRGB with premultiplied alpha, so two images compare the same way
/// whatever their stored format.
func pixels(_ image: CGImage) -> [UInt8] {
    var data = [UInt8](repeating: 0, count: image.width * image.height * 4)
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
        let context = CGContext(
            data: &data, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: image.width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { fail("can't draw a \(image.width)x\(image.height) image") }
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return data
}

/// The largest channel difference and the number of pixels that differ; nil if the sizes differ.
func difference(_ a: CGImage, _ b: CGImage) -> (levels: Int, pixels: Int)? {
    guard a.width == b.width, a.height == b.height else { return nil }
    let pa = pixels(a), pb = pixels(b)
    var levels = 0, changed = 0
    for pixel in stride(from: 0, to: pa.count, by: 4) {
        var most = 0
        for channel in pixel..<(pixel + 4) { most = max(most, abs(Int(pa[channel]) - Int(pb[channel]))) }
        if most > 0 { changed += 1; levels = max(levels, most) }
    }
    return (levels, changed)
}

/// The images with the given names in an asset catalog, by size, scale, idiom and appearance.
func catalogImages(_ path: String, _ names: ArraySlice<String>) -> [String: [CGImage]] {
    guard dlopen("/System/Library/PrivateFrameworks/CoreUI.framework/CoreUI", RTLD_NOW) != nil,
        let catalogClass = NSClassFromString("CUICatalog") as? NSObject.Type
    else { fail("CoreUI, which reads asset catalogs, is not available") }
    let catalog =
        catalogClass.perform(NSSelectorFromString("alloc")).takeUnretainedValue()
        .perform(NSSelectorFromString("initWithURL:error:"), with: URL(fileURLWithPath: path), with: nil)
        .takeUnretainedValue() as! NSObject
    var found: [String: [CGImage]] = [:]
    for name in names {
        let images = catalog.perform(NSSelectorFromString("imagesWithName:"), with: name)?.takeUnretainedValue()
        for image in images as? [NSObject] ?? [] where image.responds(to: NSSelectorFromString("_rendition")) {
            guard let rendition = image.value(forKey: "_rendition") as? NSObject,
                let unsliced = rendition.perform(NSSelectorFromString("unslicedImage"))?.takeUnretainedValue()
            else { continue }
            let key = ["size", "scale", "idiom", "appearance"].map {
                image.responds(to: NSSelectorFromString($0)) ? "\(image.value(forKey: $0) ?? "-")" : "-"
            }
            found["\(name) \(key.joined(separator: " "))", default: []].append(unsliced as! CGImage)
        }
    }
    return found
}

func fileImage(_ path: String) -> CGImage {
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
        let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { fail("can't read the image \(path)") }
    return image
}

let arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count >= 2 else {
    fail("usage: xcrun swift Tools/compare_icons.swift A.car B.car NAME... | A.png B.png")
}
var lines: [String] = []
if arguments[0].hasSuffix(".car") {
    guard arguments.count >= 3 else { fail("name the images to compare") }
    let a = catalogImages(arguments[0], arguments[2...]), b = catalogImages(arguments[1], arguments[2...])
    guard !a.isEmpty else { fail("no images named \(arguments[2...].joined(separator: " "))") }
    guard Set(a.keys) == Set(b.keys) else { fail("the two catalogs hold different images") }
    for (key, imagesA) in a {
        // Images that share a key are paired with their closest match.
        var imagesB = b[key]!
        guard imagesA.count == imagesB.count else { fail("the two catalogs hold different images for \(key)") }
        for image in imagesA {
            let scored = imagesB.enumerated().compactMap { i, other in difference(image, other).map { (i, $0) } }
            guard let best = scored.min(by: { ($0.1.levels, $0.1.pixels) < ($1.1.levels, $1.1.pixels) }) else {
                fail("the images for \(key) differ in size")
            }
            imagesB.remove(at: best.0)
            lines.append("\(best.1.levels) \(best.1.pixels) \(key)")
        }
    }
} else {
    guard let d = difference(fileImage(arguments[0]), fileImage(arguments[1])) else {
        fail("\(arguments[0]) and \(arguments[1]) differ in size")
    }
    lines.append("\(d.levels) \(d.pixels) \((arguments[0] as NSString).lastPathComponent)")
}
print(lines.sorted().joined(separator: "\n"))
