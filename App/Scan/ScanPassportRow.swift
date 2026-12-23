// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import SwiftUI
import TipKit

/// A list row that opens the passport scan. Where the device can't run Apple Intelligence's
/// on-device model there is no row; where it can but the model is off or not ready, the row is
/// disabled and says why. It looks again each time the app comes back to the front, after a
/// trip to Settings, but never while a scan is open: a row that changes takes its sheet with it.
struct ScanPassportRow: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey? = nil
    let identifier: String
    /// Ready, it shows as this tip instead of a row, closed for good once the pilot closes it.
    var tip: ScanPassportTip? = nil
    /// Who the scan goes into, worked out when it opens.
    let destination: () -> ImportPlan.Destination
    @Environment(\.scenePhase) private var phase
    @State private var availability = PassportDateChecker.availability
    @State private var scanning = false

    var body: some View {
        Group {
            if let note {
                // Not a disabled button: a list dims all of one, and the reason has to stay readable.
                RowLabel(title: title, detail: detail, note: note, icon: "doc.viewfinder")
                    .environment(\.isEnabled, false)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier(identifier)
            } else if availability == .ready, let tip {
                TipView(tip)
                    .tipViewStyle(ScanTipStyle { scanning = true })
                    .tipBackground(.clear)
                    .accessibilityIdentifier(identifier)
                    .sheet(isPresented: $scanning) { PassportScanSheet(into: destination()) }
            } else if availability == .ready {
                Button {
                    scanning = true
                } label: {
                    RowLabel(title: title, detail: detail, icon: "doc.viewfinder")
                }
                .accessibilityIdentifier(identifier)
                // From the row: a sheet presented from a list row takes a new height once it is
                // open (the start fits its text, found stamps open it full); one presented from the
                // screen keeps the height it opened at.
                .sheet(isPresented: $scanning) { PassportScanSheet(into: destination()) }
            }
        }
        .onChange(of: phase) { _, now in
            if now == .active && !scanning { availability = PassportDateChecker.availability }
        }
        .onChange(of: scanning) { if !scanning { availability = PassportDateChecker.availability } }
    }

    private var note: LocalizedStringKey? {
        switch availability {
        case .turnedOff: "Needs Apple Intelligence. Turn it on in Settings, Apple Intelligence & Siri."
        case .preparing: "Apple Intelligence is getting ready. Try again in a little while."
        case .ready, .unsupported: nil
        }
    }
}

/// The tip laid out as TipKit lays it out, with its button in the theme's colors like the app's
/// other filled buttons; the system style draws the button's title in the list's ink.
private struct ScanTipStyle: TipViewStyle {
    let scan: () -> Void

    func makeBody(configuration: Configuration) -> some View {
        ScanTipBody(configuration: configuration, scan: scan)
    }
}

private struct ScanTipBody: View {
    let configuration: TipViewStyle.Configuration
    let scan: () -> Void
    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 12) {
            // At accessibility text sizes the icon sits above the text, which gets the full width.
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top) {
                        image
                        Spacer()
                        close
                    }
                    text
                }
            } else {
                HStack(alignment: .top, spacing: 12) {
                    image
                    text.frame(maxWidth: .infinity, alignment: .leading)
                    close
                }
            }
            ForEach(configuration.actions) { action in
                Button(action: scan) {
                    action.label().font(.headline).frame(maxWidth: .infinity).padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(palette.onAccent)
            }
        }
        .padding(.vertical, 8)
    }

    private var image: some View {
        configuration.image?.font(.title).foregroundStyle(palette.accent).accessibilityHidden(true)
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 4) {
            configuration.title?.font(.headline).foregroundStyle(palette.ink)
            configuration.message?.font(.subheadline).foregroundStyle(palette.inkSecondary)
        }
    }

    private var close: some View {
        Button {
            configuration.tip.invalidate(reason: .tipClosed)
        } label: {
            Image(systemName: "xmark.circle.fill").font(.title2).symbolRenderingMode(.hierarchical)
                .foregroundStyle(palette.inkSecondary)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Close")
    }
}
