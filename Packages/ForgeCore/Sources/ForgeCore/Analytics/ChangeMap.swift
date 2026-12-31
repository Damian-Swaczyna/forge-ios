import Foundation

/// Muscles put together the way people talk about them.
public enum BodyPart: String, CaseIterable, Codable, Sendable, Identifiable {
    case chest, back, shoulders, biceps, triceps, core, legs, calves
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .chest: "Klatka"
        case .back: "Plecy"
        case .shoulders: "Barki"
        case .biceps: "Biceps"
        case .triceps: "Triceps"
        case .core: "Brzuch"
        case .legs: "Nogi"
        case .calves: "Łydki"
        }
    }
    public var muscles: Set<MuscleGroup> {
        switch self {
        case .chest: [.chest]
        case .back: [.lats, .rhomboids, .traps, .lowerBack]
        case .shoulders: [.frontDelts, .sideDelts, .rearDelts, .rotatorCuff]
        case .biceps: [.biceps, .forearms]
        case .triceps: [.triceps]
        case .core: [.abs, .obliques]
        case .legs: [.quads, .hamstrings, .glutes, .adductors]
        case .calves: [.calves, .tibialis]
        }
    }
    /// The exercise is mainly for this part.
    public func isTrained(by exercise: ExerciseRecord) -> Bool { exercise.muscles.contains { $0.role == .primary && muscles.contains($0.muscle) } }
}

/// What a few months of training did: work per part of the body and how the measurements moved.
public struct ChangeMap: Sendable {
    public struct Part: Hashable, Sendable, Identifiable {
        public var part: BodyPart
        /// Working sets of exercises that are mainly for this part.
        public var sets: Int
        public var id: BodyPart { part }
    }
    public struct Change: Hashable, Sendable, Identifiable {
        public var name: String
        public var first: Sample
        public var last: Sample
        public var difference: Double { last.value - first.value }
        public var id: String { name }
    }

    public let start: Date
    public let workouts: Int
    /// All parts, the most work first.
    public let parts: [Part]
    public let loads: [MuscleGroup: MuscleLoad]

    public init(sessions: [SessionRecord], months: Int, now: Date, weighting: MuscleWeighting = .init(), calendar: Calendar = .current) {
        let start = calendar.date(byAdding: .month, value: -max(1, months), to: calendar.startOfDay(for: now)) ?? now
        let own = sessions.filter { $0.date >= start && $0.date <= now && StrengthAnalytics.totals($0).sets > 0 }
        self.start = start
        workouts = own.count
        loads = MuscleAnalytics.loads(own, weighting: weighting)
        let exercises = own.flatMap(\.exercises)
        parts = BodyPart.allCases.map { part in Part(part: part, sets: exercises.filter(part.isTrained).map(\.workingSets.count).reduce(0, +)) }
            .sorted { $0.sets > $1.sets }
    }

    /// Brightness against the muscle with the most work, because months have no weekly target.
    public func intensities(full: Double = 1) -> [MuscleGroup: Double] {
        let most = loads.values.map(\.effectiveSets).max() ?? 0
        return most > 0 ? loads.compactMapValues { $0.effectiveSets > 0 ? full * (0.2 + 0.8 * ($0.effectiveSets / most)) : nil } : [:]
    }

    /// The first and the last measurement of the period. Nil with fewer than two on different days.
    public func change(_ name: String, _ samples: [Sample], calendar: Calendar = .current) -> Change? {
        let own = samples.filter { $0.date >= start }.sorted { $0.date < $1.date }
        guard let first = own.first, let last = own.last, !calendar.isDate(first.date, inSameDayAs: last.date) else { return nil }
        return Change(name: name, first: first, last: last)
    }
}

/// Progress of each part of the body against the user's own beginning. Nobody else is part of it.
public struct PartLevel: Hashable, Sendable, Identifiable {
    /// Every 3% more is one level.
    public static let step = 0.03
    /// Workouts needed with one exercise on one machine.
    public static let minimumWorkouts = 6

    public var part: BodyPart
    /// 0.12 is 12% more than at the beginning.
    public var gain: Double
    /// Exercises that it was counted from.
    public var exercises: [String]
    public var id: BodyPart { part }
    public var level: Int { 1 + max(0, Int((gain / Self.step + 0.000_001).rounded(.down))) }
    /// How much of the way to the next level is done.
    public var progress: Double { gain <= 0 ? 0 : min(1, max(0, gain / Self.step - Double(level - 1))) }

    /// Best first. Parts without enough comparable workouts are left out.
    public static func all(_ sessions: [SessionRecord]) -> [PartLevel] {
        struct Key: Hashable { let id: String; let variant: String; let kind: ExerciseKind }
        var records: [Key: [(SessionRecord, ExerciseRecord)]] = [:]
        for session in sessions.sorted(by: { $0.date < $1.date }) {
            for key in Set(session.exercises.map { Key(id: $0.exerciseID, variant: $0.variant, kind: $0.kind) }) where key.kind == .weighted || key.kind == .bodyweight || key.kind == .assisted {
                if let own = session.performance(of: key.id, kind: key.kind, variant: key.variant) { records[key, default: []].append((session, own)) }
            }
        }
        var gains: [(record: ExerciseRecord, gain: Double, count: Int)] = []
        for list in records.values {
            func gain(_ metric: StrengthMetric) -> (Double, Int)? {
                let values = list.compactMap { StrengthAnalytics.best(metric, $0.1, bodyweightKg: $0.0.bodyweightKg) }
                guard values.count >= minimumWorkouts, values.count * 2 >= list.count, let a = AgentMath.median(Array(values.prefix(3))), let b = AgentMath.median(Array(values.suffix(3))), a > 0 else { return nil }
                return (b / a - 1, values.count)
            }
            // Sets above 12 repetitions have no estimate. The weight itself is then the honest measure.
            if let found = gain(.estimatedOneRepMax) ?? (list[0].1.kind == .weighted ? gain(.heaviestSet) : nil) { gains.append((list[list.count - 1].1, found.0, found.1)) }
        }
        return BodyPart.allCases.compactMap { part in
            let own = gains.filter { part.isTrained(by: $0.record) }
            let count = own.map(\.count).reduce(0, +)
            guard count > 0 else { return nil }
            return PartLevel(part: part, gain: own.map { $0.gain * Double($0.count) }.reduce(0, +) / Double(count), exercises: Set(own.map(\.record.name)).sorted())
        }.sorted { $0.gain > $1.gain }
    }
}
