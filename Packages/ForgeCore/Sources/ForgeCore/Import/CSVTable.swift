import Foundation

/// A table from a text file with a header, as other apps export it.
public struct CSVTable: Sendable {
    /// Lowercase and without spaces around.
    public let header: [String]
    public let rows: [[String]]

    /// Reads quotes, doubled quotes, line breaks inside quotes, and a comma, a semicolon or a tab between the fields. Nil without a header and a row.
    public init?(_ text: String) {
        var bytes = Array(text.utf8)
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { bytes.removeFirst(3) }
        let quote = UInt8(ascii: "\""), lf = UInt8(ascii: "\n"), cr = UInt8(ascii: "\r")
        // The separator is the one found most often in the first line, outside quotes.
        var counts: [UInt8: Int] = [UInt8(ascii: ","): 0, UInt8(ascii: ";"): 0, UInt8(ascii: "\t"): 0], quoted = false
        for byte in bytes {
            if byte == quote { quoted.toggle() } else if !quoted {
                if byte == lf || byte == cr { break }
                if counts[byte] != nil { counts[byte]! += 1 }
            }
        }
        guard let separator = counts.max(by: { ($0.value, $1.key) < ($1.value, $0.key) }), separator.value > 0 else { return nil }

        var all: [[String]] = [], row: [String] = [], field: [UInt8] = []
        func string(_ bytes: [UInt8]) -> String { String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) }
        func endRow() {
            row.append(string(field))
            field = []
            if row.contains(where: { !$0.isEmpty }) { all.append(row) }
            row = []
        }
        quoted = false
        var n = 0
        while n < bytes.count {
            let byte = bytes[n]
            if quoted {
                if byte == quote {
                    if n + 1 < bytes.count, bytes[n + 1] == quote {
                        field.append(quote)
                        n += 1
                    } else { quoted = false }
                } else { field.append(byte) }
            } else if byte == quote {
                quoted = true
            } else if byte == separator.key {
                row.append(string(field))
                field = []
            } else if byte == lf || byte == cr {
                endRow()
            } else { field.append(byte) }
            n += 1
        }
        endRow()
        guard all.count > 1 else { return nil }
        header = all[0].map { $0.lowercased() }
        rows = Array(all.dropFirst())
    }

    /// The first column with one of the names. Nil when there is none.
    func column(_ names: String...) -> Int? { names.lazy.compactMap { header.firstIndex(of: $0) }.first }
}

/// The workouts found in a file from another app. Nothing is saved yet.
public struct WorkoutFile: Sendable {
    public enum Source: String, Sendable {
        case strong, hevy
        public var title: String { self == .strong ? "Strong" : "Hevy" }
    }
    public struct Item: Hashable, Sendable {
        /// As written in the file, such as "Bench Press (Barbell)".
        public var name: String
        public var notes: String
        public var sets: [SetRecord]
    }
    public struct Session: Hashable, Sendable, Identifiable {
        public var name: String
        public var start: Date
        public var end: Date
        public var notes: String
        public var items: [Item]
        public var id: Date { start }
    }
    public enum Failure: Error, Equatable, Sendable {
        case unknownFormat, noWorkouts
        public var text: String {
            switch self {
            case .unknownFormat: "To nie jest plik z eksportu Strong ani Hevy."
            case .noWorkouts: "W pliku nie ma żadnego treningu, który da się odczytać."
            }
        }
    }

    public var source: Source
    /// Oldest first.
    public var sessions: [Session]
    /// The file doesn't say whether it counts in kilograms or pounds, so the user has to.
    public var needsUnit: Bool
    /// Rows with an unreadable date, or with neither repetitions nor time.
    public var skippedRows: Int

    public var setCount: Int { sessions.flatMap(\.items).map(\.sets.count).reduce(0, +) }
    /// Every exercise name of the file and its number of sets, the most used first.
    public var names: [(name: String, sets: Int)] {
        Dictionary(sessions.flatMap(\.items).map { ($0.name, $0.sets.count) }, uniquingKeysWith: +).map { ($0.key, $0.value) }.sorted { ($1.1, $0.0) < ($0.1, $1.0) }
    }

