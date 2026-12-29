import Foundation

/// Plain value snapshots of a workout. The analytics only see these, never the database.
public struct SetRecord: Hashable, Sendable {
    public var weightKg: Double
    public var reps: Int
    public var seconds: Int
    public var rpe: Double?
    public var isCompleted: Bool
    public var isWarmup: Bool

    public init(weightKg: Double = 0, reps: Int = 0, seconds: Int = 0, rpe: Double? = nil,
                isCompleted: Bool = true, isWarmup: Bool = false) {
        self.weightKg = weightKg
        self.reps = reps
        self.seconds = seconds
        self.rpe = rpe
        self.isCompleted = isCompleted
        self.isWarmup = isWarmup
    }
}

public struct ExerciseRecord: Hashable, Sendable {
    public var exerciseID: String
    public var name: String
    public var kind: ExerciseKind
    public var isPerSide: Bool
    public var bodyweightFraction: Double
    public var muscles: [MuscleInvolvement]
    public var sets: [SetRecord]

    public init(exerciseID: String, name: String, kind: ExerciseKind, isPerSide: Bool = false,
                bodyweightFraction: Double = 0, muscles: [MuscleInvolvement], sets: [SetRecord]) {
        self.exerciseID = exerciseID
        self.name = name
        self.kind = kind
        self.isPerSide = isPerSide
        self.bodyweightFraction = bodyweightFraction
        self.muscles = muscles
        self.sets = sets
    }

    /// Completed, non-warm-up sets with something in them.
    public var workingSets: [SetRecord] {
        sets.filter { $0.isCompleted && !$0.isWarmup && (kind == .timed ? $0.seconds > 0 : $0.reps > 0) }
    }
}

public struct SessionRecord: Hashable, Sendable, Identifiable {
    public var id: UUID
    public var date: Date
    /// Body weight on that day, if known. Needed for bodyweight and assisted lifts.
    public var bodyweightKg: Double?
    public var exercises: [ExerciseRecord]

    public init(id: UUID = UUID(), date: Date, bodyweightKg: Double? = nil, exercises: [ExerciseRecord]) {
        self.id = id
        self.date = date
        self.bodyweightKg = bodyweightKg
        self.exercises = exercises
    }

    /// Everything done of one exercise, also when it appears more than once in the workout. Nil without working sets.
    /// Results are only comparable within one kind: 30 kg lifted, added to the body or taken off by a machine are different things.
    public func performance(of exerciseID: String, kind: ExerciseKind? = nil) -> ExerciseRecord? {
        let found = exercises.filter { $0.exerciseID == exerciseID && (kind == nil || $0.kind == kind) && !$0.workingSets.isEmpty }
        guard var first = found.first else { return nil }
        first.sets = found.filter { $0.kind == first.kind }.flatMap(\.sets)
        return first
    }
}
