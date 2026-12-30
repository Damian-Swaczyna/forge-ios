import Foundation
import SwiftData

/// Models as they were in versions 1 and 2. They only exist so that old databases can be opened: never change them.
enum FrozenNutrition {
    @Model
    final class FoodProduct {
        var id: UUID = UUID()
        var name: String = ""
        var brand: String = ""
        var barcode: String?
        var isLiquid: Bool = false
        var kcal: Double = 0
        var protein: Double = 0
        var carbs: Double = 0
        var fat: Double = 0
        var fiber: Double = 0
        var isFavorite: Bool = false
        var useCount: Int = 0
        var lastAmount: Double = 100
        var lastUsedAt: Date = Date.now
        var sourceRaw: String = "manual"
        @Relationship(deleteRule: .nullify, inverse: \FrozenNutrition.FoodEntry.product) var entries: [FrozenNutrition.FoodEntry]? = []
        init() {}
    }

    @Model
    final class Meal {
        var id: UUID = UUID()
        var name: String = ""
        var order: Int = 0
        var day: Date = Date.now
        @Relationship(deleteRule: .cascade, inverse: \FrozenNutrition.FoodEntry.meal) var entries: [FrozenNutrition.FoodEntry]? = []
        init() {}
    }

    @Model
    final class FoodEntry {
        var id: UUID = UUID()
        var meal: FrozenNutrition.Meal?
        var product: FrozenNutrition.FoodProduct?
        var name: String = ""
        var amount: Double = 0
        var unit: String = "g"
        var kcal: Double = 0
        var protein: Double = 0
        var carbs: Double = 0
        var fat: Double = 0
        var fiber: Double = 0
        var loggedAt: Date = Date.now
        init() {}
    }
}

/// Training models as they were in versions 1 to 3, before the muscles were copied into each workout. Never change them.
enum FrozenTraining {
    @Model
    final class Exercise {
        var slug: String = UUID().uuidString
        var name: String = ""
        var categoryRaw: String = "chest"
        var equipmentRaw: String = "other"
        var kindRaw: String = "weighted"
        var difficultyRaw: String = "beginner"
        var isPerSide: Bool = false
        var bodyweightFraction: Double = 0
        var instructions: [String] = []
        var isCustom: Bool = false
        var isArchived: Bool = false
        var isFavorite: Bool = false
        var createdAt: Date = Date.now
        @Attribute(.externalStorage) var imageData: Data?
        @Relationship(deleteRule: .cascade, inverse: \FrozenTraining.ExerciseMuscleMapping.exercise) var mappings: [FrozenTraining.ExerciseMuscleMapping]? = []
        @Relationship(deleteRule: .nullify, inverse: \FrozenTraining.WorkoutExercise.exercise) var uses: [FrozenTraining.WorkoutExercise]? = []
        init() {}
    }

    @Model
    final class ExerciseMuscleMapping {
        var exercise: FrozenTraining.Exercise?
        var muscleRaw: String = "chest"
        var roleRaw: String = "primary"
        var contribution: Double = 1
        init() {}
    }

    @Model
    final class Workout {
        var id: UUID = UUID()
        var name: String = ""
        var startedAt: Date = Date.now
        var endedAt: Date?
        var notes: String = ""
        var sourceRaw: String = "forge"
        var healthUUID: String?
        var bodyweightKg: Double?
        @Relationship(deleteRule: .cascade, inverse: \FrozenTraining.WorkoutExercise.workout) var items: [FrozenTraining.WorkoutExercise]? = []
        init() {}
    }

    @Model
    final class WorkoutExercise {
        var id: UUID = UUID()
        var order: Int = 0
        var workout: FrozenTraining.Workout?
        var exercise: FrozenTraining.Exercise?
        var notes: String = ""
        var restSeconds: Int = 90
        var exerciseSlug: String = ""
        var exerciseName: String = ""
        var kindRaw: String = "weighted"
        var isPerSide: Bool = false
        var bodyweightFraction: Double = 0
        @Relationship(deleteRule: .cascade, inverse: \FrozenTraining.WorkoutSet.item) var sets: [FrozenTraining.WorkoutSet]? = []
        init() {}
    }

    @Model
    final class WorkoutSet {
        var id: UUID = UUID()
        var order: Int = 0
        var item: FrozenTraining.WorkoutExercise?
        var weightKg: Double = 0
        var reps: Int = 0
        var seconds: Int = 0
        var rpe: Double?
        var isWarmup: Bool = false
        var isCompleted: Bool = false
        var completedAt: Date?
        var restedSeconds: Int?
        init() {}
    }

    static let models: [any PersistentModel.Type] = [Exercise.self, ExerciseMuscleMapping.self, Workout.self, WorkoutExercise.self, WorkoutSet.self]
}

