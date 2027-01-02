import Foundation
import SwiftData
import Testing
import ForgeCore
@testable import Forge

/// Shorter and adapted workouts, own goals of muscles and several screenshots, with the real database.
@MainActor
@Suite(.serialized)
final class AdjustedWorkoutStoreTests {
    private var kept: [AppServices] = []
    private func services() throws -> AppServices {
        let s = try AppServices(container: Database.container(inMemory: true), settings: AppSettings(defaults: #require(UserDefaults(suiteName: "forge.adjusted.\(UUID().uuidString)"))), health: FakeHealth())
        kept.append(s)
        return s
    }
    private let slugs = ["triceps-pushdown", "barbell-curl", "machine-chest-press", "lat-pulldown", "leg-press", "pec-fly-machine", "lateral-raise"]
    private func plan(_ s: AppServices) throws -> PlanDay {
        let context = s.container.mainContext, day = PlanDay(name: "Trening A", order: 0)
        context.insert(day)
        for (n, slug) in slugs.enumerated() {
            let item = PlanItem(PlanTarget(exerciseID: slug, name: ExerciseCatalog.definition(slug)!.name, sets: 4), order: n)
            context.insert(item)
            item.day = day
        }
        try context.save()
        return day
    }
    private func choice(_ day: PlanDay) -> WorkoutChoice { WorkoutChoice(source: .plan(day.id), name: day.name, targets: day.record.targets, isNext: true) }
    private func finish(_ workout: Workout, leaving open: Int = 0, _ s: AppServices) {
        let sets = workout.orderedItems.flatMap(\.orderedSets)
        for set in sets.dropLast(open) {
            (set.weightKg, set.reps) = (50, 10)
            #expect(s.workouts.toggle(set))
        }
        #expect(s.workouts.finish() != nil)
    }

    @Test func aShortWorkoutLeavesThePlanAlone() throws {
        let s = try services(), day = try plan(s), before = day.record
        let short = ShortWorkout(before.targets, minutes: 30, context: s.workouts.shortContext())
        let workout = s.workouts.start(choice(day), targets: short.targets, adjustment: short.adjustment)
        #expect(workout.orderedItems.map(\.exerciseSlug) == short.targets.map(\.exerciseID) && workout.orderedItems.map(\.orderedSets.count) == short.targets.map(\.sets))
        #expect(workout.orderedItems.count < slugs.count && day.record == before)
        let removed = try #require(s.settings.values.adjustments[workout.id.uuidString]).changes.filter { $0.kind == .removed }
        #expect(!removed.isEmpty && removed.allSatisfy { !$0.reason.isEmpty })
        // The last two sets were never done, so they aren't saved.
        let planned = short.targets.map(\.sets).reduce(0, +)
        finish(workout, leaving: 2, s)
        let record = try #require(s.workouts.sessions.first)
        #expect(record.exercises.flatMap(\.workingSets).count == planned - 2 && !record.exercises.contains { e in removed.contains { $0.exerciseID == e.exerciseID } })
        #expect(s.workouts.planned[workout.id]?.targets == short.targets && s.workouts.planned[workout.id]?.dayID == day.id)
        #expect(s.workouts.start(day).orderedItems.count == slugs.count, "The next time the whole day is back")
    }
    @Test func anAdaptedWorkoutSavesItsSwapsAndNote() throws {
        let s = try services(), day = try plan(s), before = day.record
        let all = ExerciseCatalog.all.map { Swap.Option(id: $0.id, kind: $0.kind, muscles: $0.muscles) }
        let avoid = AvoidMuscle(before.targets, avoiding: [.biceps], level: .skip, available: all, sessions: [])
        let name: (String) -> String = { ExerciseCatalog.definition($0)?.name ?? $0 }
        let targets = avoid.targets(name: name) { ExerciseCatalog.definition($0)?.kind ?? .weighted }
        let workout = s.workouts.start(choice(day), targets: targets, adjustment: avoid.adjustment(note: "od wczoraj", name: name))
        for item in workout.orderedItems { #expect(item.exercise?.involvements.involvement(of: .biceps) == nil, "\(item.exerciseName)") }
        finish(workout, s)
        let saved = try #require(s.settings.values.adjustments[workout.id.uuidString])
        #expect(saved.note == "od wczoraj" && saved.changes.contains { $0.kind == .removed } && saved.changes.contains { $0.kind == .swapped } && day.record == before)
    }
    @Test func adjustmentsGoWithTheirWorkoutAndIntoTheBackup() throws {
        let s = try services(), day = try plan(s)
        let short = ShortWorkout(day.record.targets, minutes: 30, context: s.workouts.shortContext())
        let gone = s.workouts.start(choice(day), targets: short.targets, adjustment: short.adjustment)
        s.workouts.discardActive()
        #expect(s.settings.values.adjustments[gone.id.uuidString] == nil && s.workouts.planned[gone.id] == nil)
        let workout = s.workouts.start(choice(day), targets: short.targets, adjustment: short.adjustment)
        finish(workout, s)
        s.settings.setGoal(6, for: .biceps)
        let other = try services()
        other.settings.restore(try #require(s.settings.backupData()))
        #expect(other.settings.values.adjustments == s.settings.values.adjustments && other.settings.muscleGoals[.biceps] == 6)
        s.workouts.delete(workout)
        #expect(s.settings.values.adjustments.isEmpty)
    }
    @Test func aWorkoutForTheGapsIsNoDayOfThePlan() throws {
        let s = try services(), targets = ["leg-press", "gone"].map { PlanTarget(exerciseID: $0, name: $0, sets: 2) }
        let workout = s.workouts.start(WorkoutChoice(source: .gaps, name: "Zaległe mięśnie", targets: targets, isNext: true), targets: targets, adjustment: WorkoutAdjustment(changes: []))
        #expect(workout.orderedItems.map(\.exerciseSlug) == ["leg-press"] && workout.orderedItems[0].orderedSets.count == 2)
        #expect(s.workouts.planned[workout.id] == nil && s.settings.values.adjustments.isEmpty)
    }
    @Test func ownGoalsReachEveryone() throws {
        let s = try services()
        #expect(s.settings.muscleGoals[.chest] == s.settings.values.weeklySetTarget)
        s.settings.setGoal(16, for: .chest)
        #expect(try s.agent.makeSnapshot().muscleGoals[.chest] == 16)
        s.settings.setGoal(s.settings.values.weeklySetTarget, for: .chest)
        #expect(s.settings.values.muscleGoals.isEmpty)
    }
    @Test func progressAndTheNextWorkoutSayTheSame() throws {
        let s = try services(), context = s.container.mainContext
        let press = try #require(try context.fetch(FetchDescriptor<Exercise>()).first { $0.slug == "machine-chest-press" })
        for (n, reps) in [12, 13, 14].enumerated() {
            let workout = s.workouts.addPast(at: .now.addingTimeInterval(-86_400 * Double(12 - n * 4)))
            s.workouts.add([press], to: workout)
            for set in try #require(workout.orderedItems.first).orderedSets { (set.weightKg, set.reps, set.isCompleted) = (55, reps, true) }
            s.workouts.commitEdits(workout)
        }
        let progress = try #require(s.workouts.progress(of: press.slug, variant: "")), step = try #require(s.workouts.nextStep(for: press.slug))
        #expect(progress.verdict == .progress && progress.gains.first?.hasPrefix("powtórzenia z 12 do 14") == true)
        #expect(step.action == .addWeight && progress.advice == .raise && progress.adviceText.contains(NumberText.short(step.weightKg, decimals: 2)))
    }
    @Test func threeScreenshotsAreThreeWorkouts() throws {
        let s = try services(), exercises = try s.container.mainContext.fetch(FetchDescriptor<Exercise>())
        let start = Date.now.addingTimeInterval(-2 * 86_400)
        let drafts = [CardioDraft(exerciseID: "outdoor-run", start: start, seconds: 1800, meters: 5000), CardioDraft(exerciseID: "stationary-bike", start: start + 7200, seconds: 1200),
                      CardioDraft(exerciseID: "outdoor-walk", start: start + 20_000, seconds: 2400)]
        #expect(drafts.allSatisfy { $0.twin(in: drafts) == nil && $0.saved(in: s.workouts.sessions) == nil })
        for d in drafts { #expect(s.workouts.addCardio(.init(exercise: try #require(exercises.first { $0.slug == d.exerciseID }), start: d.start, seconds: d.seconds!, distanceMeters: d.meters)) != nil) }
        #expect(s.workouts.sessions.count == 3)
        // The same picture a second time is noticed.
        #expect(drafts[0].saved(in: s.workouts.sessions)?.likeness == .same)
    }
}
