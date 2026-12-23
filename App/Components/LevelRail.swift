// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// Progress toward Bronze (25), Silver (50), and Gold (all), plus the requirements every level shares.
struct LevelRail: View {
    @Environment(\.palette) private var palette
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    let status: LevelStatus

    /// Room to spare on a wide screen goes to larger type, not wider gaps.
    private var detail: Font { sizeClass == .regular ? .subheadline : .caption }
    /// One box for every mark, so seals and circles give the rows on both sides the same height.
    @ScaledMetric(relativeTo: .caption) private var iconSide: CGFloat = 18

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(status.airports)").font(.system(.largeTitle, design: .rounded, weight: .bold)).foregroundStyle(
                    palette.accent)
                Text("of \(status.totalAirports) airports").foregroundStyle(palette.inkSecondary)
                Spacer()
                if let level = status.level {
                    Label(level.title, systemImage: "checkmark.seal.fill")
                        .font(.headline).foregroundStyle(palette.medal(level))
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
            levels.fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: !typeSize.isAccessibilitySize)
            // Below a line, after every level: what all three need besides airports.
            Rectangle().fill(palette.hairline).frame(height: 1)
            FlowLayout(spacing: 14, lineSpacing: 6) {
                ForEach(shared.indices, id: \.self) { mark(shared[$0].text, done: shared[$0].done) }
            }
            .font(detail)
        }
        // The list starts a row's divider at its last text, here at the far end of a line of marks.
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("level-rail")
    }

    private var levels: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Level.allCases, id: \.self) { level in
                let need = level.requiredAirports(total: status.totalAirports)
                // At accessibility text sizes the airport count goes under the level's name.
                let row =
                    typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 6))
                row {
                    HStack(spacing: 6) {
                        Image(systemName: status.reached(level) ? "checkmark.seal.fill" : "seal")
                            .foregroundStyle(palette.medal(level))
                            .frame(width: iconSide, height: iconSide)
                            .accessibilityLabel(status.reached(level) ? "Reached" : "Not reached")
                        Text(level.title).fontWeight(.semibold)
                    }
                    if !typeSize.isAccessibilitySize { Spacer(minLength: 12) }
                    mark("\(need) airports", done: status.airports >= need)
                }
            }
        }
        .font(detail)
    }

    private var museumsDone: Int { min(status.museums, Level.requiredMuseums) }
    private var shared: [(text: LocalizedStringKey, done: Bool)] {
        [
            ("\(museumsDone) of \(Level.requiredMuseums) museums", museumsDone == Level.requiredMuseums),
            ("Safety seminar", status.hasSeminar),
            ("Fly-in", status.hasFlyIn),
        ]
    }

    private func mark(_ text: LocalizedStringKey, done: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(done ? palette.accent : palette.outline)
                .frame(width: iconSide, height: iconSide)
                .accessibilityLabel(done ? "Done" : "Not done")
            Text(text).foregroundStyle(done ? palette.ink : palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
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
