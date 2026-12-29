import Foundation

public enum TimeRange: String, CaseIterable, Sendable, Identifiable {
    case week = "7D", month = "30D", quarter = "90D", halfYear = "6M", year = "1R", all = "Całość"
    public var id: String { rawValue }

    public func start(from now: Date, calendar: Calendar = .current) -> Date? {
        let today = calendar.startOfDay(for: now)
        switch self {
        case .week: return calendar.date(byAdding: .day, value: -6, to: today)
        case .month: return calendar.date(byAdding: .day, value: -29, to: today)
        case .quarter: return calendar.date(byAdding: .day, value: -89, to: today)
        case .halfYear: return calendar.date(byAdding: .month, value: -6, to: today)
        case .year: return calendar.date(byAdding: .year, value: -1, to: today)
        case .all: return nil
        }
    }
}

public struct Sample: Hashable, Sendable {
    public var date: Date
    public var value: Double
    public init(date: Date, value: Double) { self.date = date; self.value = value }
}

public enum Trends {
    /// Exponential average that respects gaps between measurements. Smooths daily water-weight noise.
    public static func smoothed(_ samples: [Sample], halfLifeDays: Double = 5) -> [Sample] {
        var last: Sample?
        return samples.sorted { $0.date < $1.date }.map { sample in
            var next = sample
            if let last {
                let days = max(sample.date.timeIntervalSince(last.date) / 86_400, 0)
                let keep = pow(0.5, max(days, 0.25) / halfLifeDays)
                next.value = last.value * keep + sample.value * (1 - keep)
            }
            last = next
            return next
        }
    }

    /// Change of the smoothed trend between the start of the period and now.
    public static func change(_ samples: [Sample], since start: Date?) -> Double? {
        let trend = smoothed(samples).filter { s in start.map { s.date >= $0 } ?? true }
        guard let first = trend.first, let last = trend.last, trend.count > 1 else { return nil }
        return last.value - first.value
    }

    /// Workouts per calendar week, oldest first, weeks without training included.
    public static func weeklyCounts(_ dates: [Date], weeks: Int, now: Date, calendar: Calendar = .current) -> [(week: Date, count: Int)] {
        guard weeks > 0, let current = calendar.dateInterval(of: .weekOfYear, for: now)?.start else { return [] }
        return (0..<weeks).reversed().compactMap { back in
            guard let start = calendar.date(byAdding: .weekOfYear, value: -back, to: current),
                  let end = calendar.date(byAdding: .weekOfYear, value: 1, to: start) else { return nil }
            return (start, dates.count { $0 >= start && $0 < end })
        }
    }

    /// Weeks in a row that reached the goal. The current week only counts once it is reached.
    public static func weekStreak(_ dates: [Date], goal: Int, now: Date, calendar: Calendar = .current) -> Int {
        guard goal > 0, let oldest = dates.min() else { return 0 }
        let span = (calendar.dateComponents([.weekOfYear], from: oldest, to: now).weekOfYear ?? 0) + 2
        var counts = weeklyCounts(dates, weeks: span, now: now, calendar: calendar).map(\.count)
        if let last = counts.last, last < goal { counts.removeLast() }
        return counts.reversed().prefix { $0 >= goal }.count
    }

    /// Share of days on which the supplement was taken, counted from the day it was added.
    public static func adherence(takenOn dates: [Date], since start: Date, now: Date, days: Int, calendar: Calendar = .current) -> Double {
        let today = calendar.startOfDay(for: now)
        let window = calendar.date(byAdding: .day, value: -(days - 1), to: today) ?? today
        let from = max(window, calendar.startOfDay(for: start))
        let total = max(1, (calendar.dateComponents([.day], from: from, to: today).day ?? 0) + 1)
        let taken = Set(dates.map { calendar.startOfDay(for: $0) }.filter { $0 >= from && $0 <= today })
        return min(1, Double(taken.count) / Double(total))
    }

    /// Average of the recorded days in each calendar week, dated at the start of the week.
    public static func weeklyAverages(_ days: [Sample], calendar: Calendar = .current) -> [Sample] {
        Dictionary(grouping: days) { calendar.dateInterval(of: .weekOfYear, for: $0.date)?.start ?? $0.date }
            .map { Sample(date: $0.key, value: $0.value.map(\.value).reduce(0, +) / Double($0.value.count)) }
            .sorted { $0.date < $1.date }
    }

    /// Averages neighbouring points so that a long heart-rate recording stays readable and fast to draw.
    public static func downsampled(_ samples: [Sample], to limit: Int) -> [Sample] {
        let sorted = samples.sorted { $0.date < $1.date }
        guard limit > 0, sorted.count > limit else { return sorted }
        let size = (sorted.count + limit - 1) / limit
        return stride(from: 0, to: sorted.count, by: size).map { start in
            let part = sorted[start..<min(start + size, sorted.count)]
            return Sample(date: part[part.startIndex + part.count / 2].date, value: part.map(\.value).reduce(0, +) / Double(part.count))
        }
    }
}