    /// `unit` counts only for a file that doesn't name its unit.
    public init(_ text: String, unit: WeightUnit = .kg, now: Date = .now, calendar: Calendar = .current) throws {
        guard let table = CSVTable(text) else { throw Failure.unknownFormat }
        let reader = Reader(table: table, now: now, calendar: calendar)
        if table.column("exercise_title") != nil, table.column("start_time") != nil {
            source = .hevy
            (sessions, skippedRows, needsUnit) = reader.hevy(unit)
        } else if table.column("exercise name") != nil, table.column("date") != nil, table.column("set order") != nil {
            source = .strong
            (sessions, skippedRows, needsUnit) = reader.strong(unit)
        } else { throw Failure.unknownFormat }
        guard !sessions.isEmpty else { throw Failure.noWorkouts }
    }

    /// Workouts that aren't in the history yet. A workout counts as known when it overlaps one, or when one of the same day has at least half of its exercises.
    /// `resolve` gives the slug that a name was matched with.
    public func new(besides history: [(start: Date, end: Date, slugs: Set<String>)], resolve: (String) -> String?, calendar: Calendar = .current) -> [Session] {
        let days = Dictionary(grouping: history) { calendar.startOfDay(for: $0.start) }
        return sessions.filter { session in
            let day = calendar.startOfDay(for: session.start)
            let near = (days[day] ?? []) + (calendar.date(byAdding: .day, value: -1, to: day).flatMap { days[$0] } ?? [])
            let slugs = Set(session.items.compactMap { resolve($0.name) })
            return !near.contains { old in
                if session.start < max(old.end, old.start.addingTimeInterval(60)), old.start < max(session.end, session.start.addingTimeInterval(60)) { return true }
                return calendar.isDate(old.start, inSameDayAs: session.start) && !slugs.isEmpty && slugs.intersection(old.slugs).count * 2 >= slugs.count
            }
        }
    }
}

private struct Reader {
    let table: CSVTable, now: Date, calendar: Calendar
    private static let longest: TimeInterval = 12 * 3600, usual: TimeInterval = 3600

    /// A row, with fields that may be missing.
    private func value(_ row: [String], _ column: Int?) -> String { column.flatMap { row.indices.contains($0) ? row[$0] : nil } ?? "" }
    /// Some exports write help from a machine as a negative weight.
    private func number(_ text: String) -> Double {
        var text = text.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("-") { text.removeFirst() }
        return NumberText.parse(text) ?? 0
    }
    private func whole(_ text: String, max limit: Double) -> Int {
        let value = number(text).rounded()
        return value <= limit ? Int(value) : 0
    }
    private func set(weightKg: Double, reps: String, seconds: String, meters: Double, rpe: String, isWarmup: Bool) -> SetRecord? {
        let reps = whole(reps, max: 1000), seconds = whole(seconds, max: 86_400), effort = number(rpe)
        guard reps > 0 || seconds > 0 || meters > 0 else { return nil }
        return SetRecord(weightKg: weightKg <= 1500 ? weightKg : 0, reps: reps, seconds: seconds, rpe: (1...10).contains(effort) ? effort : nil, isWarmup: isWarmup, distanceMeters: meters > 0 && meters < 1_000_000 ? meters : nil)
    }

    private func isPlausible(_ date: Date) -> Bool { date <= now && date > Date(timeIntervalSince1970: 946_684_800) }
    /// A workout that ended before it began, or lasted half a day, has a wrong end.
    private func end(_ start: Date, _ length: TimeInterval?) -> Date {
        let length = length.flatMap { $0 > 0 && $0 <= Self.longest ? $0 : nil } ?? Self.usual
        return min(start.addingTimeInterval(length), max(now, start))
    }

