// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// The fields and museums the plan reaches by car.
struct GroundNote: View {
    @Environment(\.palette) private var palette
    let report: PlanReport

    var body: some View {
        let byCar = report.driveAirports.map(\.id) + report.driveMuseums.map(\.museum.name)
        if !byCar.isEmpty {
            IconText("By car: \(byCar.formatted(.list(type: .and)))", icon: "car.fill")
                .font(.caption).foregroundStyle(palette.secondary)
        }
    }
}
