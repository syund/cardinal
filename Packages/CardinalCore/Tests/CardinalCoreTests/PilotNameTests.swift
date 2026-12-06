// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import XCTest

@testable import CardinalCore

final class PilotNameTests: XCTestCase {
    let book = Logbook(pilots: [Pilot(id: "a", name: "José", at: at(0)), Pilot(id: "b", name: "Dana", at: at(0))])

    func testNamesMatchIgnoringCaseAccentsAndOuterSpaces() {
        XCTAssertTrue(book.isNameTaken(" jose "))
        XCTAssertTrue(book.isNameTaken("DANA"))
        XCTAssertFalse(book.isNameTaken("Dan"))
        XCTAssertFalse(book.isNameTaken("José", except: "a"), "a pilot's own name is not taken")
    }

    func testUnusedNameCountsUp() {
        XCTAssertEqual(book.unusedName("Riley"), "Riley")
        XCTAssertEqual(book.unusedName(" dana "), "dana 2")
        var b = book
        b.pilots.append(Pilot(id: "c", name: "Dana 2", at: at(0)))
        XCTAssertEqual(b.unusedName("Dana"), "Dana 3")
    }
}
