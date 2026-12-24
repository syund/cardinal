// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// Airports stamped, on the way to Bronze (25), Silver (50) and Gold (all).
struct LevelRail: View {
    @Environment(\.palette) private var palette
    @Environment(\.horizontalSizeClass) private var sizeClass
    let status: LevelStatus

    /// Room to spare on a wide screen goes to larger type, not wider gaps.
    private var detail: Font { sizeClass == .regular ? .subheadline : .caption }
    /// One box for every mark, so the seals line up.
    @ScaledMetric(relativeTo: .caption) private var iconSide: CGFloat = 18

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // The level goes under the count where the text is too large for one line.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    count
                    Spacer()
                    reached
                }
                VStack(alignment: .leading, spacing: 4) {
                    count
                    reached
                }
            }
            GeometryReader { g in
                // Square-ended so the level ticks, Gold's at the very end, sit inside the bar.
                // A card-colored gap on each side keeps a tick visible on the fill in every theme.
                ZStack(alignment: .leading) {
                    Rectangle().fill(palette.outline.opacity(0.4))
                    Rectangle().fill(palette.accent)
                        .frame(width: g.size.width * min(1, Double(status.airports) / Double(status.totalAirports)))
                    ForEach(Level.allCases, id: \.self) { level in
                        let x =
                            g.size.width * Double(level.requiredAirports(total: status.totalAirports))
                            / Double(status.totalAirports)
                        Rectangle().fill(palette.medal(level)).frame(width: 3)
                            .padding(.horizontal, 2).background(palette.card)
                            .offset(x: min(g.size.width - 5, max(0, x - 3.5)))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 2))
            }.frame(height: 10)
            levels.font(detail)
        }
        // The list starts a row's divider at its last text, here at the far end of the levels.
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("level-rail")
    }

    private var count: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("\(status.airports)").font(.system(.largeTitle, design: .rounded, weight: .bold))
                .foregroundStyle(palette.accent)
            Text("of \(status.totalAirports) airports").foregroundStyle(palette.inkSecondary)
        }
    }

    @ViewBuilder private var reached: some View {
        if let level = status.level {
            Label(level.title, systemImage: "checkmark.seal.fill")
                .font(.headline).foregroundStyle(palette.medal(level))
        }
    }

    /// Side by side; one under another where the text is too large for that.
    private var levels: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                ForEach(Level.allCases, id: \.self) { level in
                    mark(level)
                    if level != Level.allCases.last { Spacer(minLength: 12) }
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Level.allCases, id: \.self) { mark($0) }
            }
        }
    }

    private func mark(_ level: Level) -> some View {
        HStack(spacing: 6) {
            Image(systemName: status.reached(level) ? "checkmark.seal.fill" : "seal")
                .foregroundStyle(palette.medal(level))
                .frame(width: iconSide, height: iconSide)
                .accessibilityLabel(status.reached(level) ? "Reached" : "Not reached")
            Text(level.title).fontWeight(.semibold)
            Text("\(level.requiredAirports(total: status.totalAirports))").foregroundStyle(palette.inkSecondary)
                .accessibilityLabel("\(level.requiredAirports(total: status.totalAirports)) airports")
        }
    }
}

extension Level {
    var title: String {
        switch self {
        case .bronze: String(localized: "Bronze")
        case .silver: String(localized: "Silver")
        case .gold: String(localized: "Gold")
        }
    }
}
