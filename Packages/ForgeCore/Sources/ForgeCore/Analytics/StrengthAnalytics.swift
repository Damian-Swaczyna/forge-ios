import Foundation

/// A number an exercise can be judged by. Two values are only comparable when the exercise
/// and the metric are both the same.
public enum StrengthMetric: String, Codable, CaseIterable, Sendable, Identifiable {
    case estimatedOneRepMax, repsAtWeight, heaviestSet, sessionVolume, mostReps, longestHold, longestDistance
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .estimatedOneRepMax: "Szacowany 1RM"
        case .repsAtWeight: "Powtórzenia przy ciężarze"
        case .heaviestSet: "Największy ciężar"
        case .sessionVolume: "Objętość treningu"
        case .mostReps: "Najwięcej powtórzeń"
        case .longestHold: "Najdłuższy czas"
        case .longestDistance: "Najdłuższy dystans"
        }
    }
    public enum Unit: Sendable { case weight, reps, seconds, distance }
    public var unit: Unit {
        switch self {
        case .estimatedOneRepMax, .heaviestSet, .sessionVolume: .weight
        case .mostReps, .repsAtWeight: .reps
        case .longestHold: .seconds
        case .longestDistance: .distance
        }
    }
}

public extension ExerciseKind {
    /// Metrics that make sense for this kind. The first one is the default chart.
    func metrics(bodyweightFraction: Double) -> [StrengthMetric] {
        switch self {
        case .weighted: [.estimatedOneRepMax, .repsAtWeight, .heaviestSet, .sessionVolume, .mostReps]
        case .bodyweight: bodyweightFraction > 0 ? [.mostReps, .estimatedOneRepMax, .sessionVolume] : [.mostReps]
        case .assisted: [.estimatedOneRepMax, .repsAtWeight, .mostReps]
        case .timed: [.longestHold]
        case .cardio: [.longestHold, .longestDistance]
        }
    }
}

public struct SessionTotals: Hashable, Sendable {
    public var volumeKg: Double = 0
    public var sets = 0
    public var reps = 0
    /// Sets whose load can't be known, because it depends on a body weight that wasn't recorded. They are not in `volumeKg`.
    public var setsWithoutLoad = 0
    /// Minutes of cardio are told apart from sets.
    public var cardioSeconds = 0
    public var cardioMeters = 0.0
}

public struct ProgressPoint: Hashable, Sendable, Identifiable {
    public var id: UUID
    public var date: Date
    public var value: Double
}

/// Best repetitions per workout with one and the same weight on one machine. Real results, no formula, so also good for sets above 12 repetitions.
public struct WeightSeries: Hashable, Sendable, Identifiable {
    public var weightKg: Double
    public var points: [ProgressPoint]
    public var id: Double { weightKg }
}

/// Two workouts with the same exercise on the same machine, judged by the sets that were really done.
public enum SetComparison: Sendable { case better, same, worse, unclear }

public struct RecordEntry: Hashable, Sendable {
    public var exerciseID: String
    public var exerciseName: String
    public var metric: StrengthMetric
    public var value: Double
    public var previousValue: Double
    public var date: Date
    public var sessionID: UUID
}

public enum StrengthAnalytics {
    /// Beyond this many reps, 1RM formulas are too unreliable to show.
    public static let maxRepsForOneRepMax = 12

    /// Epley: w × (1 + r / 30). A single is its own maximum.
    public static func estimatedOneRepMax(loadKg: Double, reps: Int) -> Double? {
        guard loadKg > 0, (1...maxRepsForOneRepMax).contains(reps) else { return nil }
        return reps == 1 ? loadKg : loadKg * (1 + Double(reps) / 30)
    }

    /// Load moved in one rep, before counting both sides. Nil when it can't be known,
    /// such as a pull-up without a recorded body weight.
    public static func load(_ set: SetRecord, in exercise: ExerciseRecord, bodyweightKg: Double?) -> Double? {
        switch exercise.kind {
        case .weighted: return set.weightKg
        case .bodyweight:
            guard exercise.bodyweightFraction > 0 else { return set.weightKg }
            return bodyweightKg.map { $0 * exercise.bodyweightFraction + set.weightKg }
        case .assisted: return bodyweightKg.map { max(0, $0 * exercise.bodyweightFraction - set.weightKg) }
        case .timed, .cardio: return nil
        }
    }

    public static func volume(_ set: SetRecord, in exercise: ExerciseRecord, bodyweightKg: Double?) -> Double {
        (load(set, in: exercise, bodyweightKg: bodyweightKg) ?? 0) * Double(set.reps) * (exercise.isPerSide ? 2 : 1)
    }

    public static func totals(_ session: SessionRecord) -> SessionTotals {
        session.exercises.reduce(into: SessionTotals()) { total, exercise in
            let one = totals(exercise, bodyweightKg: session.bodyweightKg)
            total.volumeKg += one.volumeKg
            total.sets += one.sets
            total.reps += one.reps
            total.setsWithoutLoad += one.setsWithoutLoad
            total.cardioSeconds += one.cardioSeconds
            total.cardioMeters += one.cardioMeters
        }
    }

