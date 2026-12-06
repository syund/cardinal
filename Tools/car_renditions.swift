// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

// Prints the SHA-256 of the stored data of each image with the given names in an Assets.car,
// one line per image, with the image's name field blanked. Tools/app_manifest.py uses it for the
// app icon images, whose names the asset compiler randomizes. Only stored bytes are read, never
// rendered. CoreUI, the macOS framework that reads asset catalogs, has no public API for this.
//
// Usage: xcrun swift Tools/car_renditions.swift Assets.car NAME...

import CryptoKit
import Foundation

/// Where a rendition's name sits in its stored header ("ISTC" CSI header).
let nameField = 40..<168

let arguments = CommandLine.arguments
guard arguments.count >= 3, dlopen("/System/Library/PrivateFrameworks/CoreUI.framework/CoreUI", RTLD_NOW) != nil,
    let catalogClass = NSClassFromString("CUICatalog") as? NSObject.Type
else {
    FileHandle.standardError.write(Data("usage: xcrun swift Tools/car_renditions.swift Assets.car NAME...\n".utf8))
    exit(1)
}

let catalog =
    catalogClass.perform(NSSelectorFromString("alloc")).takeUnretainedValue()
    .perform(NSSelectorFromString("initWithURL:error:"), with: URL(fileURLWithPath: arguments[1]), with: nil)
    .takeUnretainedValue() as! NSObject

var lines: [String] = []
for name in arguments.dropFirst(2) {
    let images = catalog.perform(NSSelectorFromString("imagesWithName:"), with: name)?.takeUnretainedValue()
    for image in images as? [NSObject] ?? [] where image.responds(to: NSSelectorFromString("_rendition")) {
        guard let rendition = image.value(forKey: "_rendition") as? NSObject,
            var data = rendition.value(forKey: "srcData") as? Data, data.count >= nameField.upperBound,
            data.prefix(4) == Data("ISTC".utf8)
        else { continue }
        data.replaceSubrange(nameField, with: Data(count: nameField.count))
        let key = ["size", "scale", "idiom", "appearance"].map {
            image.responds(to: NSSelectorFromString($0)) ? "\(image.value(forKey: $0) ?? "-")" : "-"
        }
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        lines.append("\(digest)  \(name) \(key.joined(separator: " "))")
    }
}
guard !lines.isEmpty else {
    FileHandle.standardError.write(Data("car_renditions: no images named \(arguments.dropFirst(2))\n".utf8))
    exit(1)
}
print(lines.sorted().joined(separator: "\n"))
