import Foundation

/// A finished workout against the last time of each exercise, and how the repetitions held up from set to set.
public struct SessionReview: Equatable, Sendable {
    public struct Item: Hashable, Sendable, Identifiable {
        public var id: String
        public var name: String
        public var kind: ExerciseKind
        /// Nil when this exercise was done for the first time on this machine.
        public var change: StrengthAnalytics.LastChange?
        public var previousDate: Date?
        public var fatigue: Fatigue?
    }
    /// Sets in a row with one weight.
    public struct Fatigue: Hashable, Sendable {
        public var reps: [Int]
        /// The middle rest between these sets, when it was timed for at least one.
        public var restSeconds: Int?
        /// Share of the repetitions lost from the first set to the last one, never below 0.
        public var drop: Double { reps.first.map { max(0, 1 - Double(reps.last ?? 0) / Double(max(1, $0))) } ?? 0 }
        /// A longer rest to try. Only after a clear drop, a rest that was really timed, and one that wasn't long already.
        public var suggestedRest: Int? {
            guard drop >= 0.3, let restSeconds, restSeconds > 0, restSeconds < 150 else { return nil }
            return min(180, (restSeconds + 45) / 15 * 15)
        }
    }

    public let items: [Item]

    public func count(_ result: SetComparison) -> Int { items.count { $0.change?.result == result } }
    public var firstTimes: Int { items.count { $0.change == nil } }

    public init(_ session: SessionRecord, history: [SessionRecord]) {
        let past = history.filter { $0.id != session.id && $0.date < session.date }.sorted { $0.date > $1.date }
        var seen = Set<String>(), items: [Item] = []
        for exercise in session.exercises where !exercise.workingSets.isEmpty {
            let key = "\(exercise.exerciseID)|\(exercise.variant)|\(exercise.kind.rawValue)"
            guard seen.insert(key).inserted, let whole = session.performance(of: exercise.exerciseID, kind: exercise.kind, variant: exercise.variant) else { continue }
            let last = past.lazy.compactMap { old in old.performance(of: exercise.exerciseID, kind: exercise.kind, variant: exercise.variant).map { (old.date, $0) } }.first
            let change = last.flatMap { StrengthAnalytics.compare($0.1, whole) }
            items.append(Item(id: key, name: exercise.name, kind: exercise.kind, change: change, previousDate: change == nil ? nil : last?.0, fatigue: Self.fatigue(exercise)))
        }
        self.items = items
    }

    /// The longest run of at least three sets with the same weight. Sets with other weights say nothing about tiredness.
    static func fatigue(_ exercise: ExerciseRecord) -> Fatigue? {
        guard exercise.kind.usesReps else { return nil }
        var best: [SetRecord] = [], run: [SetRecord] = []
        for set in exercise.workingSets {
            if let last = run.last, StrengthAnalytics.weightKey(last.weightKg) != StrengthAnalytics.weightKey(set.weightKg) { run = [] }
            run.append(set)
            if run.count > best.count { best = run }
        }
        guard best.count >= 3 else { return nil }
        let rests = best.dropFirst().compactMap(\.restedSeconds).filter { $0 > 0 }.sorted()
        return Fatigue(reps: best.map(\.reps), restSeconds: rests.isEmpty ? nil : rests[rests.count / 2])
    }
}
