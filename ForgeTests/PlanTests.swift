import CoreData
import ActivityKit
import Foundation
import SwiftData
import Testing
import ForgeCore
@testable import Forge

/// Database version 5: the plan, the resting calories and the countdown outside of the app.
@MainActor
@Suite(.serialized)
final class PlanTests {
    private var kept: [AppServices] = []
    private let fake = FakeHealth()
    private func services(url: URL? = nil) throws -> AppServices {
        let s = try AppServices(container: Database.container(inMemory: url == nil, url: url), settings: AppSettings(defaults: #require(UserDefaults(suiteName: "forge.plan.\(UUID().uuidString)"))), health: fake)
        kept.append(s)
        return s
    }
    private func exercise(_ slug: String, _ s: AppServices) throws -> Exercise {
        try #require(try s.container.mainContext.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.slug == slug })).first)
    }
    private func all<T: PersistentModel>(_ type: T.Type, _ s: AppServices) throws -> [T] { try s.container.mainContext.fetch(FetchDescriptor<T>()) }
    @discardableResult
    private func day(_ name: String, _ targets: [(String, Int)], order: Int, _ s: AppServices) throws -> PlanDay {
        let day = PlanDay(name: name, order: order), context = s.container.mainContext
        context.insert(day)
        for (n, target) in targets.enumerated() {
            let item = PlanItem(PlanTarget(exerciseID: target.0, name: try exercise(target.0, s).name, sets: target.1, low: 12, high: 15), order: n)
            context.insert(item)
            item.day = day
        }
        try context.save()
        return day
    }
    private func finish(_ workout: Workout, reps: Int, exercises: Int = .max, _ s: AppServices) throws {
        for item in workout.orderedItems.prefix(exercises) {
            for set in item.orderedSets {
                set.reps = reps
                #expect(s.workouts.toggle(set))
            }
        }
        #expect(s.workouts.finish() != nil)
    }

    /// Version 4 is on a real iPhone, so its data must open unchanged.
    /// One workout with a set, written with the frozen models of versions 4 and 5.
    private func write(_ schema: Schema, to url: URL, id: UUID, more: (ModelContext) -> Void) throws {
        let old = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
        let context = old.mainContext
        let exercise = FrozenTraining5.Exercise(), workout = FrozenTraining5.Workout(), item = FrozenTraining5.WorkoutExercise(), set = FrozenTraining5.WorkoutSet()
        context.insert(exercise)
        context.insert(workout)
        context.insert(item)
        context.insert(set)
        (exercise.slug, exercise.name, exercise.isCustom) = ("mine", "Moja maszyna", true)
        (workout.id, workout.name, workout.endedAt) = (id, "Stary", .now)
        (item.exercise, item.workout, item.exerciseSlug, item.exerciseName, item.variant, item.musclesRaw) = (exercise, workout, "mine", "Moja maszyna", "Technogym", "chest:primary:1.0")
        (set.item, set.weightKg, set.reps, set.isCompleted) = (item, 42.5, 9, true)
        more(context)
        try context.save()
    }
    private func newStore() throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appending(path: "forge.store")
    }

    @Test func aDatabaseOfVersionFourOpens() throws {
        let url = try newStore(), id = UUID()
        try write(Schema(versionedSchema: ForgeSchemaV4.self), to: url, id: id) { context in
            let imported = FrozenHealth.HealthWorkout()
            (imported.healthUUID, imported.activeKcal, imported.sessionID) = ("apple", 210, id)
            context.insert(imported)
        }
        let s = try services(url: url), session = try #require(s.workouts.sessions.first)
        #expect(session.id == id && session.exercises[0].variant == "Technogym" && session.exercises[0].sets.map(\.weightKg) == [42.5])
        let row = try #require(try all(HealthWorkout.self, s).first)
        #expect(row.healthUUID == "apple" && row.activeKcal == 210 && row.basalKcal == nil && row.totals.totalKcal == nil)
        #expect(try all(PlanDay.self, s).isEmpty && s.workouts.planned.isEmpty)
    }

    /// Version 5 is what 0.6.0 to 0.7.0 wrote.
    @Test func aDatabaseOfVersionFiveOpens() throws {
        let url = try newStore(), id = UUID()
        try write(Schema(versionedSchema: ForgeSchemaV5.self), to: url, id: id) { context in
            let day = PlanDay(name: "A", order: 0), item = PlanItem(PlanTarget(exerciseID: "leg-press", name: "Suwnica", sets: 4), order: 0)
            context.insert(day)
            context.insert(item)
            item.day = day
        }
        let s = try services(url: url), session = try #require(s.workouts.sessions.first)
        #expect(s.workouts.sessions.count == 1 && session.id == id && session.exercises.map(\.variant) == ["Technogym"])
        let set = try #require(session.exercises[0].sets.first)
        #expect(session.exercises[0].sets.count == 1 && set.weightKg == 42.5 && set.reps == 9 && set.isCompleted && set.distanceMeters == nil)
        #expect(try all(PlanDay.self, s).map(\.record.targets.first?.sets) == [4])
    }

    /// The frozen copies have to be exactly what older versions wrote, otherwise iOS can't tell which version a database is.
    /// Only the set got a new column in version 6, and before that it was the same since version 1, which `Fixtures/v050.store` proves.
    @Test func frozenModelsAreExactCopies() throws {
        func hashes(_ models: [any PersistentModel.Type]) throws -> [String: Data] { try #require(NSManagedObjectModel.makeManagedObjectModel(for: models)).entityVersionHashesByName }
        let first = try hashes(ForgeSchemaV3.models), four = try hashes(ForgeSchemaV4.models), five = try hashes(ForgeSchemaV5.models), six = try hashes(ForgeSchemaV6.models)
        let changed = Set(five.keys.filter { five[$0] != six[$0] })
        #expect(five.keys.count == six.keys.count && changed == ["WorkoutSet"])
        #expect(five["WorkoutSet"] == first["WorkoutSet"] && four["WorkoutSet"] == first["WorkoutSet"])
        #expect(["Exercise", "ExerciseMuscleMapping", "Workout", "WorkoutExercise"].allSatisfy { four[$0] == six[$0] })
    }

    @Test func aWorkoutFromThePlan() throws {
        let s = try services()
        let a = try day("A", [("leg-press", 4), ("machine-chest-press", 2)], order: 0, s), b = try day("B", [("lat-pulldown", 3)], order: 1, s)
        func next() -> String? { TrainingPlanner.nextDay([a.record, b.record], sessions: s.workouts.sessions, planned: s.workouts.planned)?.name }
        #expect(next() == "A")
        let workout = s.workouts.start(a)
        #expect(workout.name == "A" && workout.orderedItems.map { $0.orderedSets.count } == [4, 2])
        // A change of the plan doesn't rewrite what this workout was meant to be.
        a.orderedItems[0].sets = 9
        workout.orderedItems[0].orderedSets.forEach { $0.weightKg = 120 }
        try finish(workout, reps: 12, exercises: 1, s)
        let session = try #require(s.workouts.sessions.first)
        let result = PlanFulfillment(session, plan: try #require(s.workouts.planned[session.id]))
        #expect(result.plannedSets == 6 && result.doneSets == 4 && result.skipped.map(\.exerciseID) == ["machine-chest-press"])
        #expect(next() == "B")
        // 12 of 12–15 repetitions: first more repetitions, not more weight.
        let step = try #require(s.workouts.nextStep(for: "leg-press", after: session))
        #expect(step.action == .addReps && step.weightKg == 120)
        #expect(try s.agent.makeSnapshot().plan.map(\.name) == ["A", "B"])

        let second = s.workouts.start(a)
        #expect(second.orderedItems[0].orderedSets.map(\.weightKg) == Array(repeating: 120, count: 9))
        s.workouts.discardActive()
        #expect(try all(PlanSession.self, s).count == 1 && next() == "B")
        s.workouts.delete(try #require(try all(Workout.self, s).first))
        #expect(try all(PlanSession.self, s).isEmpty && s.workouts.planned.isEmpty && next() == "A")
        #expect(try all(PlanDay.self, s).count == 2)
    }

    @Test func aDayMadeFromAWorkout() throws {
        let s = try services()
        let workout = s.workouts.start(name: "Siłownia", exercises: [try exercise("leg-press", s), try exercise("lat-pulldown", s)])
        try finish(workout, reps: 14, exercises: 1, s)
        let day = try #require(s.workouts.addToPlan(workout))
        #expect(day.name == "Siłownia" && day.record.targets.map(\.text) == ["3 × 12–15"] && day.record.targets[0].exerciseID == "leg-press")
        // Removing the day leaves the exercise and the workout alone.
        s.container.mainContext.delete(day)
        s.workouts.save()
        #expect(try all(PlanItem.self, s).isEmpty && s.workouts.sessions.count == 1)
        _ = try exercise("leg-press", s)
    }

    @Test func theBackupCarriesThePlan() throws {
        let a = try services()
        let first = try day("A", [("leg-press", 2)], order: 0, a)
        try day("B", [("lat-pulldown", 3)], order: 1, a)
        try finish(a.workouts.start(first), reps: 12, a)
        let file = try backupFile(a.container.mainContext), b = try services()
        for _ in 0..<2 {
            try BackupService(context: b.container.mainContext).restore(BackupService.open(file, password: testPassword), replacingProfile: false)
            b.workouts.rebuildHistory()
            #expect(try b.agent.makeSnapshot().plan == a.agent.makeSnapshot().plan && b.workouts.planned == a.workouts.planned && b.workouts.planned.count == 1)
        }
    }

    @Test func oldImportsGetTheirRestingCaloriesOnce() async throws {
        let s = try services()
        let start = Date.now.addingTimeInterval(-7200)
        var row = HealthWorkoutData(id: "w", activity: .strength, start: start, end: start.addingTimeInterval(3600), isFromWatch: true, activeKcal: 300)
        (fake.changes.workouts, fake.changes.anchor) = ([row], Data([1]))
        await s.health.connect()
        s.settings.update { $0.healthHasBasal = false }
        row.basalKcal = 90
        fake.changes.workouts = [row]
        await s.health.sync()
        #expect(try all(HealthWorkout.self, s).map(\.totals.totalKcal) == [390])
        await s.health.sync()
        // Connected and first sync after the update: everything. Then only what is new.
        #expect(fake.anchors == [nil, nil, Data([1])])
    }

    @Test func theCountdownFollowsTheWorkout() throws {
        let s = try services()
        #expect(s.restActivity.countdown() == nil)
        let workout = s.workouts.start(try day("A", [("leg-press", 2)], order: 0, s))
        let set = workout.orderedItems[0].orderedSets[0]
        (set.weightKg, set.reps) = (120, 12)
        #expect(s.restActivity.countdown()?.interval == nil)
        s.workouts.toggle(set)
        let state = try #require(s.restActivity.countdown())
        #expect(state.isResting(now: .now) && state.detail.hasPrefix("Seria 2 z 2"))
        s.workouts.stopRest()
        #expect(s.restActivity.countdown()?.interval == nil)
        s.workouts.discardActive()
        #expect(s.restActivity.countdown() == nil)
    }

    /// The real ActivityKit of the simulator, not only our own state.
    @Test func iOSShowsAndRemovesTheCountdown() async throws {
        typealias Shown = Activity<RestAttributes>
        func wait(_ isDone: () -> Bool) async throws { for _ in 0..<50 where !isDone() { try await Task.sleep(for: .milliseconds(100)) } }
        #expect(ActivityAuthorizationInfo().areActivitiesEnabled)
        let s = try services()
        s.restActivity.start()
        let workout = s.workouts.start(try day("A", [("leg-press", 2)], order: 0, s)), set = workout.orderedItems[0].orderedSets[0]
        (set.weightKg, set.reps) = (120, 12)
        s.workouts.toggle(set)
        try await wait { !Shown.activities.isEmpty }
        if Shown.activities.isEmpty, let state = s.restActivity.countdown() {
            // Says why iOS refused.
            do { _ = try Shown.request(attributes: RestAttributes(workout: "Test"), content: ActivityContent(state: state, staleDate: nil)) } catch { Issue.record(error) }
        }
        #expect(Shown.activities.count == 1 && Shown.activities.first?.content.state.isResting(now: .now) == true)
        s.workouts.discardActive()
        try await wait { Shown.activities.allSatisfy { $0.activityState == .ended || $0.activityState == .dismissed } }
        #expect(Shown.activities.allSatisfy { $0.activityState == .ended || $0.activityState == .dismissed })
    }
}
