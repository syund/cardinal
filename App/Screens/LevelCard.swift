// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI

/// Everything a level takes, in one card: airports, museums, the safety seminar and the fly-in. The
/// seminar and fly-in, which have no list of their own, are counted here.
struct LevelCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        LevelRail(status: model.status)
        museums
        counter(
            "Safety seminar", id: "seminar", value: model.selected.seminar.value, set: model.setSeminar,
            done: model.status.hasSeminar, note: nil)
        counter(
            "Fly-in or event", id: "flyin", value: model.selected.flyIn.value, set: model.setFlyIn,
            done: model.status.hasFlyIn, note: flyInNote)
    }

    private var museums: some View {
        let done = min(model.status.museums, Level.requiredMuseums)
        let count = Text("\(done) of \(Level.requiredMuseums)").foregroundStyle(palette.inkSecondary)
        return HStack(spacing: 10) {
            mark(done: done == Level.requiredMuseums)
            // The count goes under the title where the text is too large for one line.
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text("Museums")
                    Spacer()
                    count
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Museums")
                    count
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("museums-needed")
    }

    private func mark(done: Bool) -> some View {
        Image(systemName: done ? "checkmark.circle.fill" : "circle")
            .font(.title3).foregroundStyle(palette.accent)
            .accessibilityLabel(done ? "Done" : "Not done")
    }

    /// A fifth museum stands in for the fly-in.
    private var flyInNote: LocalizedStringResource? {
        guard model.selected.flyIn.value == 0 else { return nil }
        return model.status.museums >= 5 ? "Covered by your 5th museum" : "Or visit a 5th museum"
    }

    private func counter(
        _ title: LocalizedStringResource, id: String, value: Int, set: @escaping (Int) -> Void, done: Bool,
        note: LocalizedStringResource?
    ) -> some View {
        // At accessibility text sizes the count and its buttons go under the title.
        let large = typeSize.isAccessibilitySize
        let layout =
            large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            HStack(spacing: 10) {
                mark(done: done)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    if let note { Text(note).font(.caption).foregroundStyle(palette.inkSecondary) }
                }
            }
            if !large { Spacer() }
            HStack(spacing: 10) {
                if value > 0 { Text("\(value)×").foregroundStyle(palette.accent).bold() }
                CountStepper(value: value, set: set)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue("\(value)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: if value < 99 { set(value + 1) }
            case .decrement: if value > 0 { set(value - 1) }
            @unknown default: break
            }
        }
        .accessibilityIdentifier(id)
        // As tall as the museums' row, which has no buttons.
        .padding(.vertical, -4)
    }
}

/// Minus and plus in the theme's accent; the system stepper's fill ignores the palette. It is drawn as
/// tall as the segmented controls near it, and each half takes taps over Apple's minimum height.
private struct CountStepper: View {
    @Environment(\.palette) private var palette
    let value: Int
    let set: (Int) -> Void

    private static let height: CGFloat = 32
    private static let tapHeight: CGFloat = 44

    var body: some View {
        HStack(spacing: 0) {
            step("minus", enabled: value > 0) { set(value - 1) }
            Rectangle().fill(palette.accent.opacity(0.25)).frame(width: 1, height: 16)
            step("plus", enabled: value < 99) { set(value + 1) }
        }
        .background(Capsule().fill(palette.accent.opacity(0.12)).frame(height: Self.height))
        .padding(.vertical, (Self.height - Self.tapHeight) / 2)
        // Larger symbols would outgrow the capsule and run into each other.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func step(_ icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.subheadline.weight(.medium))
                .frame(width: 44, height: Self.tapHeight).contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(enabled ? palette.accent : palette.outline)
        .disabled(!enabled)
    }
}
