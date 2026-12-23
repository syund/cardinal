// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

struct Palette: Equatable {
    let background: Color
    let card: Color
    let ink: Color
    let inkSecondary: Color
    let accent: Color
    let secondary: Color
    /// A caution the pilot should read before relying on a plan. Text, so it meets the same contrast as `ink`.
    let warning: Color
    /// Something that blocks the pilot from going on, such as a name already used. Text.
    let error: Color
    let onAccent: Color
    /// Dividers only. Too faint for anything a person has to see.
    let hairline: Color
    /// Rings, ticks and other marks that carry meaning; at least 3:1 against `card`.
    let outline: Color
    /// Bronze, silver and gold, shaded to sit with the theme; marks, so at least 3:1 against `card`.
    let bronze: Color
    let silver: Color
    let gold: Color

    func medal(_ level: Level) -> Color {
        switch level {
        case .bronze: bronze
        case .silver: silver
        case .gold: gold
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255)
    }
}

enum AppTheme: String, CaseIterable, Identifiable {
    case cardinalDogwood, chesapeakeNight, blueRidgeDusk, sectional

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cardinalDogwood: "Cardinal & Dogwood"
        case .chesapeakeNight: "Chesapeake Night"
        case .blueRidgeDusk: "Blue Ridge Dusk"
        case .sectional: "Sectional"
        }
    }

    var isDark: Bool { self == .chesapeakeNight || self == .blueRidgeDusk }
    var colorScheme: ColorScheme { isDark ? .dark : .light }

    /// Day/night mode offers only themes whose darkness matches the system appearance, so the
    /// system's own text, bars and controls always agree with the palette.
    static func choices(for scheme: ColorScheme) -> [AppTheme] { allCases.filter { $0.colorScheme == scheme } }

    var palette: Palette {
        switch self {
        case .cardinalDogwood:
            Palette(
                background: Color(hex: 0xFAF7F5), card: .white, ink: Color(hex: 0x1B1B1B),
                inkSecondary: Color(hex: 0x5E5A57), accent: Color(hex: 0xB3122E),
                secondary: Color(hex: 0x1F4D36),
                warning: Color(hex: 0xAA5D04), error: Color(hex: 0xCD3D11),
                onAccent: .white, hairline: Color(hex: 0xE6DFDA),
                outline: Color(hex: 0x8F8884),
                bronze: Color(hex: 0xA0613A), silver: Color(hex: 0x7D8791), gold: Color(hex: 0xA97F12))
        case .chesapeakeNight:
            Palette(
                background: Color(hex: 0x0E2433), card: Color(hex: 0x16344A), ink: Color(hex: 0xEAF1F5),
                inkSecondary: Color(hex: 0x9DB4C3), accent: Color(hex: 0xD4AF6A),
                secondary: Color(hex: 0x52B8B0),
                warning: Color(hex: 0xEF7A37), error: Color(hex: 0xFB6D69),
                onAccent: Color(hex: 0x0E2433), hairline: Color(hex: 0x24465F),
                outline: Color(hex: 0x6F8CA0),
                bronze: Color(hex: 0xD08F5E), silver: Color(hex: 0xC4D0D8), gold: Color(hex: 0xE3BE62))
        case .blueRidgeDusk:
            Palette(
                background: Color(hex: 0x14213A), card: Color(hex: 0x1D2E50), ink: Color(hex: 0xF4ECE3),
                inkSecondary: Color(hex: 0xB5B8CC), accent: Color(hex: 0xF4B26A),
                secondary: Color(hex: 0x8E9BD1),
                warning: Color(hex: 0xEA7644), error: Color(hex: 0xF76874),
                onAccent: Color(hex: 0x14213A), hairline: Color(hex: 0x2C4068),
                outline: Color(hex: 0x7D86AD),
                bronze: Color(hex: 0xD9946A), silver: Color(hex: 0xCDCFDF), gold: Color(hex: 0xEDCB6A))
        case .sectional:
            Palette(
                background: Color(hex: 0xF2ECD9), card: Color(hex: 0xFBF7EA), ink: Color(hex: 0x22252B),
                inkSecondary: Color(hex: 0x5D5A4C), accent: Color(hex: 0xA3166F),
                secondary: Color(hex: 0x1F5FA8),
                warning: Color(hex: 0xA45404), error: Color(hex: 0xCD2317),
                onAccent: .white, hairline: Color(hex: 0xD9D0B4),
                outline: Color(hex: 0x8C8670),
                bronze: Color(hex: 0x95582F), silver: Color(hex: 0x717983), gold: Color(hex: 0x9C7612))
        }
    }

    /// The palette with Increase Contrast on: text at 7:1 against the page and cards, marks at
    /// 4.5:1 and dividers at 3:1, each color darkened (light themes) or lightened (dark themes)
    /// only as far as that takes. `Tools/check_contrast.py` checks both sets.
    var increasedContrastPalette: Palette {
        switch self {
        case .cardinalDogwood:
            Palette(
                background: Color(hex: 0xFAF7F5), card: .white, ink: Color(hex: 0x1B1B1B),
                inkSecondary: Color(hex: 0x585451), accent: Color(hex: 0xA9112B),
                secondary: Color(hex: 0x1F4D36),
                warning: Color(hex: 0x7F4503), error: Color(hex: 0x9A2E0D),
                onAccent: .white, hairline: Color(hex: 0x999491),
                outline: Color(hex: 0x7B7572),
                bronze: Color(hex: 0xA0613A), silver: Color(hex: 0x6F7780), gold: Color(hex: 0x967110))
        case .chesapeakeNight:
            Palette(
                background: Color(hex: 0x0E2433), card: Color(hex: 0x16344A), ink: Color(hex: 0xEAF1F5),
                inkSecondary: Color(hex: 0xAFC2CE), accent: Color(hex: 0xDABB80),
                secondary: Color(hex: 0x82CCC6),
                warning: Color(hex: 0xF5B189), error: Color(hex: 0xFDABA8),
                onAccent: Color(hex: 0x0E2433), hairline: Color(hex: 0x657D8E),
                outline: Color(hex: 0x839CAD),
                bronze: Color(hex: 0xD08F5E), silver: Color(hex: 0xC4D0D8), gold: Color(hex: 0xE3BE62))
        case .blueRidgeDusk:
            Palette(
                background: Color(hex: 0x14213A), card: Color(hex: 0x1D2E50), ink: Color(hex: 0xF4ECE3),
                inkSecondary: Color(hex: 0xB7BACD), accent: Color(hex: 0xF4B26A),
                secondary: Color(hex: 0xB0BADF),
                warning: Color(hex: 0xF3AD8F), error: Color(hex: 0xFAA7AE),
                onAccent: Color(hex: 0x14213A), hairline: Color(hex: 0x6A7895),
                outline: Color(hex: 0x8C94B6),
                bronze: Color(hex: 0xD9946A), silver: Color(hex: 0xCDCFDF), gold: Color(hex: 0xEDCB6A))
        case .sectional:
            Palette(
                background: Color(hex: 0xF2ECD9), card: Color(hex: 0xFBF7EA), ink: Color(hex: 0x22252B),
                inkSecondary: Color(hex: 0x514E42), accent: Color(hex: 0x931464),
                secondary: Color(hex: 0x1A4F8B),
                warning: Color(hex: 0x793E03), error: Color(hex: 0x971A11),
                onAccent: .white, hairline: Color(hex: 0x958E7B),
                outline: Color(hex: 0x76715F),
                bronze: Color(hex: 0x95582F), silver: Color(hex: 0x6B727C), gold: Color(hex: 0x8F6C10))
        }
    }

    func palette(_ contrast: ColorSchemeContrast) -> Palette {
        contrast == .increased ? increasedContrastPalette : palette
    }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    /// One theme, whatever the system appearance.
    case single
    /// A day theme in light mode and a night theme in dark mode.
    case dayNight

    var id: String { rawValue }
    var title: String { self == .single ? String(localized: "One theme") : String(localized: "Follow system") }
}

