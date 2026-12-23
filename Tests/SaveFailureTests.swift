// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CloudKit
import Testing

@testable import Cardinal

/// What Cardinal does when iCloud refuses to save a record. LogbookSync acts on these answers;
/// SyncTests in CardinalCore covers the merges behind them.
struct SaveFailureTests {
    func answer(_ code: CKError.Code) -> SaveFailure { SaveFailure(CKError(code)) }

    @Test func aRecordAnotherDeviceChangedIsMerged() {
        #expect(answer(.serverRecordChanged) == .conflict)
    }

    @Test func aRecordGoneFromICloudIsTreatedAsDeleted() {
        #expect(answer(.unknownItem) == .deletedOnServer)
    }

    @Test func aMissingZoneIsMadeAgain() {
        #expect(answer(.zoneNotFound) == .zoneLost)
    }

    @Test func dataTheUserDeletedStopsSync() {
        #expect(answer(.userDeletedZone) == .zoneDeletedByUser)
    }

    @Test(arguments: [
        CKError.Code.networkFailure, .networkUnavailable, .zoneBusy, .serviceUnavailable, .notAuthenticated,
        .operationCancelled,
    ])
    func passingProblemsAreLeftToTheEngine(_ code: CKError.Code) {
        #expect(answer(code) == .engineRetries)
    }

    @Test func fullStorageStopsAndSaysSo() {
        #expect(answer(.quotaExceeded) == .stop("Your iCloud storage is full."))
    }

    @Test func anyOtherErrorStopsAndNamesItsNumber() {
        #expect(
            answer(.permissionFailure) == .stop("iCloud refused a change (error 10). Your next change tries again."))
    }

    @Test func aChangeNotSentYetIsNotCalledSynced() {
        #expect(SaveFailure.engineRetries.message != nil)
        #expect(SaveFailure.conflict.message == nil, "merged and sent again at once")
    }
}
