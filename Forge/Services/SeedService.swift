import Foundation
import SwiftData
import ForgeCore

@MainActor
enum SeedService {
    /// Adds new built-in exercises and refreshes existing ones. Safe to run at every launch:
    /// exercises are matched by slug, so nothing is ever duplicated.
    static func syncCatalog(_ context: ModelContext) throws {
        // First of all: the catalog below may bring other muscles than the ones these workouts were done with.
        try fillMuscles(context)
        var everything = FetchDescriptor<Exercise>()
        // Read together: one question to the database instead of one for every exercise at every launch.
        everything.relationshipKeyPathsForPrefetching = [\.mappings]
        let existing = Dictionary(try context.fetch(everything).map { ($0.slug, $0) }, uniquingKeysWith: { a, _ in a })
        for d in ExerciseCatalog.all {
            let exercise = existing[d.id] ?? Exercise(slug: d.id, name: d.name)
            if existing[d.id] == nil { context.insert(exercise) }
            if exercise.name != d.name { exercise.name = d.name }
            if exercise.category != d.category { exercise.category = d.category }
            if exercise.equipment != d.equipment { exercise.equipment = d.equipment }
            if exercise.kind != d.kind { exercise.kind = d.kind }
            if exercise.difficulty != d.difficulty { exercise.difficulty = d.difficulty }
            if exercise.isPerSide != d.isPerSide { exercise.isPerSide = d.isPerSide }
            if exercise.bodyweightFraction != d.bodyweightFraction { exercise.bodyweightFraction = d.bodyweightFraction }
            if exercise.instructions != d.instructions { exercise.instructions = d.instructions }
            if Set(exercise.involvements) != Set(d.muscles) { exercise.setInvolvements(d.muscles, in: context) }
        }
        if try context.fetchCount(FetchDescriptor<UserProfile>()) == 0 { context.insert(UserProfile()) }
        try fillDayKeys(context)
        try context.save()
    }

    /// Workouts from before database version 4 took their muscles from the exercise as it is now.
    private static func fillMuscles(_ context: ModelContext) throws {
        for item in try context.fetch(FetchDescriptor<WorkoutExercise>(predicate: #Predicate { $0.musclesRaw == "" })) {
            if let list = item.exercise?.involvements, !list.isEmpty { item.muscles = list }
        }
    }

    /// Meals from before database version 3 only have the moment of midnight.
    private static func fillDayKeys(_ context: ModelContext) throws {
        for meal in try context.fetch(FetchDescriptor<Meal>(predicate: #Predicate { $0.dayKey == 0 })) { meal.dayKey = DayKey.key(forStoredMidnight: meal.day) }
    }
}
