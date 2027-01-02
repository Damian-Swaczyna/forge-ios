import Foundation

/// Finds the numbers of a workout in the text of a screenshot: Apple's workout summary, and the usual layouts of other sports apps, with a value next to, below or above its label.
/// It only proposes: every value is shown to the user before anything is saved, and what isn't found stays empty.
public struct WorkoutScreenshot: Equatable, Sendable {
    /// A piece of text and where it stands. Both go from 0 to 1, from the top left corner.
    public struct Line: Equatable, Sendable {
        public var text: String
        public var x: Double
        public var y: Double
        public init(_ text: String, x: Double, y: Double) { (self.text, self.x, self.y) = (text, x, y) }
    }

    public enum Field: String, CaseIterable, Sendable { case exercise, start, seconds, meters, heartRate, activeKcal }

    /// Values that were found without a label, or that have several candidates. The user has to look at them.
    public var uncertain: Set<Field> = []
    /// An exercise of the catalog.
    public var exerciseID: String?
    public var start: Date?
    /// False when only the day was found.
    public var hasTime = false
    public var seconds: Int?
    public var meters: Double?
    public var heartRate: Int?
    public var activeKcal: Int?
    /// It says that this was strength training, which isn't cardio.
    public var isStrength = false

    public var isEmpty: Bool { seconds == nil && meters == nil && heartRate == nil && activeKcal == nil }

    public init() {}

