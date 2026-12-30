import Foundation

/// The numbers at the top of a weekly or monthly report: a period that ends today against the one before.
public struct PeriodComparison: Hashable, Sendable {
    public struct Period: Hashable, Sendable {
        public var workouts = 0
        public var sets = 0
        public var volumeKg = 0.0
        /// Days that are complete enough to count, see `DietAnalyst.isFull`.
        public var fullFoodDays = 0
    }
    public var days: Int
    public var now: Period
    public var before: Period

    public init(_ s: AgentSnapshot, days: Int) {
        self.days = days
        func period(_ from: Date, _ to: Date) -> Period {
            let own = s.sessions(from: from, to: to), totals = own.map(StrengthAnalytics.totals)
            return Period(workouts: own.count, sets: totals.map(\.sets).reduce(0, +), volumeKg: totals.map(\.volumeKg).reduce(0, +),
                          fullFoodDays: s.food.count { $0.date >= from && $0.date < to && DietAnalyst.isFull($0, target: s.target, now: s.now, calendar: s.calendar) })
        }
        now = period(s.day(days - 1), .distantFuture)
        before = period(s.day(2 * days - 1), s.day(days - 1))
    }
}

/// How often a copy of the data should be made.
public enum BackupFrequency: Int, Codable, CaseIterable, Sendable, Identifiable {
    case weekly = 7, biweekly = 14, monthly = 30
    public var id: Int { rawValue }
    public var title: String {
        switch self {
        case .weekly: "Co tydzień"
        case .biweekly: "Co 2 tygodnie"
        case .monthly: "Co 30 dni"
        }
    }
    var seconds: Double { Double(rawValue) * 86_400 }
}

/// When to remind about a backup. Sideloaded apps lose everything when they are deleted.
public enum BackupReminder {
    public static let minimumWorkouts = 3
    /// Notifications come at 6 p.m., never at night.
    static let hour = 18

    public static func isDue(workouts: Int, last: Date?, snoozedUntil: Date?, every frequency: BackupFrequency = .monthly, now: Date) -> Bool {
        guard workouts >= minimumWorkouts, snoozedUntil.map({ $0 <= now }) ?? true else { return false }
        return last.map { now.timeIntervalSince($0) >= frequency.seconds } ?? true
    }

    /// The one evening to plan a notification for, always ahead of `now`. It depends on the last copy only and not on when FORGE was opened,
    /// so opening the app neither repeats nor postpones it. Without a copy, the time runs from the third workout.
    public static func nextNotice(workouts: [Date], last: Date?, snoozedUntil: Date?, every frequency: BackupFrequency, now: Date, calendar: Calendar = .current) -> Date? {
        guard workouts.count >= minimumWorkouts else { return nil }
        // A phone whose clock was once wrong may have a copy from the future.
        let start = min(last ?? workouts.sorted()[minimumWorkouts - 1], now), earliest = max(now, snoozedUntil ?? now)
        var round = max(1, (earliest.timeIntervalSince(start) / frequency.seconds).rounded(.down))
        while round < 100_000 {
            guard let date = evening(onOrAfter: start.addingTimeInterval(round * frequency.seconds), calendar) else { return nil }
            if date > now, date >= earliest { return date }
            round += 1
        }
        return nil
    }
    private static func evening(onOrAfter date: Date, _ calendar: Calendar) -> Date? {
        guard let same = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: date) else { return nil }
        return same >= date ? same : calendar.date(byAdding: .day, value: 1, to: same)
    }
}
