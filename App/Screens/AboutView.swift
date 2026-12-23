// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

struct AboutView: View {
    @Environment(\.palette) private var palette

    var body: some View {
        ThemedList {
            Section {
                Text("Cardinal is a stamp log for pilots working through the Virginia Aviation Ambassadors Program.")
            }.themedRow()
            Section {
                UseNoticePoints()
            } header: {
                Text(UseNotice.title)
            }.themedRow()
            Section("Airports") {
                Text(
                    "The catalog has \(Catalog.standard.airports.count) airports, and the program publishes 65. It follows the FAA's public-use list for Virginia, so it adds Dulles, National, and Manassas and leaves out Grundy (KGDY), which is closed."
                )
            }.themedRow()
            Section("Privacy") {
                Text(
                    "Your logbook lives on this device and in your own device backups. Cardinal has no server and no analytics. Nothing from it leaves the device unless you export a file or turn on iCloud sync, which keeps your data in your own iCloud account."
                )
                Link("Privacy Policy", destination: Self.privacyPolicy)
            }.themedRow()
            Section("Winds") {
                Text(
                    "When you set a departure and an altitude, Cardinal asks Open-Meteo for the forecast wind from NOAA's GFS model. The request holds places, altitudes and hours.\n\nWeather data by Open-Meteo.com (CC BY 4.0). Airspace and airport data from the FAA."
                )
                Link("Open-Meteo.com", destination: URL(string: "https://open-meteo.com/")!)
            }.themedRow()
            Section {
                LabeledContent("Version", value: Self.version)
                LabeledContent("FAA airspace data", value: AirspaceData.edited)
                Link("Help and Feedback", destination: Self.support)
                Link("Source Code", destination: Self.source)
            } footer: {
                Text(
                    "Cardinal's source code is available under the Mozilla Public License 2.0 with the Commons Clause.")
            }.themedRow()
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// The App Store requires the privacy policy to be reachable in the app, and the MPL requires
    /// telling people who get the app where its source is.
    static let source = URL(string: "https://github.com/syund/cardinal")!
    static let privacyPolicy = URL(string: "https://github.com/syund/cardinal/blob/main/PRIVACY.md")!
    /// Also App Store Connect's support URL.
    static let support = URL(string: "https://github.com/syund/cardinal/blob/main/SUPPORT.md")!

    /// "1.0.0 (10)": the build tells two uploads of one version apart in a bug report.
    private static var version: String {
        let short = Bundle.main.shortVersion ?? ""
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        return build.isEmpty ? short : "\(short) (\(build))"
    }
}