/// Training models as they were in versions 4 and 5, before a set had a distance. Never change them.
enum FrozenTraining5 {
    @Model
    final class Exercise {
        var slug: String = UUID().uuidString
        var name: String = ""
        var categoryRaw: String = "chest"
        var equipmentRaw: String = "other"
        var kindRaw: String = "weighted"
        var difficultyRaw: String = "beginner"
        var isPerSide: Bool = false
        var bodyweightFraction: Double = 0
        var instructions: [String] = []
        var isCustom: Bool = false
        var isArchived: Bool = false
        var isFavorite: Bool = false
        var createdAt: Date = Date.now
        @Attribute(.externalStorage) var imageData: Data?
        @Relationship(deleteRule: .cascade, inverse: \FrozenTraining5.ExerciseMuscleMapping.exercise) var mappings: [FrozenTraining5.ExerciseMuscleMapping]? = []
        @Relationship(deleteRule: .nullify, inverse: \FrozenTraining5.WorkoutExercise.exercise) var uses: [FrozenTraining5.WorkoutExercise]? = []
        init() {}
    }

    @Model
    final class ExerciseMuscleMapping {
        var exercise: FrozenTraining5.Exercise?
        var muscleRaw: String = "chest"
        var roleRaw: String = "primary"
        var contribution: Double = 1
        init() {}
    }

    @Model
    final class Workout {
        var id: UUID = UUID()
        var name: String = ""
        var startedAt: Date = Date.now
        var endedAt: Date?
        var notes: String = ""
        var sourceRaw: String = "forge"
        var healthUUID: String?
        var bodyweightKg: Double?
        @Relationship(deleteRule: .cascade, inverse: \FrozenTraining5.WorkoutExercise.workout) var items: [FrozenTraining5.WorkoutExercise]? = []
        init() {}
    }

    @Model
    final class WorkoutExercise {
        var id: UUID = UUID()
        var order: Int = 0
        var workout: FrozenTraining5.Workout?
        var exercise: FrozenTraining5.Exercise?
        var notes: String = ""
        var restSeconds: Int = 90
        var exerciseSlug: String = ""
        var exerciseName: String = ""
        var kindRaw: String = "weighted"
        var isPerSide: Bool = false
        var bodyweightFraction: Double = 0
        var musclesRaw: String = ""
        var variant: String = ""
        @Relationship(deleteRule: .cascade, inverse: \FrozenTraining5.WorkoutSet.item) var sets: [FrozenTraining5.WorkoutSet]? = []
        init() {}
    }

    @Model
    final class WorkoutSet {
        var id: UUID = UUID()
        var order: Int = 0
        var item: FrozenTraining5.WorkoutExercise?
        var weightKg: Double = 0
        var reps: Int = 0
        var seconds: Int = 0
        var rpe: Double?
        var isWarmup: Bool = false
        var isCompleted: Bool = false
        var completedAt: Date?
        var restedSeconds: Int?
        init() {}
    }

    static let models: [any PersistentModel.Type] = [Exercise.self, ExerciseMuscleMapping.self, Workout.self, WorkoutExercise.self, WorkoutSet.self]
}

/// Nutrition models of version 3, before products had a serving. Never change them.
enum FrozenNutrition3 {
    @Model
    final class FoodProduct {
        var id: UUID = UUID()
        var name: String = ""
        var brand: String = ""
        var barcode: String?
        var isLiquid: Bool = false
        var kcal: Double = 0
        var protein: Double = 0
        var carbs: Double = 0
        var fat: Double = 0
        var fiber: Double = 0
        var isFavorite: Bool = false
        var useCount: Int = 0
        var lastAmount: Double = 100
        var lastUsedAt: Date = Date.now
        var sourceRaw: String = "manual"
        var unknownRaw: String = "?"
        @Relationship(deleteRule: .nullify, inverse: \FrozenNutrition3.FoodEntry.product) var entries: [FrozenNutrition3.FoodEntry]? = []
        init() {}
    }

    @Model
    final class Meal {
        var id: UUID = UUID()
        var name: String = ""
        var order: Int = 0
        var day: Date = Date.now
        var dayKey: Int = 0
        @Relationship(deleteRule: .cascade, inverse: \FrozenNutrition3.FoodEntry.meal) var entries: [FrozenNutrition3.FoodEntry]? = []
        init() {}
    }

    @Model
    final class FoodEntry {
        var id: UUID = UUID()
        var meal: FrozenNutrition3.Meal?
        var product: FrozenNutrition3.FoodProduct?
        var name: String = ""
        var amount: Double = 0
        var unit: String = "g"
        var kcal: Double = 0
        var protein: Double = 0
        var carbs: Double = 0
        var fat: Double = 0
        var fiber: Double = 0
        var loggedAt: Date = Date.now
        var unknownRaw: String = "?"
        init() {}
    }

    static let models: [any PersistentModel.Type] = [FoodProduct.self, Meal.self, FoodEntry.self]
}

