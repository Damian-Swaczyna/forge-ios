import Foundation
import SwiftData
import ForgeCore

enum WorkoutSource: String, Codable, Sendable {
    case forge, appleHealth, appleWatch
}

@Model
final class Workout {
    var id: UUID = UUID()
    var name: String = ""
    var startedAt: Date = Date.now
    /// Nil while the workout is still running.
    var endedAt: Date?
    var notes: String = ""
    var sourceRaw: String = WorkoutSource.forge.rawValue
    /// UUID of the matching Apple Health workout. Used to avoid duplicates.
    var healthUUID: String?
    var bodyweightKg: Double?
    @Relationship(deleteRule: .cascade, inverse: \WorkoutExercise.workout) var items: [WorkoutExercise]? = []

    init(name: String, startedAt: Date = .now) {
        self.name = name
        self.startedAt = startedAt
    }

    var source: WorkoutSource { WorkoutSource(rawValue: sourceRaw) ?? .forge }
    var orderedItems: [WorkoutExercise] { (items ?? []).sorted { $0.order < $1.order } }
    var duration: TimeInterval { (endedAt ?? .now).timeIntervalSince(startedAt) }
    var hasCompletedSets: Bool { (items ?? []).contains { ($0.sets ?? []).contains(where: \.isCompleted) } }

    var record: SessionRecord {
        SessionRecord(id: id, date: startedAt, bodyweightKg: bodyweightKg, exercises: orderedItems.map(\.record))
    }
}

@Model
final class WorkoutExercise {
    var id: UUID = UUID()
    var order: Int = 0
    var workout: Workout?
    var exercise: Exercise?
    var notes: String = ""
    /// Planned rest after each set, in seconds.
    var restSeconds: Int = 90
    // Copied from the exercise so that history stays readable and correct if the exercise changes.
    var exerciseSlug: String = ""
    var exerciseName: String = ""
    var kindRaw: String = ExerciseKind.weighted.rawValue
    var isPerSide: Bool = false
    var bodyweightFraction: Double = 0
    /// The trained muscles at that time, see `MuscleInvolvement.encode`. Empty until `SeedService` fills it in for old rows.
    var musclesRaw: String = ""
    /// Which machine or version was used. Empty when not given.
    var variant: String = ""
    @Relationship(deleteRule: .cascade, inverse: \WorkoutSet.item) var sets: [WorkoutSet]? = []

    init(exercise: Exercise, order: Int, restSeconds: Int) {
        self.exercise = exercise
        self.order = order
        self.restSeconds = restSeconds
        exerciseSlug = exercise.slug
        exerciseName = exercise.name
        kindRaw = exercise.kindRaw
        isPerSide = exercise.isPerSide
        bodyweightFraction = exercise.bodyweightFraction
        muscles = exercise.involvements
    }

    /// What this exercise trained when it was done. Later changes of the exercise don't rewrite it.
    var muscles: [MuscleInvolvement] {
        get { musclesRaw.isEmpty ? exercise?.involvements ?? [] : MuscleInvolvement.decode(musclesRaw) }
        set { musclesRaw = MuscleInvolvement.encode(newValue) }
    }

    var kind: ExerciseKind { ExerciseKind(rawValue: kindRaw) ?? .weighted }
    var orderedSets: [WorkoutSet] { (sets ?? []).sorted { $0.order < $1.order } }

    var record: ExerciseRecord {
        ExerciseRecord(exerciseID: exerciseSlug, name: exerciseName, kind: kind, isPerSide: isPerSide,
                       bodyweightFraction: bodyweightFraction, muscles: muscles,
                       sets: orderedSets.map(\.record), variant: variant)
    }
}

@Model
final class WorkoutSet {
    var id: UUID = UUID()
    var order: Int = 0
    var item: WorkoutExercise?
    var weightKg: Double = 0
    var reps: Int = 0
    var seconds: Int = 0
    var rpe: Double?
    var isWarmup: Bool = false
    var isCompleted: Bool = false
    var completedAt: Date?
    /// Rest actually taken before this set.
    var restedSeconds: Int?
    /// Only for cardio, and only when it was given.
    var distanceMeters: Double?

    init(order: Int, weightKg: Double = 0, reps: Int = 0, seconds: Int = 0, isWarmup: Bool = false, distanceMeters: Double? = nil) {
        self.order = order
        self.weightKg = weightKg
        self.reps = reps
        self.seconds = seconds
        self.isWarmup = isWarmup
        self.distanceMeters = distanceMeters
    }

    var record: SetRecord {
        SetRecord(weightKg: weightKg, reps: reps, seconds: seconds, rpe: rpe, isCompleted: isCompleted, isWarmup: isWarmup, restedSeconds: restedSeconds, distanceMeters: distanceMeters)
    }
}

/// A beaten best. Rebuilt from the workouts whenever one is saved, edited or deleted.
@Model
final class PersonalRecord {
    var id: UUID = UUID()
    var exerciseSlug: String = ""
    var exerciseName: String = ""
    var metricRaw: String = StrengthMetric.estimatedOneRepMax.rawValue
    var value: Double = 0
    var previousValue: Double = 0
    var date: Date = Date.now
    var workoutID: UUID = UUID()

    init(_ entry: RecordEntry) {
        exerciseSlug = entry.exerciseID
        exerciseName = entry.exerciseName
        metricRaw = entry.metric.rawValue
        value = entry.value
        previousValue = entry.previousValue
        date = entry.date
        workoutID = entry.sessionID
    }

    var metric: StrengthMetric { StrengthMetric(rawValue: metricRaw) ?? .estimatedOneRepMax }
}
