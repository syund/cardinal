// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation
import Testing

@testable import CardinalCore

struct CalendarDayTests {
    let richmond = TimeZone(identifier: "America/New_York")!
    let tokyo = TimeZone(identifier: "Asia/Tokyo")!

    /// 2026-12-02 23:30 in Richmond is already the 3rd in Tokyo.
    let lateEvening = Date(timeIntervalSince1970: 1_796_272_200)

    @Test func dayIsGregorianInTheGivenZone() {
        #expect(CalendarDay(lateEvening, timeZone: richmond).rawValue == "2026-12-02")
        #expect(CalendarDay(lateEvening, timeZone: tokyo).rawValue == "2026-12-03")
    }

    @Test func dateRoundTrips() throws {
        let day = try #require(CalendarDay(rawValue: "2026-02-28"))
        let start = try #require(day.date(in: tokyo))
        #expect(CalendarDay(start, timeZone: tokyo) == day)
        #expect(CalendarDay(start.addingTimeInterval(86_399), timeZone: tokyo) == day)
    }
}
