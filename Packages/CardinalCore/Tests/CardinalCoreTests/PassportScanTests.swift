// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation
import Testing

@testable import CardinalCore

/// Text as Vision reads one open passport: two pages side by side, each with two boxes across
/// and two down. Every box has its printed name at the top and "Date" at the bottom.
private struct Spread {
    var lines: [PassportText] = []
    /// Column centres across the spread, and the tops of the two rows.
    static let columns = [0.2, 0.35, 0.55, 0.7]
    static let rows = [0.78, 0.45]

    mutating func name(_ text: String, col: Int, row: Int) {
        let x = Self.columns[col]
        let y = Self.rows[row]
        lines.append(PassportText(text, x: x - 0.06, y: y, width: 0.12, height: 0.025))
        lines.append(PassportText("Date", x: x - 0.015, y: y - 0.25, width: 0.03, height: 0.018))
    }
    /// Text inside a box, `drop` below the top of its name.
    mutating func text(_ text: String, col: Int, row: Int, drop: Double, confidence: Double = 1) {
        let x = Self.columns[col]
        let y = Self.rows[row] - drop
        lines.append(PassportText(text, confidence: confidence, x: x - 0.06, y: y, width: 0.12, height: 0.04))
    }
}

private let today = CalendarDay(rawValue: "2026-12-17")!

struct PassportScanTests {
    private func spread() -> Spread {
        var s = Spread()
        s.name("Brookneal-Campbell Co.", col: 0, row: 0)
        s.name("Charlottesville-Albemarle", col: 1, row: 0)
        s.name("Chase City Municipal", col: 0, row: 1)
        s.name("Chesapeake Regional", col: 1, row: 1)
        s.name("Chesterfield County", col: 2, row: 0)
        s.name("Crewe Municipal", col: 3, row: 0)
        s.name("Culpeper Regional", col: 2, row: 1)
        s.name("Danville Regional", col: 3, row: 1)
        return s
    }

    private func finding(_ page: PassportScan.Page, _ place: PassportPlace) -> PassportScan.Finding? {
        page.findings.first { $0.place == place }
    }

    @Test func aStampAndItsDateAreFoundInTheirBox() throws {
        var s = spread()
        s.text("AMBASSADORS", col: 1, row: 0, drop: 0.15)
        s.text("2/13/22", col: 1, row: 0, drop: 0.27)
        let page = PassportScan.read(s.lines, today: today)
        let f = try #require(finding(page, .airport("KCHO")))
        #expect(f.evidence == .clear)
        #expect(f.day == CalendarDay(rawValue: "2022-02-13"))
        #expect(page.findings.count == 1)
        #expect(page.empty.count == 7)
    }

    /// An older passport has boxes with no name. When such a box's "Date" can't be read either, its
    /// date is below the named box's own line and belongs to no one.
    @Test func aDateInANamelessBoxIsNotGivenToTheBoxAbove() throws {
        var s = Spread()
        s.name("Brookneal-Campbell Co.", col: 0, row: 0)
        s.name("Charlottesville-Albemarle", col: 1, row: 0)
        s.text("5/1/22", col: 0, row: 0, drop: 0.55)
        let page = PassportScan.read(s.lines, today: today)
        #expect(page.findings.isEmpty)
        #expect(page.unnamedStamp)
        #expect(page.empty == [.airport("0V4"), .airport("KCHO")])
    }

    struct Turn: Sendable {
        let lines: [(dx: Double, dy: Double, letters: Int)]
        let turns: Int
    }