    public static func totals(_ exercise: ExerciseRecord, bodyweightKg: Double?) -> SessionTotals {
        exercise.workingSets.reduce(into: SessionTotals()) { total, set in
            guard exercise.kind != .cardio else {
                total.cardioSeconds += set.seconds
                total.cardioMeters += set.distanceMeters ?? 0
                return
            }
            total.volumeKg += volume(set, in: exercise, bodyweightKg: bodyweightKg)
            total.sets += 1
            if exercise.kind.usesReps, load(set, in: exercise, bodyweightKg: bodyweightKg) == nil { total.setsWithoutLoad += 1 }
            total.reps += exercise.kind.usesReps ? set.reps : 0
        }
    }

    /// Best value of `metric` for one exercise in one session, or nil when it does not apply.
    public static func best(_ metric: StrengthMetric, _ exercise: ExerciseRecord, bodyweightKg: Double?) -> Double? {
        guard exercise.kind.metrics(bodyweightFraction: exercise.bodyweightFraction).contains(metric) else { return nil }
        let sets = exercise.workingSets
        let value: Double? = switch metric {
        case .estimatedOneRepMax:
            sets.compactMap { set in
                load(set, in: exercise, bodyweightKg: bodyweightKg).flatMap { estimatedOneRepMax(loadKg: $0, reps: set.reps) }
            }.max()
        // One number says nothing without its weight, see `repsAtWeight`.
        case .repsAtWeight: nil
        case .heaviestSet: sets.map(\.weightKg).max()
        case .sessionVolume:
            // A sum without some of its sets would look like a drop.
            totals(exercise, bodyweightKg: bodyweightKg).setsWithoutLoad > 0 ? nil : totals(exercise, bodyweightKg: bodyweightKg).volumeKg
        case .mostReps: sets.map { Double($0.reps) }.max()
        case .longestHold: sets.map { Double($0.seconds) }.max()
        case .longestDistance: sets.compactMap(\.distanceMeters).max()
        }
        return value.flatMap { $0 > 0 ? $0 : nil }
    }

    /// The same exercise can appear twice in a workout; its sets count as one. Another machine is another exercise here.
    static func merged(_ id: String, variant: String? = nil, in session: SessionRecord) -> ExerciseRecord? {
        let same = session.exercises.filter { $0.exerciseID == id && (variant == nil || $0.variant == variant) }
        guard var first = same.first else { return nil }
        first.sets = same.filter { $0.kind == first.kind && $0.variant == first.variant }.flatMap(\.sets)
        return first
    }

    public static func progression(_ metric: StrengthMetric, exerciseID: String, variant: String? = nil, sessions: [SessionRecord]) -> [ProgressPoint] {
        sessions.sorted { $0.date < $1.date }.compactMap { session in
            guard let exercise = merged(exerciseID, variant: variant, in: session),
                  let value = best(metric, exercise, bodyweightKg: session.bodyweightKg) else { return nil }
            return ProgressPoint(id: session.id, date: session.date, value: value)
        }
    }

    /// The weight as a key: pounds stored as kilograms differ in the last digits.
    static func weightKey(_ kg: Double) -> Int { Int((kg * 100).rounded()) }

    /// Repetitions at each weight used on this machine, the weight with the most workouts first.
    public static func repsAtWeights(exerciseID: String, variant: String, sessions: [SessionRecord]) -> [WeightSeries] {
        let sorted = sessions.sorted { $0.date < $1.date }
        guard let kind = sorted.last(where: { $0.performance(of: exerciseID, variant: variant) != nil })?.performance(of: exerciseID, variant: variant)?.kind, kind.usesReps else { return [] }
        var series: [Int: WeightSeries] = [:]
        for session in sorted {
            guard let exercise = session.performance(of: exerciseID, kind: kind, variant: variant) else { continue }
            for (key, sets) in Dictionary(grouping: exercise.workingSets, by: { weightKey($0.weightKg) }) {
                series[key, default: WeightSeries(weightKg: sets[0].weightKg, points: [])].points
                    .append(ProgressPoint(id: session.id, date: session.date, value: Double(sets.map(\.reps).max() ?? 0)))
            }
        }
        return series.values.sorted { a, b in
            (b.points.count, b.points.last?.date ?? .distantPast, b.weightKg) < (a.points.count, a.points.last?.date ?? .distantPast, a.weightKg)
        }
    }