    public init(lines: [Line], now: Date, calendar: Calendar = .current) {
        let lines = lines.map { Line(Self.plain($0.text), x: $0.x, y: $0.y) }.sorted { ($0.y, $0.x) < ($1.y, $1.x) }
        let all = lines.map(\.text)
        exerciseID = all.lazy.compactMap(Self.exercise).first
        isStrength = exerciseID == nil && all.contains { $0.contains("silow") || $0.contains("strength") }

        // Times: a label decides, because the summary also shows the elapsed time. Hours of the day and a pace are something else.
        var durations = lines.compactMap { line in Self.duration(line.text).map { (line, $0) } }
        if durations.isEmpty { durations = lines.compactMap { line in Self.spoken(line.text).map { (line, $0) } } }
        let label = lines.first { Self.has($0.text, ["czas treningu", "czas cwiczen", "workout time"]) }
            ?? lines.first { Self.has($0.text, ["czas ruchu", "czas w ruchu", "moving time", "czas aktywnosci", "active time"]) }
            ?? lines.first { Self.has($0.text, ["czas trwania", "duration"]) || ["czas", "time"].contains($0.text.trimmingCharacters(in: .whitespaces)) }
        let named = label.flatMap { label in Self.duration(label.text) ?? Self.spoken(label.text) ?? Self.nearest(to: label, in: durations) ?? Self.above(label, in: durations) }
        seconds = named ?? durations.first?.1
        if named == nil, Set(durations.map(\.1)).count != 1 { uncertain.insert(.seconds) }

        let distances = lines.compactMap { line in Self.spoken(line.text) == nil ? Self.distance(line.text).map { (line, $0) } : nil }
        let way = lines.first { Self.has($0.text, ["dystans", "distance", "odleglosc"]) }
        let named2 = way.flatMap { way in Self.distance(way.text) ?? Self.nearest(to: way, in: distances) ?? Self.above(way, in: distances) }
        meters = named2 ?? distances.first?.1
        // Splits and climbs are distances too.
        if named2 == nil, Set(distances.map(\.1)).count > 1 { uncertain.insert(.meters) }
        heartRate = Self.value(in: lines, labels: ["tetno", "heart rate"], units: ["ud./min", "ud/min", "ud. /min", "bpm", "uderz"], range: 30...240)
        if heartRate != nil, !lines.contains(where: { Self.isAverage($0.text) }) { uncertain.insert(.heartRate) }
        let energies = lines.compactMap { line in Self.number(in: line.text, before: ["kcal", "cal"]).map { (line, $0) } }
        let active = lines.first { Self.has($0.text, ["aktywn", "active", "ruch"]) && Self.has($0.text, ["kalor", "kilokal", "calor", "energ"]) }
        let kcal = active.flatMap { Self.nearest(to: $0, in: energies) ?? Self.above($0, in: energies) } ?? energies.map(\.1).min()
        // Without the word "active" it may be the total.
        if kcal != nil, active == nil { uncertain.insert(.activeKcal) }
        activeKcal = kcal.flatMap { (1...9999).contains($0) ? Int($0.rounded()) : nil }

        let day = all.lazy.compactMap { Self.day($0, now: now, calendar: calendar) }.first
        let clock = all.lazy.compactMap(Self.firstClock).first ?? all.lazy.filter { Self.day($0, now: now, calendar: calendar) != nil }.compactMap(Self.clockOfDate).first
        if let clock {
            hasTime = true
            start = calendar.date(bySettingHour: clock.hour, minute: clock.minute, second: 0, of: day ?? now)
            // Without a date, an hour that hasn't come yet was yesterday.
            if day == nil, let found = start, found > now { start = calendar.date(byAdding: .day, value: -1, to: found) }
        } else if let day { start = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day) }
        if let found = start, found > now { start = nil; hasTime = false }
        if !hasTime || day == nil { uncertain.insert(.start) }
        if exerciseID == nil { uncertain.insert(.exercise) }
    }

    // MARK: Pieces

    /// Small letters without accents, so that "Tętno" and a misread "Tetno" are the same.
    static func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "ł", with: "l").replacingOccurrences(of: "Ł", with: "l")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX")).lowercased()
            .replacingOccurrences(of: "\u{a0}", with: " ").replacingOccurrences(of: "\u{202f}", with: " ")
            .replacingOccurrences(of: "–", with: "-").replacingOccurrences(of: "—", with: "-").replacingOccurrences(of: "−", with: "-")
    }
    private static func has(_ text: String, _ words: [String]) -> Bool { words.contains { text.contains($0) } }

    static func exercise(_ text: String) -> String? {
        let indoor = has(text, ["pomieszcz", "wewnatrz", "indoor", "hali", "stacjonarn", "biezni", "treadmill"])
        // Whole words from their start, so that "przebieg" or "trowel" don't count.
        let words = text.split { !$0.isLetter }.map(String.init)
        func starts(_ options: String...) -> Bool { words.contains { word in options.contains { word.hasPrefix($0) } } }
        if starts("biega", "bieg", "run", "biezni", "treadmill") { return indoor ? "treadmill-run" : "outdoor-run" }
        if starts("marsz", "spacer", "chod", "walk", "wedrow", "hik") { return indoor ? "treadmill-walk" : "outdoor-walk" }
        if starts("wiosl", "rowing") || words == ["rower", "machine"] { return "rowing-ergometer" }
        if starts("rower", "kolar", "jazda", "cycl", "bike", "biking") { return indoor ? "stationary-bike" : "outdoor-cycling" }
        if starts("orbitrek", "elipt", "ellipt") { return "elliptical" }
        if starts("schod", "stair", "stepper") { return "stair-climber" }
        if starts("skakan", "jump") { return "jump-rope" }
        if starts("plyw", "swim") { return "swimming" }
        return nil
    }

    /// Seconds from "0:28:14" or "1:02:03". "28:14" only when it stands alone, and "18:05-18:33" never.
    static func duration(_ text: String) -> Int? {
        guard !has(text, ["/km", "/mi", "'", "\"", "’", "”"]) else { return nil }
        if let m = text.firstMatch(of: /(?:^|[^\d:])(\d{1,2}):([0-5]\d):([0-5]\d)(?:$|[^\d:])/), let h = Int(m.1), let min = Int(m.2), let s = Int(m.3) {
            let total = h * 3600 + min * 60 + s
            return total > 0 && total <= 36_000 ? total : nil
        }
        if let m = text.trimmingCharacters(in: .whitespaces).wholeMatch(of: /(\d{1,3}):([0-5]\d)/), let min = Int(m.1), let s = Int(m.2) {
            let total = min * 60 + s
            return total > 0 && total <= 36_000 ? total : nil
        }
        return nil
    }

    /// "1 h 02 min", "28m 14s" or "45 min" as a whole line. Apps write long times this way.
    static func spoken(_ text: String) -> Int? {
        let text = text.trimmingCharacters(in: .whitespaces)
        func total(_ h: Int, _ min: Int, _ s: Int) -> Int? { let all = h * 3600 + min * 60 + s; return min < 600 && s < 60 && all > 0 && all <= 36_000 ? all : nil }
        if let m = text.wholeMatch(of: /(?:.*\s)?(\d{1,2})\s?(?:h|hr|godz)\.?\s?(?:(\d{1,2})\s?(?:min|m)\.?)?\s?(?:(\d{1,2})\s?(?:sek|sec|s)\.?)?/) { return total(Int(m.1) ?? 0, m.2.flatMap { Int($0) } ?? 0, m.3.flatMap { Int($0) } ?? 0) }
        if let m = text.wholeMatch(of: /(?:.*\s)?(\d{1,3})\s?(?:min|m)\.?\s?(\d{1,2})\s?(?:sek|sec|s)\.?/) { return total(0, Int(m.1) ?? 0, Int(m.2) ?? 0) }
        if let m = text.wholeMatch(of: /(\d{1,3})\s?min\.?/) { return total(0, Int(m.1) ?? 0, 0) }
        return nil
    }

    static func distance(_ text: String) -> Double? {
        guard let m = text.firstMatch(of: /(?:^|[^\d.,:])(\d{1,3}(?:[.,]\d{1,2})?)\s?(km|mi|m)(?:$|[^a-z\/])/), let value = NumberText.parse(String(m.1)), value > 0 else { return nil }
        let meters = switch m.2 { case "km": value * 1000; case "mi": value * 1609.344; default: value }
        return meters >= 25 && meters <= 500_000 ? meters : nil
    }

    private static func number(in text: String, before units: [String]) -> Double? {
        for unit in units {
            guard let end = text.range(of: unit)?.lowerBound else { continue }
            let digits = text[..<end].reversed().drop { $0 == " " }.prefix { $0.isNumber || $0 == "." || $0 == "," || $0 == " " }
            // "1 024 kcal" is one number.
            let clean = String(digits.reversed()).trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "")
            if let value = NumberText.parse(clean) { return value }
        }
        return nil
    }

    private static func value(in lines: [Line], labels: [String], units: [String], range: ClosedRange<Double>) -> Int? {
        // The highest heart rate isn't the one that is asked for.
        let highest = lines.filter { has($0.text, ["maks", "max", "najwyz"]) && has($0.text, labels) }
        let found = lines.compactMap { line in number(in: line.text, before: units).map { (line, $0) } }.filter { range.contains($0.1) }
        let label = lines.first { has($0.text, labels) && isAverage($0.text) } ?? lines.first { line in has(line.text, labels) && !highest.contains(line) }
        let rest = found.filter { item in !highest.contains(item.0) && !highest.contains { nearest(to: $0, in: found) == item.1 } }
        return (label.flatMap { nearest(to: $0, in: found) ?? above($0, in: found) } ?? rest.first?.1).map { Int($0.rounded()) }
    }

    /// The value of a label stands in the same line or right below it, in the same column.
    private static func nearest<T>(to label: Line, in values: [(Line, T)]) -> T? {
        values.filter { $0.0.y >= label.y - 0.012 && $0.0.y - label.y < 0.09 }
            .min { distance($0.0, label) < distance($1.0, label) }?.1
    }
    /// Some apps write the value above its label.
    private static func above<T>(_ label: Line, in values: [(Line, T)]) -> T? {
        values.filter { $0.0.y < label.y && label.y - $0.0.y < 0.06 && abs($0.0.x - label.x) < 0.2 }.min { distance($0.0, label) < distance($1.0, label) }?.1
    }
    static func isAverage(_ text: String) -> Bool {
        has(text, ["tetno", "heart rate", "puls"]) && !has(text, ["maks", "max", "najwyz", "spocz", "rest"]) && has(text, ["sr.", "sr ", "sredni", "avg", "average", "mean"])
    }
    private static func distance(_ a: Line, _ b: Line) -> Double { abs(a.x - b.x) + 2 * abs(a.y - b.y) }

    /// The first hour of "18:05-18:33". A single "18:05" could be the clock of the phone.
    static func firstClock(_ text: String) -> (hour: Int, minute: Int)? {
        guard let m = text.firstMatch(of: /(\d{1,2}):([0-5]\d)\s?(am|pm)?\s?-\s?\d{1,2}:[0-5]\d\s?(am|pm)?/), var hour = Int(m.1), let minute = Int(m.2), hour < 24 else { return nil }
        // "5:05-5:33 PM" says it once, for both.
        if let half = m.3 ?? m.4 { hour = hour % 12 + (half == "pm" ? 12 : 0) }
        return (hour, minute)
    }

    /// A single hour in the line of a date, such as "30 grudnia 2026 o 18:05".
    static func clockOfDate(_ text: String) -> (hour: Int, minute: Int)? {
        guard let m = text.firstMatch(of: /(?:^|[^\d:])(\d{1,2}):([0-5]\d)\s?(am|pm)?(?:$|[^\d:])/), var hour = Int(m.1), let minute = Int(m.2), hour < 24 else { return nil }
        if let half = m.3 { hour = hour % 12 + (half == "pm" ? 12 : 0) }
        return (hour, minute)
    }

    private static let months = [["sty", "jan"], ["lut", "feb"], ["mar"], ["kwi", "apr"], ["maj", "may"], ["cze", "jun"], ["lip", "jul"], ["sie", "aug"], ["wrz", "sep"], ["paz", "oct"], ["lis", "nov"], ["gru", "dec"]]

    /// "śr., 30 gru", "30 grudnia 2026", "Wed, Dec 30", "30.12.2026", "dzisiaj", "wczoraj".
    static func day(_ text: String, now: Date, calendar: Calendar) -> Date? {
        let today = calendar.startOfDay(for: now)
        func make(_ day: Int?, _ month: Int, _ year: Int?) -> Date? {
            guard let day, (1...31).contains(day), (1...12).contains(month) else { return nil }
            let thisYear = calendar.component(.year, from: now)
            guard let date = calendar.date(from: DateComponents(year: year ?? thisYear, month: month, day: day)), calendar.component(.day, from: date) == day else { return nil }
            // In January, "30 gru" is last year.
            return year == nil && date > now ? calendar.date(byAdding: .year, value: -1, to: date) : date
        }
        if let m = text.firstMatch(of: /(?:^|\D)(\d{1,2})[.\/](\d{1,2})[.\/](20\d\d)/), let month = Int(m.2) { return make(Int(m.1), month, Int(m.3)) }
        let words = text.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        for (n, word) in words.enumerated() {
            guard word.count >= 3, let month = months.firstIndex(where: { $0.contains { word.hasPrefix($0) } }), word != "marsz" else { continue }
            let year = words[n...].dropFirst().prefix(2).compactMap { $0.count == 4 ? Int($0) : nil }.first
            if n > 0, let date = make(Int(words[n - 1]), month + 1, year) { return date }
            if n + 1 < words.count, let date = make(Int(words[n + 1]), month + 1, year) { return date }
        }
        if words.contains("dzisiaj") || words.contains("dzis") || words.contains("today") { return today }
        if words.contains("wczoraj") || words.contains("yesterday") { return calendar.date(byAdding: .day, value: -1, to: today) }
        return nil
    }
}