    @Test(arguments: [
        Turn(lines: [(10, 0, 12), (9, 1, 12), (0, 10, 11)], turns: 0),
        Turn(lines: [(0, 10, 12), (1, 9, 12), (-10, 0, 11)], turns: 1),
        Turn(lines: [(-10, 0.5, 12), (-9, 0, 12), (0, -10, 11)], turns: 2),
        Turn(lines: [(0, -10, 12), (0, -9, 12), (10, 0, 11)], turns: 3),
        Turn(lines: [], turns: 0),
    ])
    func thePrintedNamesSayWhichWayIsUp(_ t: Turn) { #expect(PassportScan.quarterTurns(t.lines) == t.turns) }

    @Test func aDateWrittenAboveTheDateLineStillBelongsToItsBox() throws {
        var s = spread()
        s.text("6/6/2022", col: 2, row: 1, drop: 0.22)
        let f = try #require(finding(PassportScan.read(s.lines, today: today), .airport("KCJR")))
        #expect(f.evidence == .clear, "a date alone means the box was stamped")
        #expect(f.day == CalendarDay(rawValue: "2022-06-06"))
    }

    @Test func aStampSeenThroughTheFacingPageIsNotAStamp() {
        var s = spread()
        // Backwards lettering comes back as low-confidence noise.
        s.text("O0A2", col: 1, row: 1, drop: 0.15, confidence: 0.3)
        s.text("55/81/5", col: 1, row: 1, drop: 0.27, confidence: 0.3)
        #expect(PassportScan.read(s.lines, today: today).findings.isEmpty)
    }

    @Test func confidentMarksWithNoWordsAreFaint() throws {
        var s = spread()
        s.text("CJRE", col: 3, row: 1, drop: 0.12)
        let f = try #require(finding(PassportScan.read(s.lines, today: today), .airport("KDAN")))
        #expect(f.evidence == .faint)
    }

    @Test func aStampBelowTheDateLineIsInABoxWithNoName() {
        var s = Spread()
        s.name("Virginia Museum of", col: 3, row: 0)
        s.text("AMBASSADORS", col: 3, row: 1, drop: 0.15)
        let page = PassportScan.read(s.lines, today: today)
        #expect(page.unnamedStamp)
        #expect(page.findings.isEmpty, "the stamp is not given to the box above")
    }

    @Test func twoNamesReadAsOneLineAreSplit() {
        let line = PassportText(
            "Brookneal-Campbell Co. |Charlottesville-Albemarle", x: 0.15, y: 0.75, width: 0.3, height: 0.03)
        let labels = PassportScan.labels(in: line)
        #expect(labels.map(\.place) == [.airport("0V4"), .airport("KCHO")])
        #expect(labels[0].box.midX < labels[1].box.midX)
    }

    @Test(arguments: [
        ("Shannon Aurport", PassportPlace.airport("KEZF")),
        ("Richmond Executive -", .airport("KFCI")),
        ("Chesterfield County", .airport("KFCI")),
        ("Ronald Reagan", .airport("KDCA")),
        ("Udvar-Hazy Center (Dulles)", .museum("udvar")),
        ("Shannon Air Museum", .museum("shannon")),
        ("Virginia State Fly-In", .flyIn),
        ("Virginia Aviation Safety", .seminar),
        ("Safety Seminar", .seminar),
    ])
    func printedNames(text: String, place: PassportPlace) {
        let line = PassportText(text, x: 0.1, y: 0.5, width: 0.2, height: 0.03)
        #expect(PassportScan.labels(in: line).map(\.place) == [place])
    }

    @Test(arguments: ["Grundy Municipal", "Marks Municipal", "Virginia Aviation Museum"])
    func boxesForPlacesNoLongerInTheProgramHaveNoPlace(text: String) {
        let line = PassportText(text, x: 0.1, y: 0.5, width: 0.2, height: 0.03)
        #expect(PassportScan.labels(in: line).map(\.place) == [nil])
    }

    @Test(arguments: ["VIRGINIA AVIATION", "AMBASSADORS", "Date", "Center"])
    func textThatIsNotAName(text: String) {
        let line = PassportText(text, x: 0.1, y: 0.5, width: 0.2, height: 0.03)
        #expect(PassportScan.labels(in: line).isEmpty)
    }

    @Test(arguments: [
        ("6/6/2022", "2022-06-06", false),
        ("11.23.24", "2024-11-23", false),
        ("10-6-22 JD", "2022-10-06", false),
        ("2/8/22 KM", "2022-02-08", false),
        ("16/04/2026", "2026-06-04", true),
        ("62822", "2022-06-28", true),
    ])
    func dates(text: String, expected: String, guess: Bool) throws {
        let read = try #require(PassportScan.date(in: text, notAfter: today))
        #expect(read.day.rawValue == expected)
        #expect(read.guess == guess)
    }

    // "21322" could be 2/13/22 or 2/3/22, so it is left for the pilot.
    @Test(arguments: ["21322", "713125", "1/1/2027", "13/40/24", "W45:", "Region 1"])
    func notADate(text: String) {
        #expect(PassportScan.date(in: text, notAfter: today) == nil)
    }

    @Test(arguments: ["AMBASSADORS", "TMBASSADORO", "ARGINIA AVIATIO", "AVIAT"])
    func stampLettering(text: String) {
        #expect(PassportScan.isStampText(PassportText(text, x: 0, y: 0, width: 0.1, height: 0.1)))
    }

    @Test(arguments: ["Virginia", "at Virginia Beach Airport", "OFPR", "W45:"])
    func notStampLettering(text: String) {
        #expect(!PassportScan.isStampText(PassportText(text, x: 0, y: 0, width: 0.1, height: 0.1)))
    }

    @Test func aCloseCropReplacesTheFirstReading() throws {
        var s = spread()
        s.text("11/16/24", col: 0, row: 0, drop: 0.27)
        let first = try #require(finding(PassportScan.read(s.lines, today: today), .airport("0V4")))
        let crop = [
            PassportText("Date", x: 0.3, y: 0.4, width: 0.2, height: 0.1),
            PassportText("1/16/24", x: 0.1, y: 0.2, width: 0.6, height: 0.3),
        ]
        let f = PassportScan.reread(first, crop: crop, today: today)
        #expect(f.day == CalendarDay(rawValue: "2024-01-16"))
        #expect(f.dateText == "1/16/24")
        #expect(f.dateIsGuess, "the two readings disagree, so the pilot checks")
    }

    @Test func aGuessStaysAGuessWhenTheCropReadsCleanly() throws {
        var s = spread()
        s.text("16/04/2024", col: 0, row: 0, drop: 0.27)
        let first = try #require(finding(PassportScan.read(s.lines, today: today), .airport("0V4")))
        #expect(first.dateIsGuess)
        let crop = [PassportText("6/04/2024", x: 0.1, y: 0.2, width: 0.6, height: 0.3)]
        let f = PassportScan.reread(first, crop: crop, today: today)
        #expect(f.day == CalendarDay(rawValue: "2024-06-04"))
        #expect(f.dateIsGuess)
    }

    @Test func readingsThatAgreeAreNotAGuess() throws {
        var s = spread()
        s.text("4/18/22", col: 0, row: 0, drop: 0.27)
        let first = try #require(finding(PassportScan.read(s.lines, today: today), .airport("0V4")))
        let crop = [PassportText("4/18/22", x: 0.1, y: 0.2, width: 0.6, height: 0.3)]
        #expect(!PassportScan.reread(first, crop: crop, today: today).dateIsGuess)
    }

    @Test func aCropWithNoDateKeepsTheFirstReading() throws {
        var s = spread()
        s.text("4/18/22", col: 0, row: 0, drop: 0.27)
        let first = try #require(finding(PassportScan.read(s.lines, today: today), .airport("0V4")))
        let f = PassportScan.reread(first, crop: [PassportText("Date", x: 0, y: 0, width: 1, height: 1)], today: today)
        #expect(f.day == CalendarDay(rawValue: "2022-04-18"))
    }

    /// More than one day fits "21322", and none fits the others.
    @Test(arguments: ["13/45/22", "21322", "134522", "13|45|22"])
    func digitsThatMakeNoDateAreShownToThePilot(_ digits: String) throws {
        for line in [digits, "Date \(digits)"] {
            let f = try dated(line)
            #expect(f.day == nil)
            #expect(f.dateText == digits)
            #expect(PassportScan.confirm(f, secondReading: nil, today: today).dateText == digits)
        }
    }

    @Test(arguments: ["W45", "N12345", "AMBASSADOR 2022", "22"])
    func otherWritingByTheDateIsNotAnUnclearDate(_ text: String) {
        var s = spread()
        s.text(text, col: 0, row: 0, drop: 0.27)
        #expect(finding(PassportScan.read(s.lines, today: today), .airport("0V4"))?.dateText == nil)
    }

    @Test func digitsOnlyTheCloseCropShowsAreShownToThePilot() throws {
        var s = spread()
        s.text("AMBASSADORS", col: 0, row: 0, drop: 0.12)
        let first = try #require(finding(PassportScan.read(s.lines, today: today), .airport("0V4")))
        #expect(first.dateText == nil)
        let crop = [PassportText("13/45/22", x: 0.2, y: 0.4, width: 0.5, height: 0.2)]
        #expect(PassportScan.reread(first, crop: crop, today: today).dateText == "13/45/22")
    }

    // MARK: A second reader

    private func dated(_ text: String) throws -> PassportScan.Finding {
        var s = spread()
        s.text(text, col: 0, row: 0, drop: 0.27)
        return try #require(finding(PassportScan.read(s.lines, today: today), .airport("0V4")))
    }

    @Test func readersThatAgreeConfirmTheDate() throws {
        let f = PassportScan.confirm(try dated("6/04/2026"), secondReading: "6/4/2026", today: today)
        #expect(f.dateConfirmed)
        #expect(!f.dateIsGuess)
    }

    @Test func readersThatDisagreeKeepTheFirstAndAskForACheck() throws {
        let f = PassportScan.confirm(try dated("6/04/2024"), secondReading: "6/04/2026", today: today)
        #expect(f.day == CalendarDay(rawValue: "2024-06-04"))
        #expect(!f.dateConfirmed)
        #expect(f.dateIsGuess)
    }

    @Test func aDateOnlyTheSecondReaderSawIsTakenAndChecked() throws {
        var s = spread()
        s.text("AMBASSADORS", col: 0, row: 0, drop: 0.15)
        let first = try #require(finding(PassportScan.read(s.lines, today: today), .airport("0V4")))
        let f = PassportScan.confirm(first, secondReading: "9/3/24", today: today)
        #expect(f.day == CalendarDay(rawValue: "2024-09-03"))
        #expect(f.dateIsGuess)
        #expect(!f.dateConfirmed)
    }

    @Test(arguments: ["NONE", "I can't read it", "1/1/2030"])
    func aSecondReaderWithNoDateLeavesTheDateToCheck(text: String) throws {
        let f = PassportScan.confirm(try dated("4/18/22"), secondReading: text, today: today)
        #expect(f.day == CalendarDay(rawValue: "2022-04-18"))
        #expect(f.dateIsGuess)
    }

    // MARK: Putting a scan into a pilot

    private static let may1 = CalendarDay(rawValue: "2022-05-01")
    private static let feb13 = CalendarDay(rawValue: "2022-02-13")
    private static let mar1 = CalendarDay(rawValue: "2022-03-01")

    /// Riley has KCHO dated May 1, KHEF with no date, KLYH dated May 1, and three fly-ins.
    private func riley() -> Pilot {
        var p = Pilot(id: "p1", name: "Riley", at: at(0))
        p.setStamp(.airport, "KCHO", stamped: true, day: Self.may1, at: at(1))
        p.setStamp(.airport, "KHEF", stamped: true, at: at(2))
        p.setStamp(.airport, "KLYH", stamped: true, day: Self.may1, at: at(3))
        p.setFlyIn(3, at: at(4))
        return p
    }

    /// A scan of KCHO dated Feb 13, KHEF dated Mar 1, KLYH with no date read, KORF, the
    /// Udvar-Hazy museum and the seminar.
    private let kept: PassportScan.Kept = [
        (.airport("KCHO"), feb13), (.airport("KHEF"), mar1), (.airport("KLYH"), nil),
        (.airport("KORF"), nil), (.museum("udvar"), may1), (.seminar, nil),
    ]

    @Test func aMergeAddsStampsAndKeepsThePilotsDates() {
        let after = PassportScan.apply(kept, to: riley(), mode: .merge, scannedDates: false, at: at(10))
        #expect(after.day(.airport, "KCHO") == Self.may1)
        #expect(after.airports["KCHO"]?.updatedAt == at(1), "untouched")
        #expect(after.day(.airport, "KHEF") == Self.mar1, "a missing date is filled")
        #expect(after.day(.airport, "KLYH") == Self.may1)
        #expect(after.has(.airport, "KORF"))
        #expect(after.day(.museum, "udvar") == Self.may1)
        #expect(after.seminar.value == 1)
        #expect(after.flyIn == Counter(value: 3, updatedAt: at(4)), "a box not scanned stays in a merge")
    }

    @Test func aMergeCanTakeThePassportsDates() {
        let after = PassportScan.apply(kept, to: riley(), mode: .merge, scannedDates: true, at: at(10))
        #expect(after.day(.airport, "KCHO") == Self.feb13)
        #expect(after.airports["KCHO"]?.updatedAt == at(10))
        #expect(after.day(.airport, "KLYH") == Self.may1, "a box read with no date never clears one")
    }

    @Test func anOverwriteMakesThePilotMatchTheScan() {
        var p = riley()
        p.setStamp(.museum, "vmt", stamped: true, at: at(5))
        let after = PassportScan.apply(kept, to: p, mode: .overwrite, scannedDates: false, at: at(10))
        #expect(after.day(.airport, "KCHO") == Self.feb13, "the passport's date")
        #expect(after.day(.airport, "KLYH") == Self.may1, "a box read with no date never clears one")
        #expect(after.has(.airport, "KORF"))
        #expect(!after.has(.museum, "vmt"), "a stamp the scan doesn't have is removed")
        #expect(after.museums["vmt"]?.updatedAt == at(10))
        #expect(after.flyIn.value == 0)
        #expect(after.seminar.value == 1)
    }

    @Test func anOverwriteKeepsAHigherCount() {
        var p = riley()
        p.setSeminar(2, at: at(5))
        let after = PassportScan.apply([(.seminar, nil)], to: p, mode: .overwrite, scannedDates: false, at: at(10))
        #expect(after.seminar == Counter(value: 2, updatedAt: at(5)))
    }

    @Test(arguments: [ScanMode.merge, .overwrite])
    func theChangesListWhatHappenedToEachPlace(mode: ScanMode) {
        var p = riley()
        p.setStamp(.museum, "vmt", stamped: true, day: Self.mar1, at: at(5))
        let after = PassportScan.apply(kept, to: p, mode: mode, scannedDates: false, at: at(10))
        let changes = PassportScan.changes(from: p, to: after, kept: kept)
        func kind(_ place: PassportPlace) -> ScanChange.Kind? { changes.first { $0.place == place }?.kind }
        #expect(kind(.airport("KORF")) == .added)
        #expect(kind(.airport("KHEF")) == .redated(from: nil))
        #expect(kind(.airport("KLYH")) == .unchanged)
        #expect(kind(.museum("udvar")) == .added)
        #expect(kind(.seminar) == .added)
        switch mode {
        case .merge:
            #expect(kind(.airport("KCHO")) == .unchanged)
            #expect(!changes.contains { $0.kind == .removed })
        case .overwrite:
            #expect(kind(.airport("KCHO")) == .redated(from: Self.may1))
            #expect(changes.filter { $0.kind == .removed }.map(\.place) == [.museum("vmt"), .flyIn])
            #expect(changes.first { $0.place == .museum("vmt") }?.day == Self.mar1, "the date it had")
        }
    }

    @Test func datesDifferOnlyWhenBothHaveOne() {
        #expect(PassportScan.datesDiffer(kept, from: riley()))
        let same: PassportScan.Kept = [(.airport("KCHO"), Self.may1), (.airport("KHEF"), Self.mar1)]
        #expect(!PassportScan.datesDiffer(same, from: riley()))
    }
}
