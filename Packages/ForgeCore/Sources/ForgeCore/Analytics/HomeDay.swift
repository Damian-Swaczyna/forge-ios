import Foundation

/// What kind of day it is, so that the start screen can put first what is needed now.
public enum HomeDay: Hashable, Sendable {
    /// A weekday on which the user usually lifts, and nothing done yet.
    case training
    /// A workout was already logged today.
    case done
    /// Not one of the usual weekdays.
    case rest
    /// There is no habit to go by yet.
    case unknown

    /// A weekday is usual when it had a strength workout in at least 3 of the last 8 weeks. Before that, nothing is guessed.
    public static let weeks = 8, minimum = 3

    public init(sessions: [SessionRecord], now: Date, calendar: Calendar = .current) {
        if sessions.contains(where: { $0.date <= now && calendar.isDate($0.date, inSameDayAs: now) }) {
            self = .done
            return
        }
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: -7 * Self.weeks, to: today) else {
            self = .unknown
            return
        }
        let days = Set(sessions.towardGoal.filter { $0.date >= start && $0.date < today }.map { calendar.startOfDay(for: $0.date) })
        let usual = Dictionary(grouping: days) { calendar.component(.weekday, from: $0) }.filter { $0.value.count >= Self.minimum }
        self = usual.isEmpty ? .unknown : usual[calendar.component(.weekday, from: today)] == nil ? .rest : .training
    }
}