    /// Puts the rows of one workout together, in the order of the file.
    private struct Builder {
        var sessions: [String: WorkoutFile.Session] = [:]
        mutating func add(_ set: SetRecord, exercise: String, notes: String, key: String, make: () -> WorkoutFile.Session) {
            var session = sessions[key] ?? make()
            if let last = session.items.indices.last, session.items[last].name == exercise {
                session.items[last].sets.append(set)
                if session.items[last].notes.isEmpty { session.items[last].notes = notes }
            } else { session.items.append(.init(name: exercise, notes: notes, sets: [set])) }
            sessions[key] = session
        }
        var sorted: [WorkoutFile.Session] { sessions.values.sorted { ($0.start, $0.name) < ($1.start, $1.name) } }
    }

    func hevy(_ unit: WeightUnit) -> ([WorkoutFile.Session], Int, Bool) {
        let kg = table.column("weight_kg"), lb = table.column("weight_lbs", "weight_lb"), plain = table.column("weight")
        let km = table.column("distance_km"), miles = table.column("distance_miles", "distance_mi"), metres = table.column("distance_meters")
        let title = table.column("title"), start = table.column("start_time"), stop = table.column("end_time"), about = table.column("description")
        let exercise = table.column("exercise_title"), notes = table.column("exercise_notes"), type = table.column("set_type")
        let reps = table.column("reps"), seconds = table.column("duration_seconds"), rpe = table.column("rpe")
        var builder = Builder(), skipped = 0
        for row in table.rows {
            let name = value(row, exercise)
            let weight = !value(row, kg).isEmpty ? number(value(row, kg)) : !value(row, lb).isEmpty ? WeightUnit.lb.toKg(number(value(row, lb))) : unit.toKg(number(value(row, plain)))
            let distance = !value(row, metres).isEmpty ? number(value(row, metres)) : !value(row, km).isEmpty ? number(value(row, km)) * 1000 : number(value(row, miles)) * 1609.344
            guard !name.isEmpty, let from = date(value(row, start)), isPlausible(from),
                  let set = set(weightKg: weight, reps: value(row, reps), seconds: value(row, seconds), meters: distance, rpe: value(row, rpe), isWarmup: value(row, type).lowercased().hasPrefix("warm")) else {
                skipped += 1
                continue
            }
            builder.add(set, exercise: name, notes: value(row, notes), key: value(row, start) + "\u{1}" + value(row, title)) {
                .init(name: value(row, title), start: from, end: end(from, date(value(row, stop))?.timeIntervalSince(from)), notes: value(row, about), items: [])
            }
        }
        return (builder.sorted, skipped, kg == nil && lb == nil && plain != nil)
    }

    func strong(_ unit: WeightUnit) -> ([WorkoutFile.Session], Int, Bool) {
        let kg = table.column("weight (kg)"), lb = table.column("weight (lbs)", "weight (lb)"), plain = table.column("weight"), rowUnit = table.column("weight unit")
        let metres = table.column("distance (meters)", "distance (m)"), km = table.column("distance (km)"), miles = table.column("distance (miles)", "distance (mi)"), far = table.column("distance"), farUnit = table.column("distance unit")
        let day = table.column("date"), title = table.column("workout name"), exercise = table.column("exercise name"), order = table.column("set order")
        let reps = table.column("reps"), seconds = table.column("seconds"), rpe = table.column("rpe"), notes = table.column("notes"), about = table.column("workout notes")
        let length = table.column("duration (sec)", "duration", "workout duration")
        var builder = Builder(), skipped = 0
        for row in table.rows {
            let name = value(row, exercise), mark = value(row, order).lowercased()
            // Not sets: a line for each rest, and one for a note.
            if mark.hasPrefix("rest") || mark.hasPrefix("note") { continue }
            let own = value(row, rowUnit).lowercased(), said: WeightUnit = own.hasPrefix("lb") ? .lb : own.hasPrefix("kg") ? .kg : unit
            let weight = kg != nil ? number(value(row, kg)) : lb != nil ? WeightUnit.lb.toKg(number(value(row, lb))) : said.toKg(number(value(row, plain)))
            let isMiles = value(row, farUnit).lowercased().hasPrefix("mi") || (value(row, farUnit).isEmpty && said == .lb)
            let distance = metres != nil ? number(value(row, metres)) : km != nil ? number(value(row, km)) * 1000 : miles != nil ? number(value(row, miles)) * 1609.344
                : value(row, farUnit).lowercased() == "m" ? number(value(row, far)) : number(value(row, far)) * (isMiles ? 1609.344 : 1000)
            guard !name.isEmpty, let from = date(value(row, day)), isPlausible(from),
                  let set = set(weightKg: weight, reps: value(row, reps), seconds: value(row, seconds), meters: distance, rpe: value(row, rpe), isWarmup: mark.hasPrefix("w")) else {
                skipped += 1
                continue
            }
            builder.add(set, exercise: name, notes: value(row, notes), key: value(row, day) + "\u{1}" + value(row, title)) {
                .init(name: value(row, title), start: from, end: end(from, duration(value(row, length))), notes: value(row, about), items: [])
            }
        }
        return (builder.sorted, skipped, kg == nil && lb == nil && rowUnit == nil)
    }

