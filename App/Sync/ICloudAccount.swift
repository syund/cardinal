// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CloudKit
import Foundation
import Observation

/// Whether this device can use iCloud, and if not, why in words for Settings.
@Observable
@MainActor
final class ICloudAccount {
    enum State: Equatable {
        case checking
        case available
        case unavailable(String)
    }

    private(set) var state = State.checking

    /// CloudKit traps in a process without the iCloud entitlement, which an unsigned build lacks.
    /// Everything that touches iCloud checks this first. `UNSIGNED` is set in project.yml.
    #if UNSIGNED
        static let canUseICloud = false
    #else
        static let canUseICloud = true
    #endif

    static func reason(for status: CKAccountStatus) -> State {
        switch status {
        case .available: .available
        case .noAccount: .unavailable(String(localized: "Sign in to iCloud in the Settings app to use this."))
        case .restricted: .unavailable(String(localized: "iCloud is restricted on this device."))
        case .temporarilyUnavailable:
            .unavailable(String(localized: "iCloud isn't available right now. Try again later."))
        case .couldNotDetermine: .unavailable(String(localized: "Couldn't reach iCloud. Try again later."))
        @unknown default: .unavailable(String(localized: "iCloud isn't available."))
        }
    }

    /// Checks now, and again whenever the account changes, until the task is cancelled.
    func watch() async {
        // Listen first, so a change during the first check is not missed.
        let changes = NotificationCenter.default.notifications(named: .CKAccountChanged)
        await refresh()
        for await _ in changes { await refresh() }
    }

    func refresh() async {
        #if DEBUG
            // App Store screenshots come from an unsigned build but show what a signed-in user sees.
            if LaunchArguments.bool("demoICloud") {
                state = .available
                return
            }
        #endif
        guard Self.canUseICloud else {
            state = .unavailable(String(localized: "This build isn't signed for iCloud."))
            return
        }
        do {
            state = Self.reason(for: try await CKContainer(identifier: LogbookSync.containerID).accountStatus())
        } catch { state = .unavailable(String(localized: "Couldn't reach iCloud. Try again later.")) }
    }
}
