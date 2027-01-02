import Foundation

/// Days that are looked at together.
public struct ReviewPeriod: Hashable, Sendable, Identifiable {
    public var title: String
    public var start: Date
    /// The first moment after it.
    public var end: Date
    public var id: String { "\(title)|\(start.timeIntervalSince1970)" }
    public init(title: String, start: Date, end: Date) {
        self.title = title
        self.start = start
        self.end = end
    }

    public func days(_ calendar: Calendar = .current) -> Int { max(1, calendar.dateComponents([.day], from: start, to: end).day ?? 1) }
    public func isRunning(_ now: Date) -> Bool { now >= start && now < end }
    /// Days that have begun, today included.
    public func elapsed(_ now: Date, _ calendar: Calendar = .current) -> Int {
        guard now < end else { return days(calendar) }
        return now < start ? 0 : min(days(calendar), AgentMath.days(from: start, to: now, calendar) + 1)
    }

    /// The week `back` weeks ago, 0 is the running one.
    public static func week(_ back: Int, now: Date, calendar: Calendar = .current) -> ReviewPeriod {
        let current = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .weekOfYear, value: -back, to: current) ?? current
        let end = calendar.date(byAdding: .weekOfYear, value: 1, to: start) ?? now
        let last = calendar.date(byAdding: .day, value: -1, to: end) ?? end
        func short(_ date: Date) -> String { "\(calendar.component(.day, from: date)).\(String(format: "%02d", calendar.component(.month, from: date)))" }
        return ReviewPeriod(title: back == 0 ? "Ten tydzień" : back == 1 ? "Poprzedni tydzień" : "\(short(start))–\(short(last))", start: start, end: end)
    }
    /// 28 days that end today, or the 28 before them.
    public static func fourWeeks(_ back: Int = 0, now: Date, calendar: Calendar = .current) -> ReviewPeriod {
        let today = calendar.startOfDay(for: now)
        func day(_ n: Int) -> Date { calendar.date(byAdding: .day, value: n, to: today) ?? today }
        return ReviewPeriod(title: back == 0 ? "Ostatnie 4 tygodnie" : "4 tygodnie wcześniej", start: day(-27 - 28 * back), end: day(1 - 28 * back))
    }
    /// What can be compared: weeks since the first workout, up to twelve, and two blocks of four weeks.
    public static func choices(_ sessions: [SessionRecord], now: Date, calendar: Calendar = .current) -> [ReviewPeriod] {
        let first = sessions.map(\.date).min() ?? now
        return (0..<12).map { week($0, now: now, calendar: calendar) }.filter { $0.end > first } + [0, 1].map { fourWeeks($0, now: now, calendar: calendar) }.filter { $0.end > first }
    }
    /// Only as many days as `other` has behind it, so that a running week meets the same part of an earlier one.
    public func cut(to other: ReviewPeriod, now: Date, calendar: Calendar = .current) -> ReviewPeriod {
        guard other.isRunning(now), other.days(calendar) == days(calendar), let end = calendar.date(byAdding: .day, value: other.elapsed(now, calendar), to: start), end < self.end else { return self }
        return ReviewPeriod(title: title, start: start, end: end)
    }
}

/// What a period did for each muscle. Counted sets, the estimated share and what FORGE reads from them are kept apart.
public struct MuscleReview: Sendable {
    public enum Level: Int, CaseIterable, Comparable, Sendable {
        case none, little, part, well
        public static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
        public var title: String {
            switch self {
            case .well: "Dobrze przepracowane"
            case .part: "Częściowo"
            case .little: "Mało pracy"
            case .none: "Bez pracy"
            }
        }
        /// Of the goal, for the legend.
        public var range: String {
            switch self {
            case .well: "od 80% celu"
            case .part: "40–79% celu"
            case .little: "do 39% celu"
            case .none: "0 serii"
            }
        }
        static func of(_ share: Double) -> Level { share <= 0 ? .none : share < 0.4 ? .little : share < 0.8 ? .part : .well }
    }

    public struct Row: Hashable, Sendable, Identifiable {
        public var muscle: MuscleGroup
        /// Real working sets in which it was a main muscle.
        public var directSets = 0
        /// Real working sets in which it helped.
        public var indirectSets = 0
        /// Sets after the weights of the roles. An estimate.
        public var estimatedSets = 0.0
        public var volumeKg = 0.0
        /// Workouts with this muscle.
        public var workouts = 0
        /// Average effort of the direct sets. Nil when fewer than half of them have it.
        public var rpe: Double?
        /// Estimated sets wanted in this period.
        public var goal: Double
        /// Days since it was last a main muscle, in the whole history.
        public var daysSince: Int?
        public var level: Level
        public var share: Double { goal > 0 ? estimatedSets / goal : 0 }
        public var id: MuscleGroup { muscle }
    }

    public var period: ReviewPeriod
    public var rows: [Row]
    /// Workouts with at least one working set that isn't cardio.
    public var workouts: Int
    public var workingSets: Int
    public var elapsedDays: Int
    public var days: Int
    public var isRunning: Bool
    /// Weeks that the goals and averages are for. Days before the first workout ever don't count.
    public var weeks: Double
    /// The history begins inside this period.
    public var startsLate: Bool
    public var loads: [MuscleGroup: MuscleLoad]

