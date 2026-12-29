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

/// When to remind about a backup. Sideloaded apps lose everything when they are deleted.
public enum BackupReminder {
    public static let days = 30, minimumWorkouts = 3
    public static func isDue(workouts: Int, last: Date?, snoozedUntil: Date?, now: Date) -> Bool {
        guard workouts >= minimumWorkouts, snoozedUntil.map({ $0 <= now }) ?? true else { return false }
        return last.map { now.timeIntervalSince($0) >= Double(days) * 86_400 } ?? true
    }
}
