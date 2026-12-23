// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI
import UIKit

/// The home screen icon: one theme's, or whichever matches the theme settings. Matching in
/// Follow system mode is a pair: iOS shows the day theme's icon in light mode and the night
/// theme's in dark mode. The primary icon is the default pair, Dogwood by day and Blue Ridge Dusk
/// at night.
enum AppIconChoice: Hashable {
    case matchTheme
    case fixed(AppTheme)

    static let key = "appIcon"

    @MainActor
    static var current: AppIconChoice {
        if let raw = UserDefaults.standard.string(forKey: key) {
            return AppTheme(rawValue: raw).map(fixed) ?? .matchTheme
        }
        // Nothing stored: an alternate icon already on the home screen means a fixed theme.
        let alternate = UIApplication.shared.alternateIconName
        return AppTheme.allCases.first { alternate != nil && "AppIcon-\($0.iconName)" == alternate }.map(fixed)
            ?? .matchTheme
    }

    @MainActor
    static func choose(_ choice: AppIconChoice, themes: ThemeSettings) {
        switch choice {
        case .matchTheme: UserDefaults.standard.set("match", forKey: key)
        case .fixed(let t): UserDefaults.standard.set(t.rawValue, forKey: key)
        }
        apply(themes)
    }

    /// Puts the right icon on the home screen. iOS tells the user each time the icon changes, so
    /// this only asks when the name differs.
    @MainActor
    static func apply(_ themes: ThemeSettings) {
        guard UIApplication.shared.supportsAlternateIcons else { return }
        let name = iconName(current, themes)
        guard name != UIApplication.shared.alternateIconName else { return }
        // iOS refuses a change while it is still making the last one, so changes go one at a time and
        // the newest choice is looked at again after each.
        guard !isChanging else { return }
        isChanging = true
        UIApplication.shared.setAlternateIconName(name) { error in
            Task { @MainActor in
                isChanging = false
                if error == nil { apply(themes) }
            }
        }
    }

    @MainActor private static var isChanging = false

    @MainActor
    private static func iconName(_ choice: AppIconChoice, _ themes: ThemeSettings) -> String? {
        switch choice {
        case .fixed(let t): return iconName(t)
        case .matchTheme:
            switch themes.mode {
            case .single: return iconName(themes.theme)
            case .dayNight: return iconName(day: themes.dayTheme, night: themes.nightTheme)
            }
        }
    }

    /// One theme's icon. A light theme's icon turns to its night partner in dark mode, so it is
    /// the same as that day and night pair.
    private static func iconName(_ theme: AppTheme) -> String? {
        if let night = theme.nightPartner { return iconName(day: theme, night: night) }
        return "AppIcon-\(theme.iconName)"
    }

    /// The primary icon is the default pair, Dogwood by day and Blue Ridge Dusk at night.
    private static func iconName(day: AppTheme, night: AppTheme) -> String? {
        if day == .cardinalDogwood && night == .blueRidgeDusk { return nil }
        return "AppIcon-\(day.iconName)-\(night.iconName)"
    }
}

extension AppTheme {
    /// The asset name part, as the icon generator writes it.
    fileprivate var iconName: String {
        switch self {
        case .cardinalDogwood: "Dogwood"
        case .chesapeakeNight: "Chesapeake"
        case .blueRidgeDusk: "BlueRidge"
        case .sectional: "Sectional"
        }
    }

    /// The dark theme a light theme's icon shows in dark mode. Keep in step with `NIGHT_PARTNER`
    /// in the icon generator.
    var nightPartner: AppTheme? {
        switch self {
        case .cardinalDogwood: .blueRidgeDusk
        case .sectional: .chesapeakeNight
        case .chesapeakeNight, .blueRidgeDusk: nil
        }
    }
}

/// A theme's icon as it looks on a light home screen.
struct IconPreview: View {
    let theme: AppTheme

    var body: some View {
        Image("IconPreview-\(theme.rawValue)").resizable()
            .frame(width: 44, height: 44)
            .clipShape(.rect(cornerRadius: 10))
            .accessibilityHidden(true)
    }
}