    public init(_ period: ReviewPeriod, sessions: [SessionRecord], now: Date, calendar: Calendar = .current, goals: MuscleGoals = .init(), weighting: MuscleWeighting = .init()) {
        self.period = period
        let strength = sessions.filter { $0.date <= now && $0.exercises.contains { $0.kind != .cardio && !$0.workingSets.isEmpty } }
        let own = strength.filter { $0.date >= period.start && $0.date < period.end }
        (days, elapsedDays, isRunning) = (period.days(calendar), period.elapsed(now, calendar), period.isRunning(now) && period.elapsed(now, calendar) < period.days(calendar))
        workouts = own.count
        let exercises = own.flatMap(\.exercises).filter { $0.kind != .cardio }
        workingSets = exercises.map(\.workingSets.count).reduce(0, +)
        loads = MuscleAnalytics.loads(own, weighting: weighting)
        let first = strength.map(\.date).min()
        startsLate = first.map { calendar.startOfDay(for: $0) > period.start && $0 < period.end } ?? false
        // A goal is for a whole week, also in a running one. Only a history that began later shortens a longer period.
        let covered = startsLate ? first.map { AgentMath.days(from: $0, to: period.end, calendar) + 1 } ?? days : days
        weeks = max(1, Double(min(days, covered)) / 7)
        let since = TrainingAnalyst.daysSinceTrained(strength, now: now, calendar: calendar)
        var direct: [MuscleGroup: [SetRecord]] = [:], indirect: [MuscleGroup: Int] = [:]
        for exercise in exercises {
            // A muscle named twice by mistake still did each set once.
            for muscle in Set(exercise.muscles.map(\.muscle)) {
                if exercise.muscles.involvement(of: muscle)?.role == .primary { direct[muscle, default: []] += exercise.workingSets } else { indirect[muscle, default: 0] += exercise.workingSets.count }
            }
        }
        rows = MuscleGroup.allCases.map { [loads, weeks] muscle in
            let sets = direct[muscle] ?? [], load = loads[muscle], goal = goals[muscle] * weeks, effort = sets.compactMap(\.rpe)
            return Row(muscle: muscle, directSets: sets.count, indirectSets: indirect[muscle] ?? 0, estimatedSets: load?.effectiveSets ?? 0, volumeKg: load?.effectiveVolumeKg ?? 0, workouts: load?.frequency ?? 0,
                       rpe: effort.count * 2 >= max(1, sets.count) ? AgentMath.average(effort) : nil, goal: goal, daysSince: since[muscle], level: .of(goal > 0 ? (load?.effectiveSets ?? 0) / goal : 0))
        }
    }

    public var isEmpty: Bool { workingSets == 0 }
    public subscript(_ muscle: MuscleGroup) -> Row { rows.first { $0.muscle == muscle }! }
    /// Muscles that most plans train on purpose, by level, the best covered first.
    public func major(_ level: Level) -> [Row] {
        rows.filter { $0.muscle.isMajor && $0.level == level }.sorted { ($1.share, $0.muscle.rawValue) < ($0.share, $1.muscle.rawValue) }
    }
    public func title(_ level: Level) -> String {
        switch level {
        case .none: isRunning ? "Jeszcze bez pracy" : "Pominięte"
        case .little where isRunning: "Na razie mało"
        default: level.title
        }
    }

    /// What is missing for a fair reading. Nil when there is enough.
    public var gap: String? {
        if isEmpty { return isRunning ? "W tym tygodniu nie ma jeszcze serii siłowych. Minęło \(Plural.text(elapsedDays, "dzień", "dni", "dni")) z \(days)." : "W tym okresie nie ma zapisanych serii siłowych, więc nie ma czego oceniać." }
        if isRunning { return "Okres trwa: minęło \(Plural.text(elapsedDays, "dzień", "dni", "dni")) z \(days). Wynik może się jeszcze zmienić." }
        if startsLate { return "Historia zaczyna się w trakcie tego okresu, więc ocena obejmuje tylko jego część." }
        return nil
    }
    /// What FORGE reads from the numbers. Not a measurement.
    public var reading: String {
        guard !isEmpty else { return gap ?? "" }
        func names(_ rows: [Row]) -> String { rows.prefix(4).map { $0.muscle.name.lowercased() }.joined(separator: ", ") + (rows.count > 4 ? " i \(rows.count - 4) inne" : "") }
        let well = major(.well), part = major(.part), low = major(.little), none = major(.none)
        var parts: [String] = []
        if !well.isEmpty { parts.append("Cel osiągnięty lub blisko: \(names(well)).") }
        if well.isEmpty, !part.isEmpty { parts.append("Najwięcej pracy: \(names(part)).") }
        if !low.isEmpty { parts.append("\(isRunning ? "Na razie mało" : "Mało pracy"): \(names(low)).") }
        if !none.isEmpty { parts.append("\(isRunning ? "Jeszcze bez pracy" : "Pominięte"): \(names(none)).") }
        return parts.joined(separator: " ")
    }
}

/// Two periods next to each other, as estimated sets a week.
public struct MuscleChange: Hashable, Sendable, Identifiable {
    public enum Direction: Sendable { case up, down, same }
    public var muscle: MuscleGroup
    public var now: Double
    public var before: Double
    public var id: MuscleGroup { muscle }
    public var change: Double { now - before }
    /// Less than one set, or less than 15 percent, is no change worth a word.
    public var direction: Direction {
        guard abs(change) >= 1, abs(change) >= 0.15 * max(now, before) else { return .same }
        return change > 0 ? .up : .down
    }

    /// Nil when one of them has no strength training to compare.
    public static func list(_ now: MuscleReview, before: MuscleReview) -> [MuscleChange]? {
        guard !now.isEmpty, !before.isEmpty else { return nil }
        return now.rows.map { MuscleChange(muscle: $0.muscle, now: $0.estimatedSets / now.weeks, before: before[$0.muscle].estimatedSets / before.weeks) }
            .filter { $0.now > 0 || $0.before > 0 }.sorted { (abs($1.change), $0.muscle.rawValue) < (abs($0.change), $1.muscle.rawValue) }
    }
}
