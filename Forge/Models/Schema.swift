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

/// Version 1 of the database, as installed with stage 1. Its models must not change any more:
/// add new models to a new version, or freeze a copy of the old model above before changing it.
enum ForgeSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] {
        [UserProfile.self, Exercise.self, ExerciseMuscleMapping.self, Workout.self, WorkoutExercise.self, WorkoutSet.self,
         PersonalRecord.self, BodyMeasurement.self, ProgressPhoto.self, HealthMetric.self, Supplement.self, SupplementLog.self,
         FrozenNutrition.FoodProduct.self, FrozenNutrition.Meal.self, FrozenNutrition.FoodEntry.self]
    }
}

/// Version 2 adds workouts imported from Apple Health.
enum ForgeSchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)
    static var models: [any PersistentModel.Type] { ForgeSchemaV1.models + [HealthWorkout.self] }
}

/// Version 3 adds the calendar day of a meal and which nutrition values are unknown.
enum ForgeSchemaV3: VersionedSchema {
    static let versionIdentifier = Schema.Version(3, 0, 0)
    static var models: [any PersistentModel.Type] {
        [UserProfile.self, Exercise.self, ExerciseMuscleMapping.self, Workout.self, WorkoutExercise.self, WorkoutSet.self,
         PersonalRecord.self, BodyMeasurement.self, ProgressPhoto.self, HealthMetric.self, Supplement.self, SupplementLog.self,
         FoodProduct.self, Meal.self, FoodEntry.self, HealthWorkout.self]
    }
}

/// Every step only adds columns with defaults, so nothing can get lost. `SeedService.fillDayKeys` then fills in the new ones.
enum ForgeMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [ForgeSchemaV1.self, ForgeSchemaV2.self, ForgeSchemaV3.self] }
    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: ForgeSchemaV1.self, toVersion: ForgeSchemaV2.self), .lightweight(fromVersion: ForgeSchemaV2.self, toVersion: ForgeSchemaV3.self)]
    }
}

enum Database {
    static func container(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        // Missing on a fresh install. Creating it first avoids a recovery attempt and its error log.
        try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        let schema = Schema(versionedSchema: ForgeSchemaV3.self)
        let configuration: ModelConfiguration = if let url {
            ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        } else {
            ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        }
        return try ModelContainer(for: schema, migrationPlan: ForgeMigrationPlan.self, configurations: configuration)
    }
}
