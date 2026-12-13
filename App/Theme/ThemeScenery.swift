// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI

/// The illustration behind the top of each screen. Blue Ridge Dusk gets layered ridgelines and
/// haze; the others get a quieter treatment in their own palette.
///
/// `horizon` is where the scenery ends and the content starts. It is the same on every screen, so
/// the scene holds still when you switch tabs, and no row ever scrolls over it.
struct ThemeScenery: View {
    let theme: AppTheme
    var horizon: CGFloat = 200

    /// How far above the horizon the scenery fades into the page color.
    static let band: CGFloat = 28
    /// How tall the ridgelines stand. Their ground meets the horizon.
    static let ridgeSpan: CGFloat = 128

    var body: some View {
        ZStack(alignment: .bottom) {
            switch theme {
            case .blueRidgeDusk:
                // The sky runs all the way down behind the ridges, brightest near the far crest, so
                // every dip between peaks shows glow and no edge of the sky can show.
                let glow = max(0.01, min(1, (horizon - Self.ridgeSpan * 0.6) / max(1, horizon)))
                LinearGradient(
                    stops: [
                        .init(color: Color(hex: 0x14213A), location: 0),
                        .init(color: Color(hex: 0x5B4A78), location: glow * 0.5),
                        .init(color: Color(hex: 0xE9A96A), location: glow),
                        .init(color: Color(hex: 0xF4B26A), location: 1),
                    ],
                    startPoint: .top, endPoint: .bottom)
                ZStack {
                    Ridge(base: 0.30, amplitude: 0.16, phase: 0.4, span: Self.ridgeSpan).fill(Color(hex: 0x28335C))
                    Ridge(base: 0.55, amplitude: 0.13, phase: 2.0, span: Self.ridgeSpan).fill(Color(hex: 0x1E2850))
                    Ridge(base: 0.80, amplitude: 0.10, phase: 3.3, span: Self.ridgeSpan).fill(Color(hex: 0x14213A))
                }
                .frame(height: Self.ridgeSpan)
            case .chesapeakeNight:
                LinearGradient(
                    colors: [Color(hex: 0x16405C), Color(hex: 0x0E2433)], startPoint: .top, endPoint: .bottom)
                Ridge(base: 0.55, amplitude: 0.08, phase: 1.1, span: Self.ridgeSpan).fill(
                    Color(hex: 0x3FA7A0).opacity(0.3)
                )
                .frame(height: Self.ridgeSpan)
            case .sectional:
                Color(hex: 0xF2ECD9)
                ChartScene()
            case .cardinalDogwood:
                LinearGradient(
                    colors: [Color(hex: 0xB3122E).opacity(0.16), Color(hex: 0xB3122E).opacity(0.05)],
                    startPoint: .top, endPoint: .bottom)
            }
        }
        .frame(height: max(0, horizon))
        .mask {
            LinearGradient(
                stops: [
                    .init(color: .black, location: 0),
                    .init(color: .black, location: max(0, 1 - Self.band / max(1, horizon))),
                    .init(color: .clear, location: 1),
                ],
                startPoint: .top, endPoint: .bottom)
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct Ridge: Shape {
    let base: Double, amplitude: Double, phase: Double
    /// The height the wave is scaled to, measured from the top of the shape. Below it the shape is solid.
    let span: Double
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: rect.maxY))
        for x in stride(from: 0.0, through: rect.width, by: 6) {
            let t = x / rect.width
            let y = base + amplitude * sin(t * 5.2 + phase) + amplitude * 0.45 * sin(t * 11.3 + phase * 2)
            p.addLine(to: CGPoint(x: x, y: y * span))
        }
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// Sectional's chart: terrain, an even grid, and Class C airspace's 5 and 10 mile rings centered
/// on the top right corner, so that a quarter of each shows.
private struct ChartScene: View {
    var body: some View {
        ZStack {
            // A phone held upright has its own drawing. Anything wider has a panorama. Both hang from
            // the top, so the ridge line stays behind the title however tall the band is.
            GeometryReader { g in
                Image(g.size.width > 500 ? .sectionalTerrainWide : .sectionalTerrain)
                    .resizable()
                    .scaledToFill()
                    .frame(width: g.size.width, height: g.size.height, alignment: .top)
            }
            GridLines().stroke(Color(hex: 0x1F5FA8).opacity(0.12), lineWidth: 2.0 / 3)
            AirspaceRings().stroke(Color(hex: 0xA3166F).opacity(0.45), lineWidth: 1.5)
        }
    }
}

/// Squares, cut off by the same amount at both sides.
private struct GridLines: Shape {
    func path(in rect: CGRect) -> Path {
        let cell: CGFloat = 32
        var p = Path()
        for x in stride(from: rect.width.truncatingRemainder(dividingBy: cell) / 2, through: rect.width, by: cell) {
            p.move(to: CGPoint(x: x, y: 0))
            p.addLine(to: CGPoint(x: x, y: rect.height))
        }
        for y in stride(from: cell, through: rect.height, by: cell) {
            p.move(to: CGPoint(x: 0, y: y))
            p.addLine(to: CGPoint(x: rect.width, y: y))
        }
        return p
    }
}

private struct AirspaceRings: Shape {
    func path(in rect: CGRect) -> Path {
        let outer: CGFloat = 134
        var p = Path()
        for radius in [outer / 2, outer] {
            p.addEllipse(
                in: CGRect(x: rect.maxX - radius, y: rect.minY - radius, width: radius * 2, height: radius * 2))
        }
        return p
    }
}
