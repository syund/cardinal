// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// When the pilot leaves. It starts the winds: nothing is fetched without one.
struct DepartureRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette

    var body: some View {
        if let departure = model.departure {
            DatePicker(
                "Departure time", selection: Binding(get: { departure }, set: { model.setDeparture($0) }),
                in: model.now..., displayedComponents: [.date, .hourAndMinute]
            )
            .frame(minHeight: 44)
            .accessibilityIdentifier("plan-departure")
            Button("Remove Departure Time") { model.setDeparture(nil) }
                .accessibilityIdentifier("plan-departure-remove")
        } else {
            Button {
                model.setDeparture(nextQuarterHour)
            } label: {
                HStack {
                    Text("Departure time").foregroundStyle(palette.ink)
                    Spacer()
                    Text("Not set").foregroundStyle(palette.inkSecondary)
                    Image(systemName: "plus.circle").foregroundStyle(palette.accent)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .accessibilityIdentifier("plan-departure-add")
            .accessibilityHint("Adds a date and time, which plans the trip with forecast winds")
        }
    }

    private var nextQuarterHour: Date {
        Date(timeIntervalSince1970: ((model.now.timeIntervalSince1970 / 900).rounded(.down) + 1) * 900)
    }
}

/// What happened to the winds, in a line under the trip's speed and timing. It is status, not an
/// alert: the plan is already on screen without wind and changes when the forecast arrives.
struct WindStatusRow: View {
    @Environment(AppModel.self) private var model
    @Environment(UnitSettings.self) private var units
    @Environment(\.palette) private var palette

    var body: some View {
        if model.departure != nil {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if model.windStatus == .loading {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "wind").imageScale(.small)
                    }
                    Text(message).accessibilityIdentifier("wind-status")
                }
                .font(.caption).foregroundStyle(palette.inkSecondary)
                if model.windStatus.canRetry {
                    Button("Try Again") { Task { await model.updateWinds(force: true) } }
                        .font(.caption).accessibilityIdentifier("wind-retry")
                }
            }
        }
    }

    private var message: String {
        let altitude = model.planOptions.cruise.map(units.altitudes) ?? ""
        switch model.windStatus {
        case .off: return ""
        case .needsAltitude: return String(localized: "Set a cruising altitude to plan with winds.")
        case .beyondForecast:
            return String(
                localized: "Winds are forecast \(WindRequest.horizonHours / 24) days ahead. Planned with no wind.")
        case .loading: return String(localized: "Getting winds…")
        case .ready(let fetched):
            return String(localized: "Winds at \(altitude). NOAA forecast, got \(time(fetched)).") + forecastEnd
        case .savedCopy(let fetched):
            return String(localized: "Couldn't get new winds. Using the forecast from \(time(fetched)).") + forecastEnd
        case .offline: return String(localized: "Offline. Planned with no wind.")
        case .failed: return String(localized: "Couldn't get winds. Planned with no wind.")
        }
    }

    /// Where in the trip the forecast stops, when it does.
    private var forecastEnd: String {
        for day in model.planReport?.days ?? [] {
            switch day.wind {
            case .notPlanned, .used: continue
            case .partly: return " " + String(localized: "It ends during day \(day.number).")
            case .beyondForecast: return " " + String(localized: "Day \(day.number) on has no wind forecast.")
            }
        }
        return ""
    }

    private func time(_ date: Date) -> String { date.formatted(.dateTime.weekday(.abbreviated).hour().minute()) }
}
