// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation

/// How the plan writes times and fuel.
enum PlanFormat {
    /// "1:05" for 65 minutes.
    static func hoursMinutes(_ minutes: Double) -> String {
        Duration.seconds(Int(minutes.rounded()) * 60).formatted(.time(pattern: .hourMinute))
    }

    /// "12.4", in the reader's own decimal separator.
    static func gallons(_ gallons: Double) -> String {
        gallons.formatted(.number.precision(.fractionLength(1)))
    }
}
