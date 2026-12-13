// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation
import StoreKit
import StoreKitTest
import Testing
import UIKit

@testable import Cardinal

/// What the tip jar says after a payment, with the payment stood in for.
@MainActor
struct TipStoreTests {
    private struct Declined: Error {}

    private let store = TipStore()

    @Test(arguments: [
        (TipStore.Payment.paid, TipStore.Outcome.thanked),
        (.pending, .waitingForApproval),
    ])
    func aPaymentSaysHowItWent(_ payment: TipStore.Payment, _ outcome: TipStore.Outcome) async {
        await store.tip("tip.1") { _ in payment }
        #expect(store.outcome == outcome)
        #expect(store.purchasing == false)
    }

    @Test func aCancelledPaymentSaysNothing() async {
        await store.tip("tip.1") { _ in .cancelled }
        #expect(store.outcome == nil)
    }

    @Test func aFailedPaymentSaysSo() async {
        await store.tip("tip.1") { _ in throw Declined() }
        #expect(store.outcome == .failed)
        #expect(store.purchasing == false)
    }

    @Test func theButtonsWaitWhileAPaymentIsTaken() async {
        await store.tip("tip.1") { [store] _ in
            #expect(store.purchasing)
            return .paid
        }
    }

    @Test func aNewTipClearsTheLastOutcome() async {
        await store.tip("tip.1") { _ in throw Declined() }
        await store.tip("tip.1") { [store] _ in
            #expect(store.outcome == nil)
            return .cancelled
        }
    }

    @Test func aSecondTapDuringAPaymentTakesNoPayment() async {
        await store.tip("tip.1") { [store] _ in
            await confirmation(expectedCount: 0) { paid in
                await store.tip("tip.3") { _ in
                    paid()
                    return .paid
                }
            }
            #expect(store.purchasing)
            return .paid
        }
        #expect(store.outcome == .thanked)
    }

    /// The Debug screenshot offers have no product, so they buy nothing.
    @Test func anOfferWithoutAProductTakesNoPayment() async {
        await confirmation(expectedCount: 0) { paid in
            await store.tip(nil as String?) { _ in
                paid()
                return .paid
            }
        }
        #expect(store.outcome == nil)
    }
}

/// Tips bought through StoreKit, against `StoreKit/Tips.storekit`. A StoreKit test session
/// can't save its setup on a fresh simulator or for a freshly installed app
/// (SKInternalErrorDomain 3), and the purchase then never returns, so these run only from the
/// StoreKit test plan, in Xcode, on a simulator that has run the app. StoreKit testing has one
/// state for the whole app, such as Ask to Buy, so they run one at a time.
@MainActor
@Suite(
    .tags(.storeKit), .serialized,
    .enabled(if: ProcessInfo.processInfo.environment["CARDINAL_STOREKIT_TESTS"] == "1"))
struct TipStoreKitTests {
    private let session: SKTestSession

    init() throws {
        session = try SKTestSession(configurationFileNamed: "Tips")
        session.disableDialogs = true
        session.askToBuyEnabled = false
        session.clearTransactions()
    }

    private func loadedStore() async throws -> TipStore {
        let store = TipStore()
        await store.load()
        try #require(store.offers.map(\.id) == TipStore.productIDs)
        return store
    }

    private func buy(_ offer: TipStore.Offer, in store: TipStore) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.first, "the test host has no window")
        await store.tip(offer.product) { product in
            try await TipStore.Payment.purchase(product) { try await $0.purchase(confirmIn: scene) }
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func aTipSaysThankYou() async throws {
        let store = try await loadedStore()
        try await buy(store.offers[0], in: store)
        #expect(store.outcome == .thanked)
    }

    @Test(.timeLimit(.minutes(1)))
    func anAskToBuyTipWaitsForApproval() async throws {
        session.askToBuyEnabled = true
        let store = try await loadedStore()
        try await buy(store.offers[0], in: store)
        #expect(store.outcome == .waitingForApproval)
    }
}

extension Tag {
    /// Buys through a StoreKit test session; see TipStoreKitTests.
    @Tag static var storeKit: Self
}
