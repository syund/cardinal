// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import Foundation

/// A line of text read from a photo of a printed passport page. The box is in the photo's
/// normalized coordinates with the origin at the bottom left, as Vision gives it.
public struct PassportText: Equatable, Codable, Sendable {
    public var text: String
    public var confidence: Double
    public var x: Double, y: Double, width: Double, height: Double

    public init(_ text: String, confidence: Double = 1, x: Double, y: Double, width: Double, height: Double) {
        self.text = text
        self.confidence = confidence
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    var midX: Double { x + width / 2 }
    var midY: Double { y + height / 2 }
    var top: Double { y + height }
}

/// What a printed passport box is for.
public enum PassportPlace: Hashable, Sendable {
    case airport(String)
    case museum(String)
    case seminar
    case flyIn
}

/// Reads photographed passport pages into proposed stamps. Every box is found by its printed
/// name, never by the airport identifier on the stamp: stamps are hand-inked, upside down or
/// smudged, and some carry an identifier that is not the airport's (Luray's reads W45, the
/// Udvar-Hazy museum's reads IAD). A box counts as stamped when the stamp's words or a
/// handwritten date can be read in it. A stamp seen through from the facing page reads
/// backwards and gives no words, so it does not count.
public enum PassportScan {
    /// One box the scan found something in.
    public struct Finding: Identifiable, Equatable, Sendable {
        public enum Evidence: Equatable, Sendable {
            /// The stamp's words, a date, or both, read clearly.
            case clear
            /// Only faint marks; the box may hold a stamp.
            case faint
        }
        public let place: PassportPlace
        public var evidence: Evidence
        /// The date as read, when it makes a real day no later than the scan.
        public var day: CalendarDay?
        /// The handwriting the date came from, or digits by "Date" that make no date, shown so the
        /// pilot can check it.
        public var dateText: String?
        /// Whether the handwriting could be read more than one way.
        public var dateIsGuess: Bool
        /// Whether a second, independent reader of the photo found the same date.
        public var dateConfirmed = false
        /// The box on the page, for showing the photo of it.
        public var box: PassportText
        /// Where the box's date is written, to read again from a close crop: handwriting
        /// read from the whole page comes out wrong more often.
        public var dateArea: PassportText
        public var id: PassportPlace { place }
    }

    /// Everything read from one photo.
    public struct Page: Equatable, Sendable {
        public var findings: [Finding]
        /// Printed boxes seen with nothing in them.
        public var empty: [PassportPlace]
        /// Whether a box with no printed name holds a stamp (an older passport has blank boxes).
        public var unnamedStamp: Bool
    }

    // MARK: Printed names

