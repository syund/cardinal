// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI
import TipKit

/// The scan, offered on the Passport tab at the first launch of a version that has it, for new
/// pilots and those updating alike. Most pilots come to Cardinal partway through a paper passport,
/// so it stays through their first stamps by hand, until they close it or add a scan from anywhere;
/// it names Crew, which keeps the way in after that.
struct ScanPassportTip: Tip {
    static let scan = "scan"

    var title: Text { Text("Scan Your Paper Passport") }
    var message: Text? { Text("Add the stamps you already have from photos of its pages, now or any time from Crew.") }
    var image: Image? { Image(systemName: "doc.viewfinder") }
    var actions: [Action] { [Action(id: Self.scan, title: "Scan Passport")] }
    var options: [any TipOption] { [Tips.MaxDisplayCount(30)] }
}

extension Tips {
    /// Starts TipKit for the app. UI tests start each launch with no tips seen, and show tips only
    /// when they ask with `-showTips YES`, so a tip never moves a row another test taps.
    static func start() {
        if LaunchArguments.bool("uiTesting") {
            try? Tips.resetDatastore()
            if LaunchArguments.bool("showTips") { Tips.showAllTipsForTesting() } else { Tips.hideAllTipsForTesting() }
        }
        try? Tips.configure()
    }
}