/// The look. It is not part of the logbook, so it never travels in a backup.
@Observable
@MainActor
final class ThemeSettings {
    private let defaults: UserDefaults

    var mode: AppearanceMode { didSet { defaults.set(mode.rawValue, forKey: "appearanceMode") } }
    var theme: AppTheme { didSet { defaults.set(theme.rawValue, forKey: "theme") } }
    var dayTheme: AppTheme { didSet { defaults.set(dayTheme.rawValue, forKey: "dayTheme") } }
    var nightTheme: AppTheme { didSet { defaults.set(nightTheme.rawValue, forKey: "nightTheme") } }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        mode = defaults.string(forKey: "appearanceMode").flatMap(AppearanceMode.init) ?? .dayNight
        theme = defaults.string(forKey: "theme").flatMap(AppTheme.init) ?? .cardinalDogwood
        // The day theme must be light and the night theme dark; a stored one that is not falls back.
        dayTheme = Self.stored("dayTheme", in: defaults, scheme: .light) ?? .cardinalDogwood
        nightTheme = Self.stored("nightTheme", in: defaults, scheme: .dark) ?? .blueRidgeDusk
    }

    private static func stored(_ key: String, in defaults: UserDefaults, scheme: ColorScheme) -> AppTheme? {
        guard let t = defaults.string(forKey: key).flatMap(AppTheme.init), t.colorScheme == scheme else { return nil }
        return t
    }

    func resolved(for scheme: ColorScheme) -> AppTheme {
        switch mode {
        case .single: theme
        case .dayNight: scheme == .dark ? nightTheme : dayTheme
        }
    }

    /// Single-theme mode pins the system appearance to the theme's own; day/night follows the system.
    var forcedScheme: ColorScheme? {
        mode == .single ? theme.colorScheme : nil
    }
}

extension EnvironmentValues {
    @Entry var palette = AppTheme.cardinalDogwood.palette
}
