import Foundation

/// What a weight on one machine means on another one. Only the user's own results decide, never a table of machines.
public struct MachineTranslator: Sendable {
    public struct Machine: Equatable, Sendable, Identifiable {
        /// Empty for a machine without a name.
        public var variant: String
        public var workouts: Int
        public var lastDate: Date
        /// The best set of the latest workout that has an estimate.
        public var best: SetRecord
        /// Middle estimate of the last three workouts.
        var strength: Double
        public var id: String { variant }
    }
    /// Workouts needed on each machine.
    public static let minimumWorkouts = 2
    /// Results further apart than this say more about progress than about the machines.
    public static let longestGapDays = 90.0

    /// The machine used last comes first.
    public let machines: [Machine]

    public init(exerciseID: String, sessions: [SessionRecord]) {
        var found: [String: [(date: Date, best: SetRecord, value: Double)]] = [:]
        for session in sessions.sorted(by: { $0.date > $1.date }) {
            for variant in Set(session.exercises.filter { $0.exerciseID == exerciseID && $0.kind == .weighted }.map(\.variant)) {
                guard let record = session.performance(of: exerciseID, kind: .weighted, variant: variant) else { continue }
                let sets = record.workingSets.compactMap { set in StrengthAnalytics.estimatedOneRepMax(loadKg: set.weightKg, reps: set.reps).map { (set, $0) } }
                guard let best = sets.max(by: { $0.1 < $1.1 }) else { continue }
                found[variant, default: []].append((session.date, best.0, best.1))
            }
        }
        machines = found.compactMap { variant, list in
            AgentMath.median(list.prefix(3).map(\.value)).map { Machine(variant: variant, workouts: list.count, lastDate: list[0].date, best: list[0].best, strength: $0) }
        }.sorted { ($1.lastDate, $0.variant) < ($0.lastDate, $1.variant) }
    }

    public var usable: [Machine] { machines.filter { $0.workouts >= Self.minimumWorkouts } }

    /// The weight for the same repetitions, rounded down to what the other machine has. Nil when there is too little to go by.
    public func weight(_ kg: Double, from: String, to: String, stepKg: Double?) -> Double? {
        guard from != to, kg.isFinite, kg > 0, let a = usable.first(where: { $0.variant == from }), let b = usable.first(where: { $0.variant == to }), a.strength > 0,
              abs(a.lastDate.timeIntervalSince(b.lastDate)) <= Self.longestGapDays * 86_400 else { return nil }
        let step = stepKg.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? WarmUp.defaultStepKg
        // Counted from a weight that was really used there, so that the result exists on that machine.
        let exact = kg * b.strength / a.strength
        let result = b.best.weightKg + ((exact - b.best.weightKg) / step + 0.000_001).rounded(.down) * step
        return result > 0.01 ? result : nil
    }
}
