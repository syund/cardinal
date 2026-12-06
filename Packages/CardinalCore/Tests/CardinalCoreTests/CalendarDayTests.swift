// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import XCTest

@testable import CardinalCore

final class CalendarDayTests: XCTestCase {
    let richmond = TimeZone(identifier: "America/New_York")!
    let tokyo = TimeZone(identifier: "Asia/Tokyo")!

    /// 2026-12-02 23:30 in Richmond is already the 3rd in Tokyo.
    let lateEvening = Date(timeIntervalSince1970: 1_796_272_200)

    func testDayIsGregorianInTheGivenZone() {
        XCTAssertEqual(CalendarDay(lateEvening, timeZone: richmond).rawValue, "2026-12-02")
        XCTAssertEqual(CalendarDay(lateEvening, timeZone: tokyo).rawValue, "2026-12-03")
    }

    func testDateRoundTrips() throws {
        let day = try XCTUnwrap(CalendarDay(rawValue: "2026-02-28"))
        let start = try XCTUnwrap(day.date(in: tokyo))
        XCTAssertEqual(CalendarDay(start, timeZone: tokyo), day)
        XCTAssertEqual(CalendarDay(start.addingTimeInterval(86_399), timeZone: tokyo), day)
    }
}
