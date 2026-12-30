import Foundation

/// Facts about a period of training: rep ranges, weekdays and the exercises that got stronger.
public struct TrainingStatistics: Sendable {
    public enum RepRange: String, CaseIterable, Sendable, Identifiable {
        case strength, hypertrophy, endurance
        public var id: String { rawValue }
        public var name: String {
            switch self {
            case .strength: "Siła"
            case .hypertrophy: "Masa"
            case .endurance: "Wytrzymałość"
            }
        }
        public var detail: String {
            switch self {
            case .strength: "1–5 powt."
            case .hypertrophy: "6–12 powt."
            case .endurance: "13+ powt."
            }
        }
        init?(reps: Int) {
            switch reps {
            case 1...5: self = .strength
            case 6...12: self = .hypertrophy
            case 13...: self = .endurance
            default: return nil
            }
        }
    }
    public struct Gain: Hashable, Sendable, Identifiable {
        public var exerciseID: String
        /// The machine. Results of two machines are never compared.
        public var variant: String
        public var name: String
        public var firstKg: Double
        public var lastKg: Double
        public var sessions: Int
        public var id: String { "\(exerciseID)|\(variant)" }
        public var change: Double { lastKg / firstKg - 1 }
    }

    /// Repetitions with the same weight, for exercises without enough sets that the 1RM formula may use.
    public struct RepGain: Hashable, Sendable, Identifiable {
        public var exerciseID: String
        public var variant: String
        public var name: String
        public var weightKg: Double
        public var firstReps: Double
        public var lastReps: Double
        public var sessions: Int
        public var id: String { "\(exerciseID)|\(variant)" }
        public var change: Double { lastReps - firstReps }
    }

    public let setsByRange: [RepRange: Int]
    /// Workouts per weekday, in the calendar's own week order.
    public let weekdays: [(weekday: Int, count: Int)]
    /// Change of the estimated 1RM, best first. Only exercises trained at least `minSessions` times.
    public let gains: [Gain]
    /// Exercises that aren't in `gains`, because their sets are too long for an estimate.
    public let repGains: [RepGain]
    public let setsPerWorkout: Double
    public let exercisesPerWorkout: Double

    public init(sessions: [SessionRecord], minSessions: Int = 4, calendar: Calendar = .current) {
        var ranges: [RepRange: Int] = [:]
        struct Machine: Hashable { let id: String; let variant: String }
        var names: [Machine: String] = [:]
        for exercise in sessions.sorted(by: { $0.date < $1.date }).flatMap(\.exercises) {
            names[Machine(id: exercise.exerciseID, variant: exercise.variant)] = exercise.variant.isEmpty ? exercise.name : "\(exercise.name) (\(exercise.variant))"
            guard exercise.kind.usesReps else { continue }
            for set in exercise.workingSets { if let range = RepRange(reps: set.reps) { ranges[range, default: 0] += 1 } }
        }
        setsByRange = ranges
        let counts = Dictionary(grouping: sessions) { calendar.component(.weekday, from: $0.date) }.mapValues(\.count)
        weekdays = (0..<7).map { n in
            let day = (calendar.firstWeekday - 1 + n) % 7 + 1
            return (day, counts[day] ?? 0)
        }
        // The mean of two workouts at each end, so that one good or bad day doesn't decide.
        let gains: [Gain] = names.compactMap { machine, name in
            let points = StrengthAnalytics.progression(.estimatedOneRepMax, exerciseID: machine.id, variant: machine.variant, sessions: sessions).map(\.value)
            guard points.count >= max(4, minSessions) else { return nil }
            return Gain(exerciseID: machine.id, variant: machine.variant, name: name, firstKg: (points[0] + points[1]) / 2, lastKg: points.suffix(2).reduce(0, +) / 2, sessions: points.count)
        }.sorted { ($1.change, $0.name) < ($0.change, $1.name) }
        self.gains = gains
        let known = Set(gains.map(\.id))
        repGains = names.compactMap { machine, name in
            guard !known.contains("\(machine.id)|\(machine.variant)"), let series = StrengthAnalytics.repsAtWeights(exerciseID: machine.id, variant: machine.variant, sessions: sessions).first,
                  series.points.count >= max(4, minSessions) else { return nil }
            let reps = series.points.map(\.value)
            return RepGain(exerciseID: machine.id, variant: machine.variant, name: name, weightKg: series.weightKg, firstReps: (reps[0] + reps[1]) / 2, lastReps: reps.suffix(2).reduce(0, +) / 2, sessions: reps.count)
        }.sorted { ($1.change, $0.name) < ($0.change, $1.name) }
        let n = Double(max(1, sessions.count))
        setsPerWorkout = Double(sessions.map { StrengthAnalytics.totals($0).sets }.reduce(0, +)) / n
        exercisesPerWorkout = Double(sessions.map { Set($0.exercises.map(\.exerciseID)).count }.reduce(0, +)) / n
    }
}
