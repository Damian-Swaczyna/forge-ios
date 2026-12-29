import Foundation
import SwiftData

/// Version 1 of the database, as installed with stage 1. Its models must not change any more:
/// add new models to a new version, or freeze a copy of the old model here before changing it.
enum ForgeSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] {
        [UserProfile.self, Exercise.self, ExerciseMuscleMapping.self, Workout.self, WorkoutExercise.self, WorkoutSet.self,
         PersonalRecord.self, BodyMeasurement.self, ProgressPhoto.self, HealthMetric.self, Supplement.self, SupplementLog.self,
         FoodProduct.self, Meal.self, FoodEntry.self]
    }
}

/// Version 2 adds workouts imported from Apple Health.
enum ForgeSchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)
    static var models: [any PersistentModel.Type] { ForgeSchemaV1.models + [HealthWorkout.self] }
}

enum ForgeMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [ForgeSchemaV1.self, ForgeSchemaV2.self] }
    static var stages: [MigrationStage] { [.lightweight(fromVersion: ForgeSchemaV1.self, toVersion: ForgeSchemaV2.self)] }
}

enum Database {
    static func container(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        // Missing on a fresh install. Creating it first avoids a recovery attempt and its error log.
        try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        let schema = Schema(versionedSchema: ForgeSchemaV2.self)
        let configuration: ModelConfiguration = if let url {
            ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        } else {
            ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        }
        return try ModelContainer(for: schema, migrationPlan: ForgeMigrationPlan.self, configurations: configuration)
    }
}
