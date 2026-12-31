import Foundation

/// Other exercises for the same muscles, for when the machine is taken.
public enum Swap {
    public struct Option: Hashable, Sendable, Identifiable {
        public var id: String
        public var kind: ExerciseKind
        public var muscles: [MuscleInvolvement]
        public init(id: String, kind: ExerciseKind, muscles: [MuscleInvolvement]) {
            (self.id, self.kind, self.muscles) = (id, kind, muscles)
        }
    }

    /// Main muscles count twice as much as helping ones.
    static func similarity(_ a: [MuscleInvolvement], _ b: [MuscleInvolvement]) -> Double {
        func vector(_ list: [MuscleInvolvement]) -> [MuscleGroup: Double] {
            Dictionary(list.map { ($0.muscle, $0.contribution * ($0.role == .primary ? 2 : 1)) }, uniquingKeysWith: max)
        }
        func length(_ v: [MuscleGroup: Double]) -> Double { v.values.reduce(0) { $0 + $1 * $1 }.squareRoot() }
        let (x, y) = (vector(a), vector(b))
        let size = length(x) * length(y)
        return size > 0 ? x.reduce(0) { $0 + $1.value * (y[$1.key] ?? 0) } / size : 0
    }

    /// Up to `limit` ids: `known` were done before, `new` were not. The closest ones first, and at least one of the main muscles is shared.
    public static func options(for taken: Option, in all: [Option], alreadyInWorkout: Set<String>, sessions: [SessionRecord], limit: Int = 5) -> (known: [String], new: [String]) {
        let main = Set(taken.muscles.filter { $0.role == .primary }.map(\.muscle))
        let ranked = all.compactMap { option -> (id: String, fit: Double)? in
            guard option.id != taken.id, !alreadyInWorkout.contains(option.id), (option.kind == .cardio) == (taken.kind == .cardio) else { return nil }
            if taken.kind == .cardio { return (option.id, similarity(taken.muscles, option.muscles)) }
            guard option.muscles.contains(where: { $0.role == .primary && main.contains($0.muscle) }) else { return nil }
            let fit = similarity(taken.muscles, option.muscles)
            return fit >= 0.6 ? (option.id, fit) : nil
        }
        .sorted { ($1.fit, $0.id) < ($0.fit, $1.id) }
        .map(\.id)
        let done = Set(sessions.flatMap(\.exercises).filter { !$0.workingSets.isEmpty }.map(\.exerciseID))
        let known = Array(ranked.filter(done.contains).prefix(3))
        return (known, Array(ranked.filter { !done.contains($0) }.prefix(max(0, limit - known.count))))
    }
}

/// Lighter sets before the working weight.
public enum WarmUp {
    public static let defaultStepKg = 2.5

    /// Counted down from the working weight in steps of the machine, so that every weight exists on it. Empty when the weight is too light for a warm-up.
    public static func sets(workingKg: Double, stepKg: Double?) -> [(weightKg: Double, reps: Int)] {
        let step = stepKg.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? defaultStepKg
        guard workingKg.isFinite, workingKg > 0 else { return [] }
        let plan: [(share: Double, reps: Int)] = workingKg >= 100 ? [(0.4, 10), (0.6, 5), (0.8, 3)] : [(0.5, 10), (0.75, 5)]
        var result: [(weightKg: Double, reps: Int)] = []
        for part in plan {
            let steps = (workingKg * (1 - part.share) / step - 0.000_001).rounded(.up)
            let weight = workingKg - max(1, steps) * step
            guard weight > 0.01, weight > (result.last?.weightKg ?? 0) + 0.01 else { continue }
            result.append((weight, part.reps))
        }
        return result
    }
}

/// What was trained lately, for the top of the exercise list.
public struct RecentExercise: Hashable, Sendable, Identifiable {
    public var id: String
    public var date: Date
    /// The heaviest set of that day, or the longest one.
    public var best: SetRecord
    public var kind: ExerciseKind

    public static func list(_ sessions: [SessionRecord], limit: Int = 6) -> [RecentExercise] {
        var seen = Set<String>(), result: [RecentExercise] = []
        for session in sessions.sorted(by: { $0.date > $1.date }) {
            for exercise in session.exercises {
                guard result.count < limit else { return result }
                let sets = exercise.workingSets
                let best = sets.max { a, b in
                    // Less help from the machine is the harder set.
                    let (x, y) = exercise.kind == .assisted ? (-a.weightKg, -b.weightKg) : (a.weightKg, b.weightKg)
                    return (x, a.reps, a.seconds) < (y, b.reps, b.seconds)
                }
                guard let best, seen.insert(exercise.exerciseID).inserted else { continue }
                result.append(RecentExercise(id: exercise.exerciseID, date: session.date, best: best, kind: exercise.kind))
            }
        }
        return result
    }
}

/// A weight to reach in one exercise on one machine.
public struct LiftGoal: Equatable, Sendable {
    public var goalKg: Double
    /// Heaviest working set of the latest workouts.
    public var currentKg: Double
    public var startKg: Double
    public var workouts: Int
    /// When the goal comes at the present pace. Nil when there is too little to go by, the weight stands still or the date is too far away to mean anything.
    public var expected: Date?

    public var missingKg: Double { max(0, goalKg - currentKg) }
    public var isReached: Bool { currentKg >= goalKg - 0.005 }
    public var level: Double { goalKg > 0 ? min(1, max(0, currentKg / goalKg)) : 0 }

    /// Only for kinds where more weight is better.
    public static func fits(_ kind: ExerciseKind) -> Bool { kind == .weighted || kind == .bodyweight }

    /// `points` are the heaviest sets of each workout, oldest first.
    public init?(goalKg: Double, points: [ProgressPoint], now: Date) {
        guard goalKg.isFinite, goalKg > 0, !points.isEmpty else { return nil }
        let last = Array(points.suffix(8))
        self.goalKg = goalKg
        currentKg = last.map(\.value).max() ?? 0
        startKg = last[0].value
        workouts = last.count
        expected = nil
        guard !isReached, last.count >= 4, let first = last.first?.date, let end = last.last?.date,
              end.timeIntervalSince(first) >= 21 * 86_400, now.timeIntervalSince(end) <= 28 * 86_400 else { return }
        // The middle slope of all pairs: one bad day or one typing error doesn't move it.
        var slopes: [Double] = []
        for (n, a) in last.enumerated() {
            for b in last[(n + 1)...] where b.date > a.date { slopes.append((b.value - a.value) / (b.date.timeIntervalSince(a.date) / 86_400)) }
        }
        slopes.sort()
        guard !slopes.isEmpty else { return }
        let perDay = (slopes[(slopes.count - 1) / 2] + slopes[slopes.count / 2]) / 2
        guard perDay > 0 else { return }
        let days = missingKg / perDay
        if days <= 365 { expected = now.addingTimeInterval(days * 86_400) }
    }
}