    /// The metric a chart should open with: the estimate when it covers the training, otherwise the repetitions at the same weight, otherwise anything that has data.
    public static func suggestedMetric(kind: ExerciseKind, bodyweightFraction: Double, exerciseID: String, variant: String, sessions: [SessionRecord]) -> StrengthMetric {
        let metrics = kind.metrics(bodyweightFraction: bodyweightFraction)
        guard metrics.contains(.repsAtWeight) else { return metrics[0] }
        let trained = sessions.count { $0.performance(of: exerciseID, variant: variant) != nil }
        let estimates = progression(.estimatedOneRepMax, exerciseID: exerciseID, variant: variant, sessions: sessions).count
        if estimates >= 2, estimates * 2 >= trained { return .estimatedOneRepMax }
        let series = repsAtWeights(exerciseID: exerciseID, variant: variant, sessions: sessions).first?.points.count ?? 0
        if series >= 2 { return .repsAtWeight }
        return estimates > 0 || series == 0 ? .estimatedOneRepMax : .repsAtWeight
    }

    /// Workouts where every set was too long for the estimate, so a chart of it leaves them out.
    public static func workoutsWithoutEstimate(exerciseID: String, variant: String, sessions: [SessionRecord]) -> Int {
        sessions.count { $0.performance(of: exerciseID, variant: variant)?.workingSets.allSatisfy { $0.reps > maxRepsForOneRepMax } == true }
    }

    /// The hardest set of a workout against the hardest one of the next. Nil for different exercises, machines or kinds, and without sets.
    /// Better means at least the same weight and repetitions, and one of them more. More weight with fewer repetitions can't be judged without a formula.
    public static func compare(_ old: ExerciseRecord, _ new: ExerciseRecord) -> LastChange? {
        guard old.exerciseID == new.exerciseID, old.variant == new.variant, old.kind == new.kind else { return nil }
        // Less help from the machine is the harder set.
        func value(_ s: SetRecord) -> (weight: Int, count: Int) { !old.kind.usesReps ? (0, s.seconds) : (old.kind == .assisted ? -weightKey(s.weightKg) : weightKey(s.weightKg), s.reps) }
        func covers(_ a: SetRecord, _ b: SetRecord) -> Bool { value(a).weight >= value(b).weight && value(a).count >= value(b).count }
        func hardest(_ sets: [SetRecord]) -> SetRecord? { sets.max { value($0) < value($1) } }
        guard let a = hardest(old.workingSets), let b = hardest(new.workingSets) else { return nil }
        // Any set of the new workout may beat the old one, also when a heavier but shorter one came on top.
        if let match = hardest(new.workingSets.filter { covers($0, a) }) { return LastChange(result: covers(a, match) ? .same : .better, old: a, new: match, kind: old.kind) }
        return LastChange(result: covers(a, b) ? .worse : .unclear, old: a, new: b, kind: old.kind)
    }

    public struct LastChange: Hashable, Sendable {
        public var result: SetComparison
        public var old: SetRecord
        public var new: SetRecord
        public var kind: ExerciseKind
    }
    /// The last two workouts with this exercise on this machine.
    public static func lastChange(exerciseID: String, variant: String, sessions: [SessionRecord]) -> LastChange? {
        let found = Array(sessions.sorted { $0.date > $1.date }.lazy.compactMap { $0.performance(of: exerciseID, variant: variant) }.prefix(2))
        return found.count == 2 ? compare(found[1], found[0]) : nil
    }

    /// Every time a previous best was beaten, oldest first. The first time an exercise is done sets
    /// the baseline and is not celebrated as a record. Session volume is not a record metric.
    /// Where the body is part of the load, a heavier body alone is no record: the result must also win at the body weight of the old one.
    public static func records(sessions: [SessionRecord]) -> [RecordEntry] {
        struct Key: Hashable { let exercise: String; let variant: String; let kind: ExerciseKind; let metric: StrengthMetric }
        struct Part: Hashable { let id: String; let variant: String }
        var bests: [Key: (value: Double, bodyweightKg: Double?)] = [:]
        var out: [RecordEntry] = []
        for session in sessions.sorted(by: { $0.date < $1.date }) {
            var seen = Set<Part>()
            for part in session.exercises.map({ Part(id: $0.exerciseID, variant: $0.variant) }) where seen.insert(part).inserted {
                guard let exercise = merged(part.id, variant: part.variant, in: session) else { continue }
                for metric in exercise.kind.metrics(bodyweightFraction: exercise.bodyweightFraction) where metric != .sessionVolume {
                    // Reps with a loaded bar only mean something at the same weight.
                    if metric == .mostReps, exercise.kind != .bodyweight { continue }
                    guard let value = best(metric, exercise, bodyweightKg: session.bodyweightKg) else { continue }
                    let key = Key(exercise: part.id, variant: part.variant, kind: exercise.kind, metric: metric)
                    if let old = bests[key] {
                        guard value > old.value + 0.001 else { continue }
                        if metric == .estimatedOneRepMax, exercise.kind != .weighted,
                           (best(metric, exercise, bodyweightKg: old.bodyweightKg) ?? 0) <= old.value + 0.001 { continue }
                        out.append(RecordEntry(exerciseID: part.id, exerciseName: exercise.name, metric: metric, value: value,
                                               previousValue: old.value, date: session.date, sessionID: session.id))
                    }
                    bests[key] = (value, session.bodyweightKg)
                }
            }
        }
        return out
    }
}
