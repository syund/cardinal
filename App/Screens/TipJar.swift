// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Observation
import StoreKit
import SwiftUI

/// Optional consumable tips (App Review Guideline 3.1.1). They unlock nothing, so there is
/// nothing to restore and no entitlement to track.
@Observable
@MainActor
final class TipStore {
    static let productIDs = [
        "io.yund.cardinal.tip.1", "io.yund.cardinal.tip.3",
        "io.yund.cardinal.tip.5", "io.yund.cardinal.tip.10",
    ]

    /// One tip button. `product` is nil only for the Debug screenshot offers.
    struct Offer: Identifiable {
        let id: String
        let price: String
        let product: Product?
    }

    /// How the last tip went, shown under the buttons.
    enum Outcome {
        case thanked
        /// Ask to Buy: the tip goes through if a parent approves it.
        case waitingForApproval
        case failed
    }

    private(set) var offers: [Offer] = []
    private(set) var purchasing = false
    private(set) var outcome: Outcome?

    func load() async {
        #if DEBUG
            if LaunchArguments.bool("demoTips") {
                offers = zip(Self.productIDs, ["$0.99", "$2.99", "$4.99", "$9.99"]).map {
                    Offer(id: $0, price: $1, product: nil)
                }
                return
            }
        #endif
        guard offers.isEmpty,
            let found = try? await Product.products(for: Self.productIDs)
        else { return }
        offers = found.sorted { $0.price < $1.price }.map { Offer(id: $0.id, price: $0.displayPrice, product: $0) }
    }

    /// Finishes tips that completed outside `tip(_:using:)`: a purchase interrupted by the app closing,
    /// or one approved later (Ask to Buy). `CardinalApp` starts it at launch and it runs for the
    /// app's whole life.
    ///
    /// Unverified ones are finished too. A tip grants nothing, so there is nothing to withhold,
    /// and an unfinished transaction would come back at every launch.
    static func finishInterrupted() async {
        for await update in Transaction.updates {
            await update.unsafePayloadValue.finish()
        }
    }

    /// `pay` takes the payment and says how it went. In the app it is `Payment.purchase`, which
    /// calls the view's `\.purchase` action, so the payment sheet shows over its window.
    func tip<Item: Sendable>(_ item: Item?, using pay: (Item) async throws -> Payment) async {
        // A second tap can reach here before the disabled buttons are drawn.
        guard let item, !purchasing else { return }
        purchasing = true
        outcome = nil
        defer { purchasing = false }
        do {
            switch try await pay(item) {
            case .paid: outcome = .thanked
            case .pending: outcome = .waitingForApproval
            case .cancelled: break
            }
        } catch StoreKitError.userCancelled {
            // Closing a sign-in or payment sheet can arrive as an error.
        } catch {
            outcome = .failed
        }
    }

    /// How a payment went, as far as a tip cares.
    enum Payment: Equatable {
        case paid
        /// Ask to Buy: it goes through if a parent approves it.
        case pending
        case cancelled

        /// Buys `product` with `purchase` and finishes the transaction. Verified or not, the
        /// payment went through; see finishInterrupted.
        @MainActor static func purchase(
            _ product: Product, with purchase: (Product) async throws -> Product.PurchaseResult
        ) async throws -> Payment {
            switch try await purchase(product) {
            case .success(let result):
                await result.unsafePayloadValue.finish()
                return .paid
            case .pending: return .pending
            case .userCancelled: return .cancelled
            @unknown default: return .cancelled
            }
        }
    }
}

/// The tip jar section. It stays out of sight until the store returns products, so it never
/// shows in a storefront where tips are not offered.
struct TipJarSection: View {
    @Environment(\.palette) private var palette
    @Environment(\.purchase) private var purchase
    @Environment(\.dynamicTypeSize) private var typeSize
    let store: TipStore

    var body: some View {
        if !store.offers.isEmpty {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Label {
                        Text("Tip jar")
                    } icon: {
                        Image(systemName: "heart").foregroundStyle(palette.accent)
                    }.font(.headline)
                    Text(
                        "Cardinal is free. A tip is optional and helps cover the yearly cost of keeping it on the App Store. Tips unlock nothing."
                    )
                    .font(.footnote).foregroundStyle(palette.inkSecondary)
                    // At accessibility text sizes the prices stack, so none breaks across lines.
                    let layout =
                        typeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
                    layout {
                        ForEach(store.offers) { offer in
                            Button {
                                Task {
                                    await store.tip(offer.product) {
                                        try await TipStore.Payment.purchase($0) { try await purchase($0) }
                                    }
                                }
                            } label: {
                                Text(offer.price).frame(maxWidth: .infinity, minHeight: 32)
                            }
                            .buttonStyle(.bordered)
                            .tint(palette.accent)
                            .accessibilityLabel("Tip \(offer.price)")
                            .accessibilityIdentifier("tip-\(offer.id)")
                        }
                    }
                    .disabled(store.purchasing)
                    switch store.outcome {
                    case .thanked:
                        Text("Thank you.").font(.footnote).foregroundStyle(palette.accent)
                    case .waitingForApproval:
                        Text("Waiting for approval.").font(.footnote).foregroundStyle(palette.inkSecondary)
                    case .failed:
                        Text("The App Store couldn't finish the tip.")
                            .font(.footnote).foregroundStyle(palette.inkSecondary)
                    case nil: EmptyView()
                    }
                }
                .padding(.vertical, 4)
            }.themedRow()
        }
    }
}