/// The Apple Health workout of versions 2 to 4, before it had the resting calories. Never change it.
enum FrozenHealth {
    @Model
    final class HealthWorkout {
        var healthUUID: String = ""
        var activityRaw: String = "other"
        var sourceName: String = ""
        var isFromWatch: Bool = false
        var startedAt: Date = Date.now
        var endedAt: Date = Date.now
        var activeKcal: Double?
        var distanceMeters: Double?
        var averageHeartRate: Double?
        var maxHeartRate: Double?
        var sessionID: UUID?
        var isDuplicate: Bool = false
        init() {}
    }
}

/// Version 1 of the database, as installed with stage 1. Its models must not change any more:
/// add new models to a new version, or freeze a copy of the old model above before changing it.
enum ForgeSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] {
        FrozenTraining.models + [UserProfile.self, PersonalRecord.self, BodyMeasurement.self, ProgressPhoto.self, HealthMetric.self, Supplement.self, SupplementLog.self,
                                 FrozenNutrition.FoodProduct.self, FrozenNutrition.Meal.self, FrozenNutrition.FoodEntry.self]
    }
}

/// Version 2 adds workouts imported from Apple Health.
enum ForgeSchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)
    static var models: [any PersistentModel.Type] { ForgeSchemaV1.models + [FrozenHealth.HealthWorkout.self] }
}

/// Version 3 adds the calendar day of a meal and which nutrition values are unknown.
enum ForgeSchemaV3: VersionedSchema {
    static let versionIdentifier = Schema.Version(3, 0, 0)
    static var models: [any PersistentModel.Type] {
        FrozenTraining.models + FrozenNutrition3.models + [UserProfile.self, PersonalRecord.self, BodyMeasurement.self, ProgressPhoto.self, HealthMetric.self,
                                                           Supplement.self, SupplementLog.self, FrozenHealth.HealthWorkout.self]
    }
}

/// Version 4 copies the trained muscles and the machine into each workout, and gives products a serving.
enum ForgeSchemaV4: VersionedSchema {
    static let versionIdentifier = Schema.Version(4, 0, 0)
    static var models: [any PersistentModel.Type] {
        FrozenTraining5.models + [UserProfile.self, PersonalRecord.self, BodyMeasurement.self, ProgressPhoto.self, HealthMetric.self, Supplement.self, SupplementLog.self,
         FoodProduct.self, Meal.self, FoodEntry.self, FrozenHealth.HealthWorkout.self]
    }
}

/// Version 5 adds the training plan and the resting calories of an Apple Health workout.
enum ForgeSchemaV5: VersionedSchema {
    static let versionIdentifier = Schema.Version(5, 0, 0)
    static var models: [any PersistentModel.Type] {
        FrozenTraining5.models + [UserProfile.self, PersonalRecord.self, BodyMeasurement.self, ProgressPhoto.self, HealthMetric.self, Supplement.self, SupplementLog.self,
         FoodProduct.self, Meal.self, FoodEntry.self, HealthWorkout.self, PlanDay.self, PlanItem.self, PlanSession.self]
    }
}

/// Version 6 gives a set a distance, for cardio.
enum ForgeSchemaV6: VersionedSchema {
    static let versionIdentifier = Schema.Version(6, 0, 0)
    static var models: [any PersistentModel.Type] {
        [UserProfile.self, Exercise.self, ExerciseMuscleMapping.self, Workout.self, WorkoutExercise.self, WorkoutSet.self,
         PersonalRecord.self, BodyMeasurement.self, ProgressPhoto.self, HealthMetric.self, Supplement.self, SupplementLog.self,
         FoodProduct.self, Meal.self, FoodEntry.self, HealthWorkout.self, PlanDay.self, PlanItem.self, PlanSession.self]
    }
}

/// Every step only adds columns with defaults, so nothing can get lost. `SeedService` then fills in the new ones.
enum ForgeMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [ForgeSchemaV1.self, ForgeSchemaV2.self, ForgeSchemaV3.self, ForgeSchemaV4.self, ForgeSchemaV5.self, ForgeSchemaV6.self] }
    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: ForgeSchemaV1.self, toVersion: ForgeSchemaV2.self), .lightweight(fromVersion: ForgeSchemaV2.self, toVersion: ForgeSchemaV3.self),
         .lightweight(fromVersion: ForgeSchemaV3.self, toVersion: ForgeSchemaV4.self), .lightweight(fromVersion: ForgeSchemaV4.self, toVersion: ForgeSchemaV5.self),
         .lightweight(fromVersion: ForgeSchemaV5.self, toVersion: ForgeSchemaV6.self)]
    }
}

enum Database {
    /// Goes up with every new `ForgeSchemaV…`.
    static let version = 6

    static func container(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        // Missing on a fresh install. Creating it first avoids a recovery attempt and its error log.
        try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        let schema = Schema(versionedSchema: ForgeSchemaV6.self)
        let configuration: ModelConfiguration = if let url {
            ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        } else {
            ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        }
        return try ModelContainer(for: schema, migrationPlan: ForgeMigrationPlan.self, configurations: configuration)
    }
}
