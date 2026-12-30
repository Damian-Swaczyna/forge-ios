import Foundation
import SwiftData
import ForgeCore

// Every model property has a default and every relationship is optional or empty by default,
// which keeps the schema compatible with CloudKit if syncing is added later.

@Model
final class Exercise {
    /// Catalog id for built-in exercises, a UUID string for custom ones.
    var slug: String = UUID().uuidString
    var name: String = ""
    var categoryRaw: String = ExerciseCategory.chest.rawValue
    var equipmentRaw: String = Equipment.other.rawValue
    var kindRaw: String = ExerciseKind.weighted.rawValue
    var difficultyRaw: String = Difficulty.beginner.rawValue
    var isPerSide: Bool = false
    var bodyweightFraction: Double = 0
    var instructions: [String] = []
    var isCustom: Bool = false
    var isArchived: Bool = false
    var isFavorite: Bool = false
    var createdAt: Date = Date.now
    @Attribute(.externalStorage) var imageData: Data?
    @Relationship(deleteRule: .cascade, inverse: \ExerciseMuscleMapping.exercise) var mappings: [ExerciseMuscleMapping]? = []
    @Relationship(deleteRule: .nullify, inverse: \WorkoutExercise.exercise) var uses: [WorkoutExercise]? = []

    init(slug: String = UUID().uuidString, name: String) {
        self.slug = slug
        self.name = name
    }

    var category: ExerciseCategory {
        get { ExerciseCategory(rawValue: categoryRaw) ?? .chest }
        set { categoryRaw = newValue.rawValue }
    }
    var equipment: Equipment {
        get { Equipment(rawValue: equipmentRaw) ?? .other }
        set { equipmentRaw = newValue.rawValue }
    }
    var kind: ExerciseKind {
        get { ExerciseKind(rawValue: kindRaw) ?? .weighted }
        set { kindRaw = newValue.rawValue }
    }
    var difficulty: Difficulty {
        get { Difficulty(rawValue: difficultyRaw) ?? .beginner }
        set { difficultyRaw = newValue.rawValue }
    }
    var involvements: [MuscleInvolvement] {
        (mappings ?? []).compactMap(\.involvement).sorted {
            ($0.role == .primary ? 0 : 1, -$0.contribution, $0.muscle.name) < ($1.role == .primary ? 0 : 1, -$1.contribution, $1.muscle.name)
        }
    }
    func muscleNames(_ role: MuscleRole) -> String {
        involvements.filter { $0.role == role }.map(\.muscle.name).joined(separator: ", ")
    }

    /// For lists. A built-in exercise is described by the catalog, which saves reading its muscles from the database row by row.
    var primaryMuscleNames: String { ExerciseCatalog.primaryMuscleNames[slug] ?? muscleNames(.primary) }

    func setInvolvements(_ list: [MuscleInvolvement], in context: ModelContext) {
        for old in mappings ?? [] { context.delete(old) }
        mappings = list.map(ExerciseMuscleMapping.init)
    }
}

/// Which muscle an exercise trains, in what role and how strongly. The anatomy map is driven by these rows.
@Model
final class ExerciseMuscleMapping {
    var exercise: Exercise?
    var muscleRaw: String = MuscleGroup.chest.rawValue
    var roleRaw: String = MuscleRole.primary.rawValue
    var contribution: Double = 1

    init(_ involvement: MuscleInvolvement) {
        muscleRaw = involvement.muscle.rawValue
        roleRaw = involvement.role.rawValue
        contribution = involvement.contribution
    }

    var involvement: MuscleInvolvement? {
        guard let muscle = MuscleGroup(rawValue: muscleRaw), let role = MuscleRole(rawValue: roleRaw) else { return nil }
        return MuscleInvolvement(muscle, role, contribution: contribution)
    }
}
