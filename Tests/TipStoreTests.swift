// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import StoreKit
import StoreKitTest
import UIKit
import XCTest

@testable import Cardinal

/// Tips against the local StoreKit configuration, `StoreKit/Tips.storekit`.
@MainActor
final class TipStoreTests: XCTestCase {
    var session: SKTestSession!

    override func setUp() async throws {
        session = try SKTestSession(configurationFileNamed: "Tips")
        session.disableDialogs = true
        session.askToBuyEnabled = false
        session.clearTransactions()
        executionTimeAllowance = 60
    }

    static var scene: UIScene { UIApplication.shared.connectedScenes.first! }

    func loadedStore() async throws -> TipStore {
        let store = TipStore()
        await store.load()
        XCTAssertEqual(store.offers.map(\.id), TipStore.productIDs)
        return store
    }

    func testATipSaysThankYou() async throws {
        let store = try await loadedStore()
        await store.tip(store.offers[0].product) { try await $0.purchase(confirmIn: Self.scene) }
        XCTAssertEqual(store.outcome, .thanked)
    }

    func testAnAskToBuyTipWaitsForApproval() async throws {
        session.askToBuyEnabled = true
        let store = try await loadedStore()
        await store.tip(store.offers[0].product) { try await $0.purchase(confirmIn: Self.scene) }
        XCTAssertEqual(store.outcome, .waitingForApproval)
    }
}