    /// Phrases printed in the passport's boxes, in both editions seen. A phrase matches a line
    /// of text that contains it, ignoring case, spaces and punctuation; the longest match wins.
    /// Boxes for places no longer in the program (Grundy, Marks Municipal, the Virginia
    /// Aviation Museum) are listed with no place, so their stamps are never given to another.
    static let labels: [(phrase: String, place: PassportPlace?)] = [
        ("Accomack Co", .airport("KMFV")),
        ("Blackstone AAF", .airport("KBKT")),
        ("Blue Ridge Airport", .airport("KMTV")),
        ("Bridgewater Air Park", .airport("KVBW")),
        ("Brookneal-Campbell", .airport("0V4")),
        ("Charlottesville-Albemarle", .airport("KCHO")),
        ("Chesterfield County", .airport("KFCI")),
        ("Richmond Executive", .airport("KFCI")),
        ("Crewe Municipal", .airport("W81")),
        ("Chase City Municipal", .airport("KCXE")),
        ("Chesapeake Regional", .airport("KCPK")),
        ("Culpeper Regional", .airport("KCJR")),
        ("Danville Regional", .airport("KDAN")),
        ("Dinwiddie County", .airport("KPTB")),
        ("Emporia-Greensville", .airport("KEMV")),
        ("Falwell Airport", .airport("W24")),
        ("Farmville Regional", .airport("KFVX")),
        ("Franklin Municipal", .airport("KFKN")),
        ("Front Royal-Warren", .airport("KFRR")),
        ("Gordonsville Municipal", .airport("KGVE")),
        ("Grundy Municipal", nil),
        ("Hampton Roads Executive", .airport("KPVG")),
        ("Hanover Co", .airport("KOFP")),
        ("Hummel Field", .airport("W75")),
        ("Ingalls Field", .airport("KHSP")),
        ("Lake Anna", .airport("7W4")),
        ("Lake Country", .airport("W63")),
        ("Lawrenceville-Brunswick", .airport("KLVL")),
        ("Lee Co", .airport("0VG")),
        ("Leesburg Executive", .airport("KJYO")),
        ("Lonesome Pine", .airport("KLNP")),
        ("Louisa Co", .airport("KLKU")),
        ("Lunenburg Co", .airport("W31")),
        ("Luray Caverns", .airport("KLUA")),
        ("Lynchburg Regional", .airport("KLYH")),
        ("Manassas Regional", .airport("KHEF")),
        ("Marks Municipal", nil),
        ("Mecklenburg-Brunswick", .airport("KAVC")),
        ("Middle Peninsula", .airport("KFYJ")),
        ("Mountain Empire", .airport("KMKJ")),
        ("New Market", .airport("8W2")),
        ("New River Valley", .airport("KPSK")),
        ("New Kent Co", .airport("W96")),
        ("New London", .airport("W90")),
        ("Newport News-Williamsburg", .airport("KPHF")),
        ("Norfolk International", .airport("KORF")),
        ("Orange Co", .airport("KOMH")),
        ("Richmond International", .airport("KRIC")),
        ("Roanoke Regional", .airport("KROA")),
        ("Shannon Airport", .airport("KEZF")),
        ("Shenandoah Valley", .airport("KSHD")),
        ("Smith Mountain Lake", .airport("W91")),
        ("Stafford Regional", .airport("KRMN")),
        ("Suffolk Executive", .airport("KSFQ")),
        ("Tangier Island", .airport("KTGI")),
        ("Tappahannock-Essex", .airport("KXSA")),
        ("Tazewell Co", .airport("KJFZ")),
        ("Twin Co", .airport("KHLX")),
        ("Virginia Highlands", .airport("KVJI")),
        ("VA Tech/Montgomery", .airport("KBCB")),
        ("Wakefield Municipal", .airport("KAKQ")),
        ("Warrenton-Fauquier", .airport("KHWY")),
        ("Washington Dulles", .airport("KIAD")),
        ("Reagan", .airport("KDCA")),
        ("Washington National", .airport("KDCA")),
        ("Williamsburg-Jamestown", .airport("KJGG")),
        ("Winchester Regional", .airport("KOKV")),
        ("Waynesboro/Eagles Nest", .airport("W13")),
        ("Eagles Nest", .airport("W13")),
        ("William M. Tuck", .airport("W78")),
        ("Campbell Field", .airport("9VG")),
        ("Science Museum of", .museum("smv")),
        ("Military Aviation Museum", .museum("milav")),
        ("National Museum of the", .museum("usmc")),
        ("Marine Corps", .museum("usmc")),
        ("U.S. Army Transportation", .museum("army")),
        ("Udvar-Hazy", .museum("udvar")),
        ("National Air & Space Museum", .museum("udvar")),
        ("Virginia Museum of", .museum("vmt")),
        ("Virginia Air & Space", .museum("vasc")),
        ("Shannon Air Museum", .museum("shannon")),
        ("Air Power Park", .museum("airpwr")),
        ("Virginia Aviation Museum", nil),
        ("Fly-In", .flyIn),
        ("Safety Seminar", .seminar),
        ("Aviation Safety", .seminar),
    ]

