// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Testing

@testable import CardinalCore

struct PilotNameTests {
    let book = Logbook(pilots: [Pilot(id: "a", name: "José", at: at(0)), Pilot(id: "b", name: "Dana", at: at(0))])

    @Test func namesMatchIgnoringCaseAccentsAndOuterSpaces() {
        #expect(book.isNameTaken(" jose "))
        #expect(book.isNameTaken("DANA"))
        #expect(book.isNameTaken("Dan") == false)
        #expect(book.isNameTaken("José", except: "a") == false, "a pilot's own name is not taken")
    }

    @Test func unusedNameCountsUp() {
        #expect(book.unusedName("Riley") == "Riley")
        #expect(book.unusedName(" dana ") == "dana 2")
        var b = book
        b.pilots.append(Pilot(id: "c", name: "Dana 2", at: at(0)))
        #expect(b.unusedName("Dana") == "Dana 3")
    }
}