    /// "4500", "1h 5m", "45m" or "1:05:00".
    private func duration(_ text: String) -> TimeInterval? {
        if let seconds = NumberText.parse(text) { return seconds }
        if text.contains(":") {
            let parts = text.split(separator: ":").map { Double($0) }
            guard (2...3).contains(parts.count), !parts.contains(where: { $0 == nil }) else { return nil }
            return parts.compactMap { $0 }.reduce(0) { $0 * 60 + $1 }
        }
        var total = 0.0, digits = ""
        for character in text.lowercased() {
            if character.isASCII, character.isNumber { digits.append(character) } else if let factor = ["h": 3600.0, "m": 60, "s": 1][character], let value = Double(digits) {
                total += value * factor
                digits = ""
            }
        }
        return total > 0 ? total : nil
    }

    private static let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]

    /// "2026-12-21 18:05:00", "2026-12-21T18:05:00Z" or "21 Dec 2026, 18:05", also with AM and PM. Read by hand, so the language of the phone doesn't matter.
    func date(_ text: String) -> Date? {
        let isUTC = text.hasSuffix("Z")
        let words = text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        var parts = DateComponents(), rest: [String]
        if text.count >= 10, words.count >= 3, words[0].count == 4, let year = Int(words[0]), let month = Int(words[1]) {
            // The T before the time sticks to the day.
            let tail = words[2].split(separator: "t").map(String.init)
            guard let day = tail.first.flatMap({ Int($0) }) else { return nil }
            (parts.year, parts.month, parts.day) = (year, month, day)
            rest = Array(tail.dropFirst()) + words.dropFirst(3)
        } else if words.count >= 3, let year = Int(words[2]), words[2].count == 4 {
            // "21 Dec 2026" or "Dec 21, 2026"
            let named = Int(words[0]) == nil ? (words[0], words[1]) : (words[1], words[0])
            guard let month = Self.months.firstIndex(where: { named.0.hasPrefix($0) }), let day = Int(named.1) else { return nil }
            (parts.year, parts.month, parts.day) = (year, month + 1, day)
            rest = Array(words.dropFirst(3))
        } else { return nil }
        rest = rest.map { $0.hasSuffix("z") ? String($0.dropLast()) : $0 }
        let isAfternoon = rest.contains { $0.hasSuffix("pm") }, isMorning = rest.contains { $0.hasSuffix("am") }
        let clock = rest.map { $0.replacingOccurrences(of: "am", with: "").replacingOccurrences(of: "pm", with: "") }.prefix(3).compactMap { Int($0) }
        var hour = clock.first ?? 12
        if isAfternoon, hour < 12 { hour += 12 } else if isMorning, hour == 12 { hour = 0 }
        (parts.hour, parts.minute, parts.second) = (hour, clock.count > 1 ? clock[1] : 0, clock.count > 2 ? clock[2] : 0)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = isUTC ? .gmt : self.calendar.timeZone
        guard (1...12).contains(parts.month ?? 0), (0...23).contains(hour), (0...59).contains(parts.minute ?? 0), let date = calendar.date(from: parts),
              calendar.component(.day, from: date) == parts.day else { return nil }
        return date
    }
}
