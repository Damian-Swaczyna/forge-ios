import Foundation
import SwiftData
import ForgeCore

/// What happens to one exercise name of an imported file.
enum ImportChoice: Hashable, Sendable {
    /// The slug of an exercise in FORGE.
    case existing(String)
    /// A new exercise of the user's own with the name from the file.
    case create
    var slug: String? { if case .existing(let slug) = self { slug } else { nil } }
}

/// What an import added, so that it can be taken back.
struct ImportResult: Equatable, Sendable {
    var workouts: [UUID] = []
    var exercises: [String] = []
    var sets = 0
}

@MainActor
extension WorkoutStore {
    /// A first guess for every name. An own exercise of the same name wins, then the table of known names. An exercise that is logged in another way is never guessed.
    func importChoices(for file: WorkoutFile) -> [String: ImportChoice] {
        let library = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        let bySlug = Dictionary(library.map { ($0.slug, $0) }) { first, _ in first }
        let own = Dictionary(library.filter { $0.isCustom && !$0.isArchived }.map { ($0.name.lowercased(), $0) }) { first, _ in first }
        let sets = Self.sets(of: file)
        return Dictionary(uniqueKeysWithValues: file.names.map { name, _ in
            let kind = ExerciseMatcher.kind(of: sets[name] ?? [])
            guard let match = own[name.lowercased()] ?? ExerciseMatcher.slug(for: name).flatMap({ bySlug[$0] }), Self.fits(match.kind, kind) else { return (name, .create) }
            return (name, .existing(match.slug))
        })
    }
    static func sets(of file: WorkoutFile) -> [String: [SetRecord]] { Dictionary(file.sessions.flatMap(\.items).map { ($0.name, $0.sets) }, uniquingKeysWith: +) }
    /// Repetitions can't become seconds and the other way round.
    static func fits(_ exercise: ExerciseKind, _ logged: ExerciseKind) -> Bool {
        if exercise.usesReps || logged.usesReps { return exercise.usesReps == logged.usesReps }
        return exercise == .cardio || logged == .timed
    }

    /// Workouts of the file that aren't in the history yet.
    func newSessions(in file: WorkoutFile, choices: [String: ImportChoice]) -> [WorkoutFile.Session] {
        let done = ((try? context.fetch(FetchDescriptor<Workout>())) ?? []).map { (start: $0.startedAt, end: $0.endedAt ?? .now, slugs: Set($0.orderedItems.map(\.exerciseSlug))) }
        return file.new(besides: done, resolve: { choices[$0]?.slug })
    }

    /// Adds the workouts in one save: either all of them or none. It never changes or removes anything that was there.
    func importHistory(_ sessions: [WorkoutFile.Session], from file: WorkoutFile, choices: [String: ImportChoice]) throws -> ImportResult {
        // Typing that isn't saved yet must survive a rollback.
        try context.save()
        do {
            var result = ImportResult()
            var library = Dictionary(try context.fetch(FetchDescriptor<Exercise>()).map { ($0.slug, $0) }) { first, _ in first }
            var created: [String: Exercise] = [:]
            let sets = Self.sets(of: file)
            for session in sessions {
                let workout = Workout(name: session.name, startedAt: session.start)
                context.insert(workout)
                (workout.endedAt, workout.notes) = (max(session.end, session.start), session.notes)
                var items: [WorkoutExercise] = []
                for (order, entry) in session.items.enumerated() where !entry.sets.isEmpty {
                    let exercise: Exercise
                    if let slug = choices[entry.name]?.slug, let known = library[slug], Self.fits(known.kind, ExerciseMatcher.kind(of: entry.sets)) { exercise = known }
                    else if let known = created[entry.name] { exercise = known }
                    else {
                        exercise = makeExercise(entry.name, sets[entry.name] ?? entry.sets)
                        created[entry.name] = exercise
                        library[exercise.slug] = exercise
                        result.exercises.append(exercise.slug)
                    }
                    let item = WorkoutExercise(exercise: exercise, order: order, restSeconds: settings.values.restByExercise[exercise.slug] ?? settings.values.defaultRest)
                    context.insert(item)
                    item.notes = entry.notes
                    var rows: [WorkoutSet] = []
                    for (n, set) in entry.sets.enumerated() {
                        let row = WorkoutSet(order: n, weightKg: set.weightKg, reps: set.reps, seconds: set.seconds, isWarmup: set.isWarmup, distanceMeters: set.distanceMeters)
                        (row.isCompleted, row.rpe) = (true, set.rpe)
                        context.insert(row)
                        rows.append(row)
                    }
                    item.sets = rows
                    result.sets += rows.count
                    items.append(item)
                }
                workout.items = items
                result.workouts.append(workout.id)
            }
            try context.save()
            save()
            rebuildHistory()
            return result
        } catch {
            context.rollback()
            throw error
        }
    }

    private func makeExercise(_ name: String, _ sets: [SetRecord]) -> Exercise {
        let new = Exercise(name: name), hint = ExerciseFinder.suggestion(for: name)
        context.insert(new)
        new.isCustom = true
        new.kind = ExerciseMatcher.kind(of: sets)
        new.equipment = new.kind == .bodyweight ? .bodyweight : ExerciseMatcher.equipment(in: name)
        new.category = new.kind == .cardio ? .cardio : hint?.category ?? .core
        if new.kind != .cardio, let hint { new.setInvolvements(hint.muscles, in: context) }
        return new
    }

    /// Takes an import back. Exercises that it made go too, unless they were used since.
    func undoImport(_ result: ImportResult) throws {
        try context.save()
        do {
            let ids = Set(result.workouts), slugs = Set(result.exercises)
            for workout in try context.fetch(FetchDescriptor<Workout>()) where ids.contains(workout.id) { context.delete(workout) }
            let used = Set(try context.fetch(FetchDescriptor<Workout>()).filter { !ids.contains($0.id) }.flatMap(\.orderedItems).map(\.exerciseSlug))
            let planned = Set(try context.fetch(FetchDescriptor<PlanItem>()).map(\.exerciseSlug))
            for exercise in try context.fetch(FetchDescriptor<Exercise>()) where exercise.isCustom && slugs.contains(exercise.slug) && !used.contains(exercise.slug) && !planned.contains(exercise.slug) { context.delete(exercise) }
            try context.save()
            save()
            rebuildHistory()
        } catch {
            context.rollback()
            throw error
        }
    }
}
