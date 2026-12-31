import Foundation

public enum CardioTrend {
    private static func sets(_ exercise: ExerciseRecord) -> [SetRecord] {
        exercise.kind == .cardio ? exercise.sets.filter { $0.isCompleted && $0.seconds > 0 } : []
    }

    /// Minutes of each of the last `weeks` calendar weeks, oldest first, empty weeks included.
    public static func weeklyMinutes(_ sessions: [SessionRecord], weeks: Int, now: Date, calendar: Calendar = .current) -> [Sample] {
        guard weeks > 0, let current = calendar.dateInterval(of: .weekOfYear, for: now)?.start else { return [] }
        var seconds: [Date: Int] = [:]
        for session in sessions {
            guard let week = calendar.dateInterval(of: .weekOfYear, for: session.date)?.start else { continue }
            seconds[week, default: 0] += session.exercises.flatMap(sets).reduce(0) { $0 + $1.seconds }
        }
        return (0..<weeks).reversed().compactMap { back in
            calendar.date(byAdding: .weekOfYear, value: -back, to: current).map { Sample(date: $0, value: Double((seconds[$0] ?? 0) / 60)) }
        }
    }

    /// Average speed of one kind of cardio, lately and at the start of the period.
    public struct Speed: Hashable, Sendable, Identifiable {
        public var id: String
        public var name: String
        public var metersPerSecond: Double
        /// Nil with a single workout, when there is nothing to compare with.
        public var before: Double?
        public var workouts: Int
        public func meters(in seconds: Double) -> Double { metersPerSecond * seconds }
    }

    /// Only sets with a distance and at least five minutes. Different machines and kinds are never mixed. The most frequent first.
    public static func speeds(_ sessions: [SessionRecord]) -> [Speed] {
        struct Key: Hashable { var id: String, variant: String }
        var found: [Key: (name: String, days: [(seconds: Int, meters: Double)])] = [:]
        for session in sessions.sorted(by: { $0.date < $1.date }) {
            var day: [Key: (name: String, seconds: Int, meters: Double)] = [:]
            for exercise in session.exercises {
                for set in sets(exercise) where set.seconds >= 300 {
                    guard let meters = set.distanceMeters, meters > 0 else { continue }
                    let key = Key(id: exercise.exerciseID, variant: exercise.variant), old = day[key]
                    day[key] = (exercise.name, (old?.seconds ?? 0) + set.seconds, (old?.meters ?? 0) + meters)
                }
            }
            for (key, value) in day { found[key, default: (value.name, [])].days.append((value.seconds, value.meters)) }
        }
        func speed(_ days: ArraySlice<(seconds: Int, meters: Double)>) -> Double { days.reduce(0) { $0 + $1.meters } / Double(days.reduce(0) { $0 + $1.seconds }) }
        return found.map { key, value in
            let part = min(3, value.days.count / 2)
            return Speed(id: "\(key.id)|\(key.variant)", name: key.variant.isEmpty ? value.name : "\(value.name), \(key.variant)",
                         metersPerSecond: speed(value.days.suffix(max(1, part))), before: part > 0 ? speed(value.days.prefix(part)) : nil, workouts: value.days.count)
        }
        .sorted { ($1.workouts, $0.id) < ($0.workouts, $1.id) }
    }
}
