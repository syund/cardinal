// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import XCTest

/// The import sheet passes the person's choices to the import, and Send Backup opens the share
/// sheet with the backup file. ImportPlanTests covers what each choice does; ExportImportTests
/// covers damaged files and the backup's contents.
@MainActor
final class ImportUITests: XCTestCase {
    static let riley = "pa1b2c3d4", jordan = "pg7e8f9a0"

    override func setUp() { continueAfterFailure = false }

    func testChoicesInTheSheetShapeTheImportAndTheBackupCanBeSent() throws {
        // Opens a backup from UITests/Backups as if from Files, skipping the picker.
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "riley-and-jordan", withExtension: "json"))
        let path = NSTemporaryDirectory() + "import-\(UUID().uuidString).json"
        try FileManager.default.copyItem(atPath: url.path, toPath: path)
        addTeardownBlock { try? FileManager.default.removeItem(atPath: path) }
        let app = XCUIApplication.cardinal(["-importFile", path])

        // The button ends the sheet's list, which loads rows as they scroll into view: on the iPhone
        // Duo's cover screen it starts out of sight.
        let confirm = app.buttons["import-confirm"]
        app.scroll(to: confirm)
        XCTAssertFalse(confirm.isEnabled, "two pilots on a clean device: pick who is me first")
        app.buttons["import-me-\(Self.jordan)"].tap()

        let name = app.textFields["import-name-\(Self.riley)"]
        // A tap at the right end puts the cursor after "Riley". A double tap to select the name
        // sometimes misses on iOS 26.
        name.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        let old = name.value as? String ?? ""
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count) + "Samantha\n")
        app.scroll(to: confirm)
        XCTAssertTrue(confirm.isEnabled)
        confirm.tap()

        XCTAssertTrue(confirm.disappears(within: 5), "the import sheet closes")
        let khef = app.row("airport-KHEF")
        app.scroll(to: khef)
        XCTAssertEqual(khef.value as? String, "not stamped", "the app opens on Jordan, who has no KHEF stamp")
        app.openTab("Crew")
        XCTAssertTrue(app.descendants(matching: .any)["me-badge-\(Self.jordan)"].exists, "Jordan is marked as me")
        XCTAssertEqual(app.textFields["name-\(Self.riley)"].value as? String, "Samantha", "the new name is kept")

        // The share sheet runs outside the app and the test can't close it, so it goes last. On a
        // simulator that has just started, iOS can take over 10 seconds to fill it.
        app.openTab("Settings")
        let send = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Send Backup'")).firstMatch
        app.scroll(to: send)
        send.tap()
        XCTAssertTrue(app.showing(".cardinal").appears(within: 30), "the share sheet names the backup file")
    }
}