    static func key(_ s: String) -> String {
        String(s.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
    }

    private static let keyedLabels = labels.map { (key: key($0.phrase), place: $0.place) }

    /// A printed name found on the page, with the part of the line it takes up.
    struct Label {
        let place: PassportPlace?
        let box: PassportText
    }

    /// The printed names in one line. Two names side by side can come back as one line
    /// ("Brookneal-Campbell Co. |Charlottesville-Albemarle"); each gets its share of the box.
    static func labels(in line: PassportText) -> [Label] {
        let text = line.text
        let lineKey = key(text)
        guard !lineKey.isEmpty else { return [] }
        // Every phrase found, longest first, without overlaps.
        var taken: [Range<String.Index>] = []
        var found: [(range: Range<String.Index>, place: PassportPlace?)] = []
        for label in keyedLabels.sorted(by: { $0.key.count > $1.key.count }) {
            var start = lineKey.startIndex
            while let r = lineKey.range(of: label.key, range: start..<lineKey.endIndex) {
                if !taken.contains(where: { $0.overlaps(r) }) {
                    taken.append(r)
                    found.append((r, label.place))
                }
                start = r.upperBound
            }
        }
        // A letter read wrong ("Shannon Aurport") still finds its name, when no exact one did.
        if found.isEmpty, lineKey.count >= 5,
            let near = keyedLabels.compactMap({ label -> (Range<String.Index>, PassportPlace?, Int)? in
                guard let (r, cost) = nearestMatch(of: label.key, in: lineKey), cost <= allowedErrors(label.key)
                else { return nil }
                return (r, label.place, cost)
            }).min(by: { $0.2 < $1.2 })
        {
            found.append((near.0, near.1))
        }
        // Stamps say "VIRGINIA AVIATION" in capitals; printed names are never all capitals.
        if found.isEmpty || text == text.uppercased() { return [] }
        let total = Double(lineKey.count)
        return found.sorted { $0.range.lowerBound < $1.range.lowerBound }.map { f in
            if found.count == 1 { return Label(place: f.place, box: line) }
            let a = Double(lineKey.distance(from: lineKey.startIndex, to: f.range.lowerBound)) / total
            let b = Double(lineKey.distance(from: lineKey.startIndex, to: f.range.upperBound)) / total
            var box = line
            box.x = line.x + line.width * a
            box.width = line.width * (b - a)
            box.text = String(lineKey[f.range])
            return Label(place: f.place, box: box)
        }
    }

    private static func allowedErrors(_ key: String) -> Int { key.count < 8 ? 0 : key.count < 14 ? 1 : 2 }

    /// The part of `text` closest to `pattern`, and how many letters differ (edits), when the
    /// pattern may start and end anywhere in the text.
    static func nearestMatch(of pattern: String, in text: String) -> (Range<String.Index>, Int)? {
        let p = Array(pattern)
        let t = Array(text)
        guard !p.isEmpty, !t.isEmpty else { return nil }
        // cost[j]: edits to match the pattern so far ending at t[j-1]; start[j]: where that match began.
        var cost = [Int](repeating: 0, count: t.count + 1)
        var start = Array(0...t.count)
        for i in 1...p.count {
            let prevCost = cost
            let prevStart = start
            cost[0] = i
            start[0] = 0
            for j in 1...t.count {
                let sub = prevCost[j - 1] + (p[i - 1] == t[j - 1] ? 0 : 1)
                let del = prevCost[j] + 1
                let ins = cost[j - 1] + 1
                if sub <= del && sub <= ins {
                    cost[j] = sub
                    start[j] = prevStart[j - 1]
                } else if del <= ins {
                    cost[j] = del
                    start[j] = prevStart[j]
                } else {
                    cost[j] = ins
                    start[j] = start[j - 1]
                }
            }
        }
        guard let end = (1...t.count).min(by: { cost[$0] < cost[$1] }) else { return nil }
        let lo = text.index(text.startIndex, offsetBy: start[end])
        let hi = text.index(text.startIndex, offsetBy: end)
        return (lo..<hi, cost[end])
    }

    // MARK: Stamp words

    private static let stampWords = ["ambassadors", "virginiaaviation"]

    /// Whether a line looks like part of a stamp's lettering: five letters in a row from
    /// "AMBASSADORS" or "VIRGINIA AVIATION" ("MBASSADORO", "ARGINIA", "AVIAT").
    static func isStampText(_ line: PassportText) -> Bool {
        let k = key(line.text)
        // Stamps are lettered in capitals; the second line of a printed name ("Virginia",
        // "at Virginia Beach Airport") is not.
        guard k.count >= 4, !line.text.contains(where: \.isLowercase) else { return false }
        let chars = Array(k)
        for word in stampWords {
            let w = Array(word)
            for len in stride(from: min(w.count, chars.count), through: 5, by: -1) {
                for i in 0...(w.count - len) where k.contains(String(w[i..<(i + len)])) { return true }
            }
        }
        return false
    }

    /// Lines that may be a faint stamp: confident capitals or digits that are not the rest of a
    /// printed name ("Center", "Co.") or a smudged "Date". A stamp seen through from the facing
    /// page reads backwards and comes back as low-confidence noise, so it is not one.
    static func isMark(_ line: PassportText) -> Bool {
        let k = key(line.text)
        return k.count >= 2 && line.confidence >= 0.5 && !line.text.contains(where: \.isLowercase)
            && !(k.hasPrefix("da") && k.count <= 5)
    }

    // MARK: Dates

    /// The handwritten date in a line, read month first as written in the US. Separators may be
    /// "/", "-" or "."; a year may have two or four digits. Handwriting with no separators
    /// ("21322" for 2/13/22, where the slashes vanished or read as ones) is read every way it
    /// can be and kept only when exactly one reading is a real day; that day is a guess.
    public static func date(in text: String, notAfter today: CalendarDay) -> (day: CalendarDay, guess: Bool)? {
        // Anything after the date (initials) is not part of it.
        let groups = text.split(whereSeparator: { !$0.isNumber && !"/-.".contains($0) })
            .map(String.init).filter { $0.contains(where: \.isNumber) }
        guard let token = groups.max(by: { $0.count < $1.count }) else { return nil }
        let parts = token.split(whereSeparator: { "/-.".contains($0) }).map(String.init)
        if parts.count == 3 {
            if let day = day(parts[0], parts[1], parts[2], today) { return (day, false) }
            // A grid line beside the month reads as a leading 1 ("16/04/2026" for 6/04/2026).
            if parts[0].count == 2, parts[0].hasPrefix("1"),
                let day = day(String(parts[0].dropFirst()), parts[1], parts[2], today)
            {
                return (day, true)
            }
            return nil
        }
        let digits = token.filter(\.isNumber)
        guard parts.count == 1, (4...8).contains(digits.count) else { return nil }
        let readings = Set(splits(digits).compactMap { day($0.0, $0.1, $0.2, today) })
        return readings.count == 1 ? (readings.first!, true) : nil
    }

    /// Digits written like a date that make none, such as "13/45/22", or "21322" where the slashes
    /// vanished and more than one day fits.
    private static func unclearDate(_ line: PassportText) -> String? {
        guard line.text.count(where: \.isNumber) >= 3, let first = line.text.firstIndex(where: \.isNumber) else {
            return nil
        }
        let text = String(line.text[first...]).trimmed
        if text.contains(where: { "/-.".contains($0) }) { return text }
        // Nothing else may stand on the line, or "W45" and the like would look like dates.
        let before = key(String(line.text[..<first]))
        let isAlone = (before.isEmpty || before == "date") && !text.contains(where: \.isLetter)
        return isAlone && (4...8).contains(text.count(where: \.isNumber)) ? text : nil
    }

    /// Every way to cut a run of digits into month, day and year, with or without a "1" that
    /// was a slash between them.
    private static func splits(_ s: String) -> [(String, String, String)] {
        let d = Array(s)
        var out: [(String, String, String)] = []
        for m in 1...2 {
            for skip1 in [false, true] {
                let ds = m + (skip1 ? 1 : 0)
                for dl in 1...2 {
                    for skip2 in [false, true] {
                        let ys = ds + dl + (skip2 ? 1 : 0)
                        let yl = d.count - ys
                        guard ys <= d.count, yl == 2 || yl == 4 else { continue }
                        if skip1 && d[m] != "1" { continue }
                        if skip2 && d[ds + dl] != "1" { continue }
                        out.append((String(d[0..<m]), String(d[ds..<(ds + dl)]), String(d[ys...])))
                    }
                }
            }
        }
        return out
    }

    private static func day(_ m: String, _ d: String, _ y: String, _ today: CalendarDay) -> CalendarDay? {
        guard (1...2).contains(m.count), (1...2).contains(d.count), y.count == 2 || y.count == 4,
            let mi = Int(m), let di = Int(d), var yi = Int(y)
        else { return nil }
        if y.count == 2 { yi += 2000 }
        var c = DateComponents(year: yi, month: mi, day: di)
        c.calendar = Calendar(identifier: .gregorian)
        guard yi >= 2000, c.isValidDate,
            let day = CalendarDay(rawValue: String(format: "%04d-%02d-%02d", yi, mi, di)), day <= today
        else { return nil }
        return day
    }

    // MARK: The way up

    /// How many quarter turns clockwise a photo needs for its text to read left to right, from the
    /// direction each line reads in, in pixels with y up, and how many letters it has. Printed names
    /// outweigh a stamp put on at an angle. Text is read whichever way it lies, but boxes are told
    /// apart by what is above and below them.
    public static func quarterTurns(_ lines: [(dx: Double, dy: Double, letters: Int)]) -> Int {
        var votes = [0, 0, 0, 0]
        for line in lines where line.dx != 0 || line.dy != 0 {
            // Reading upward needs one turn clockwise, right to left two, downward three.
            let turns = abs(line.dx) >= abs(line.dy) ? (line.dx > 0 ? 0 : 2) : (line.dy > 0 ? 1 : 3)
            votes[turns] += line.letters
        }
        return votes.indices.max { votes[$0] < votes[$1] || (votes[$0] == votes[$1] && $0 > $1) } ?? 0
    }

    // MARK: Boxes

    /// Reads one photo. `today` is the latest a date may be.
    public static func read(_ lines: [PassportText], today: CalendarDay) -> Page {
        var labels: [Label] = []
        var dateWords: [PassportText] = []
        var others: [PassportText] = []
        for line in lines {
            let found = Self.labels(in: line)
            if !found.isEmpty {
                labels += found
            } else if key(line.text) == "date" {
                dateWords.append(line)
            } else if key(line.text).hasPrefix("date") || key(line.text).hasSuffix("date") {
                // "Date 10/12/26" read as one line: the word and the handwriting beside it.
                dateWords.append(line)
                others.append(line)
            } else {
                others.append(line)
            }
        }
        // Names printed over two lines ("National Museum of the" / "Marine Corps") are one box.
        labels = merged(labels)
        let column = columnWidth(labels)

        /// The printed name a point sits under: the nearest above it in the same column.
        func owner(ofX x: Double, y: Double) -> Label? {
            labels.filter { $0.box.y > y && abs($0.box.midX - x) < column / 2 }
                .min { $0.box.y - y < $1.box.y - y }
        }
        /// The box's "Date" line: the first "Date" below the name in its column.
        func dateWord(of label: Label) -> PassportText? {
            dateWords.filter { $0.top < label.box.y && abs($0.midX - label.box.midX) < column / 2 }
                .max { $0.y < $1.y }
        }
        /// Whether a line lies wholly below the box's "Date" line, in the next (unnamed) box.
        func belowDateLine(_ line: PassportText, of label: Label) -> Bool {
            guard let word = dateWord(of: label) else { return false }
            let rowGap = max(label.box.y - word.top, 0.05)
            return line.top < word.y - rowGap * 0.35
        }

        var byPlace: [PassportPlace: Finding] = [:]
        var unnamed = 0
        var seenNamed: [PassportPlace] = []
        for label in labels {
            guard let place = label.place else { continue }
            seenNamed.append(place)
            byPlace[place] =
                byPlace[place]
                ?? Finding(
                    place: place, evidence: .faint, day: nil, dateText: nil, dateIsGuess: false,
                    box: cellBox(label, dateWord(of: label), column),
                    dateArea: dateArea(label, dateWord(of: label), column))
        }
        var hasStamp: Set<PassportPlace> = []
        var hasMark: Set<PassportPlace> = []
        for line in others {
            // A date belongs to the box whose "Date" line it is written by; that may be just
            // above or below the line, and below it sits the next box's name.
            if let parsed = date(in: line.text, notAfter: today) {
                // The handwriting can hide the word, so only a "Date" close by counts.
                let near = dateWords.filter { abs($0.midX - line.midX) < column / 2 && abs($0.midY - line.midY) < 0.08 }
                    .min { distance(line, $0) < distance(line, $1) }
                let point = near ?? line
                guard let label = owner(ofX: point.midX, y: point.midY) else { continue }
                // A "Date" line that is not this name's own belongs to a box with no name.
                if let near, dateWord(of: label) != near {
                    unnamed += 1
                    continue
                }
                // Nor is a date below this name's own line, whose "Date" could not be read.
                if near == nil, belowDateLine(line, of: label) {
                    unnamed += 1
                    continue
                }
                guard let place = label.place else { continue }
                if byPlace[place]?.day == nil {
                    byPlace[place]?.day = parsed.day
                    byPlace[place]?.dateIsGuess = parsed.guess
                    byPlace[place]?.dateText = line.text
                    // The crop that reads best is the handwriting with a margin round it.
                    let pad = 0.04
                    byPlace[place]?.dateArea = PassportText(
                        "", x: max(0, line.x - pad), y: max(0, line.y - pad),
                        width: min(1, line.width + pad * 2), height: min(1, line.height + pad * 2))
                }
                continue
            }
            guard let label = owner(ofX: line.midX, y: line.midY) else { continue }
            let stamp = isStampText(line) && line.confidence >= 0.5
            if belowDateLine(line, of: label) {
                if stamp { unnamed += 1 }
                continue
            }
            guard let place = label.place else { continue }
            if let digits = unclearDate(line), dateWord(of: label).map({ abs($0.midY - line.midY) < 0.08 }) == true,
                byPlace[place]?.dateText == nil
            {
                byPlace[place]?.dateText = digits
                if line.confidence >= 0.5 { hasMark.insert(place) }
            }
            if stamp {
                hasStamp.insert(place)
            } else if isMark(line) {
                hasMark.insert(place)
            }
        }
        var findings: [Finding] = []
        var empty: [PassportPlace] = []
        for place in seenNamed {
            guard var f = byPlace[place] else { continue }
            if hasStamp.contains(place) || f.day != nil {
                f.evidence = .clear
            } else if hasMark.contains(place) {
                f.evidence = .faint
            } else {
                empty.append(place)
                continue
            }
            findings.append(f)
        }
        return Page(findings: findings, empty: empty, unnamedStamp: unnamed > 0)
    }

    /// The area around a box's "Date" line, where the date is written above or below it.
    private static func dateArea(_ label: Label, _ dateWord: PassportText?, _ column: Double) -> PassportText {
        let mid = dateWord?.midY ?? max(0.05, label.box.y - 0.25)
        let half = 0.065
        return PassportText(
            "", x: max(0, label.box.midX - column / 2), y: max(0, mid - half), width: column, height: half * 2)
    }

    /// Reads the date again from the lines found in a close crop of `finding.dateArea`. A
    /// clearer reading replaces the first; one that is no date leaves it.
    public static func reread(_ finding: Finding, crop lines: [PassportText], today: CalendarDay) -> Finding {
        var f = finding
        let readings = lines.compactMap { line in date(in: line.text, notAfter: today).map { (line, $0) } }
        guard let best = readings.min(by: { $0.1.guess == $1.1.guess ? false : !$0.1.guess }) else {
            if f.day == nil && f.dateText == nil {
                f.dateText = lines.lazy.filter { $0.confidence >= 0.5 }.compactMap(unclearDate).first
            }
            return f
        }
        // Vision is as sure of a misread date as of a right one, so the pilot is asked to check
        // whenever either reading was a guess or the two disagree.
        let disagree = f.day != nil && f.day != best.1.day
        if f.day == nil || f.dateIsGuess || !best.1.guess {
            f.dateIsGuess = f.dateIsGuess || best.1.guess || disagree
            f.day = best.1.day
            f.dateText = best.0.text
            // A guess at faint handwriting can be read out of nothing, so it proves no stamp.
            if !best.1.guess { f.evidence = .clear }
        } else if disagree {
            f.dateIsGuess = true
        }
        return f
    }

    /// Settles the date with a second reader's answer for the same box (the on-device language
    /// model, which reads handwriting differently from text recognition). Each reader alone
    /// misreads about one date in nine, often by the year, with full confidence; when the two
    /// agree they have been right every time seen. So only an agreed date is confirmed, a date
    /// only one of them read is taken but left to check, and a disagreement keeps the first
    /// reading and is left to check. A faint box is clear only once both read the same date in it.
    public static func confirm(_ finding: Finding, secondReading text: String?, today: CalendarDay) -> Finding {
        var f = finding
        let second = text.flatMap { date(in: $0, notAfter: today)?.day }
        switch (f.day, second) {
        case (let first?, let second?) where first == second:
            f.dateConfirmed = true
            f.dateIsGuess = false
            f.evidence = .clear
        case (nil, let second?):
            f.day = second
            f.dateText = text
            f.dateIsGuess = true
        default:
            if f.day != nil { f.dateIsGuess = true }
        }
        return f
    }

    private static func distance(_ a: PassportText, _ b: PassportText) -> Double {
        let dx = a.midX - b.midX
        let dy = a.midY - b.midY
        return (dx * dx + dy * dy * 4).squareRoot()
    }

    /// Joins a name's second line to its first: the same place directly below it.
    private static func merged(_ labels: [Label]) -> [Label] {
        var out: [Label] = []
        for label in labels.sorted(by: { $0.box.y > $1.box.y }) {
            if let i = out.firstIndex(where: {
                $0.place == label.place && abs($0.box.midX - label.box.midX) < 0.08
                    && $0.box.y - label.box.top < 0.04
            }) {
                var box = out[i].box
                let bottom = min(box.y, label.box.y)
                box.height = box.top - bottom
                box.y = bottom
                out[i] = Label(place: out[i].place, box: box)
            } else {
                out.append(label)
            }
        }
        return out
    }

    /// How far apart neighbouring boxes are across the page.
    private static func columnWidth(_ labels: [Label]) -> Double {
        var gaps: [Double] = []
        for a in labels {
            let row = labels.filter { abs($0.box.midY - a.box.midY) < 0.03 && $0.box.midX > a.box.midX }
            if let next = row.min(by: { $0.box.midX < $1.box.midX }) { gaps.append(next.box.midX - a.box.midX) }
        }
        guard !gaps.isEmpty else { return 0.3 }
        return gaps.sorted()[gaps.count / 2]
    }

    /// The box from its printed name down past its "Date" line, for showing the photo of it.
    private static func cellBox(_ label: Label, _ dateWord: PassportText?, _ column: Double) -> PassportText {
        let bottom = dateWord.map { $0.y - $0.height * 2 } ?? max(0, label.box.y - 0.3)
        let top = label.box.top + 0.01
        return PassportText(
            label.box.text, x: label.box.midX - column / 2, y: bottom, width: column, height: top - bottom)
    }
}
