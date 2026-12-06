// swift-tools-version: 6.0
// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import PackageDescription

let package = Package(
    name: "CardinalCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "CardinalCore", targets: ["CardinalCore"])],
    targets: [
        .target(name: "CardinalCore", resources: [.process("Resources")]),
        .testTarget(
            name: "CardinalCoreTests",
            dependencies: ["CardinalCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
