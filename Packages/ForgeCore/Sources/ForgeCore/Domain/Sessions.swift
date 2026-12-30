import Foundation

/// Plain value snapshots of a workout. The analytics only see these, never the database.
public struct SetRecord: Hashable, Sendable {
    public var weightKg: Double
    public var reps: Int
    public var seconds: Int
    public var rpe: Double?
    public var isCompleted: Bool
    public var isWarmup: Bool
    /// Rest taken before this set. Nil when it wasn't timed.
    public var restedSeconds: Int?
    /// Only for cardio, and only when it was given.
    public var distanceMeters: Double?

    public init(weightKg: Double = 0, reps: Int = 0, seconds: Int = 0, rpe: Double? = nil,
                isCompleted: Bool = true, isWarmup: Bool = false, restedSeconds: Int? = nil, distanceMeters: Double? = nil) {
        self.weightKg = weightKg
        self.reps = reps
        self.seconds = seconds
        self.rpe = rpe
        self.isCompleted = isCompleted
        self.isWarmup = isWarmup
        self.restedSeconds = restedSeconds
        self.distanceMeters = distanceMeters
    }
}

public struct ExerciseRecord: Hashable, Sendable {
    public var exerciseID: String
    public var name: String
    public var kind: ExerciseKind
    public var isPerSide: Bool
    public var bodyweightFraction: Double
    /// Empty for cardio, so that minutes on a bike never look like sets for the legs.
    public var muscles: [MuscleInvolvement]
    public var sets: [SetRecord]
    /// Which machine or version was used, such as "Technogym". Empty when not given. Results of two machines are never compared.
    public var variant: String

    public init(exerciseID: String, name: String, kind: ExerciseKind, isPerSide: Bool = false,
                bodyweightFraction: Double = 0, muscles: [MuscleInvolvement], sets: [SetRecord], variant: String = "") {
        self.exerciseID = exerciseID
        self.name = name
        self.kind = kind
        self.isPerSide = isPerSide
        self.bodyweightFraction = bodyweightFraction
        self.muscles = kind == .cardio ? [] : muscles
        self.sets = sets
        self.variant = variant
    }

    /// Completed, non-warm-up sets with something in them.
    public var workingSets: [SetRecord] {
        sets.filter { $0.isCompleted && !$0.isWarmup && (kind.usesReps ? $0.reps > 0 : $0.seconds > 0) }
    }
}

public struct SessionRecord: Hashable, Sendable, Identifiable {
    public var id: UUID
    public var date: Date
    /// Body weight on that day, if known. Needed for bodyweight and assisted lifts.
    public var bodyweightKg: Double?
    /// Where that body weight comes from. Everything calculated with it inherits the source.
    public var bodyweightSource: DataSource
    public var exercises: [ExerciseRecord]

    public init(id: UUID = UUID(), date: Date, bodyweightKg: Double? = nil, bodyweightSource: DataSource = .manual, exercises: [ExerciseRecord]) {
        self.id = id
        self.date = date
        self.bodyweightKg = bodyweightKg
        self.bodyweightSource = bodyweightSource
        self.exercises = exercises
    }

    /// Everything done of one exercise, also when it appears more than once in the workout. Nil without working sets.
    /// Results are only comparable within one kind: 30 kg lifted, added to the body or taken off by a machine are different things.
    /// The same goes for two machines. Without `variant`, the first one found decides.
    public func performance(of exerciseID: String, kind: ExerciseKind? = nil, variant: String? = nil) -> ExerciseRecord? {
        let found = exercises.filter { $0.exerciseID == exerciseID && (kind == nil || $0.kind == kind) && (variant == nil || $0.variant == variant) && !$0.workingSets.isEmpty }
        guard var first = found.first else { return nil }
        first.sets = found.filter { $0.kind == first.kind && $0.variant == first.variant }.flatMap(\.sets)
        return first
    }
}
