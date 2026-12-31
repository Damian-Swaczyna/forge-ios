import Foundation
import SwiftData
import Testing
import ForgeCore
@testable import Forge

/// Swapping, warming up and goals must never lose or invent a result.
@MainActor
@Suite(.serialized)
final class EasierWorkoutTests {
    private var kept: [AppServices] = []
    private func services() throws -> AppServices {
        let s = try AppServices(container: Database.container(inMemory: true), settings: AppSettings(defaults: #require(UserDefaults(suiteName: "forge.easier.\(UUID().uuidString)"))), health: FakeHealth())
        kept.append(s)
        return s
    }
    private func exercise(_ slug: String, _ s: AppServices) throws -> Exercise {
        try #require(try s.container.mainContext.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.slug == slug })).first)
    }
    private func count<T: PersistentModel>(_ type: T.Type, _ s: AppServices) throws -> Int { try s.container.mainContext.fetchCount(FetchDescriptor<T>()) }

    @Test func aSuggestedWarmUpGoesWithTheTakenMachine() throws {
        let s = try services(), store = s.workouts, workout = store.start()
        store.add([try exercise("machine-chest-press", s)], to: workout)
        let old = workout.orderedItems[0]
        for set in old.orderedSets { set.weightKg = 60 }
        store.addWarmUp(to: old)
        #expect(old.orderedSets.filter(\.isWarmup).count == 2)
        let new = try #require(store.swap(old, for: try exercise("seated-cable-row", s)))
        #expect(workout.orderedItems.map(\.exerciseSlug) == ["seated-cable-row"])

        // One that was changed by hand stays, and so does one that was done.
        for set in new.orderedSets { set.weightKg = 60 }
        store.addWarmUp(to: new)
        let warm = new.orderedSets.filter(\.isWarmup)
        warm[0].reps = 12
        #expect(store.toggle(warm[1]))
        #expect(store.swap(new, for: try exercise("lat-pulldown", s)) != nil)
        #expect(workout.orderedItems.map(\.exerciseSlug) == ["seated-cable-row", "lat-pulldown"] && new.orderedSets.map(\.reps) == [12, 5])
    }

    @Test func anUntouchedExerciseIsReplacedAtItsPlace() throws {
        let s = try services(), store = s.workouts, workout = store.start()
        let slugs = ["machine-chest-press", "seated-cable-row", "leg-press"]
        store.add(try slugs.map { try exercise($0, s) }, to: workout)
        let new = try #require(store.swap(workout.orderedItems[1], for: try exercise("lat-pulldown", s)))
        #expect(workout.orderedItems.map(\.exerciseSlug) == ["machine-chest-press", "lat-pulldown", "leg-press"] && workout.orderedItems.map(\.order) == [0, 1, 2])
        #expect(new.orderedSets.count == 3)
        #expect(try count(WorkoutExercise.self, s) == 3)
        #expect(try count(WorkoutSet.self, s) == 9)
        let same = try exercise("lat-pulldown", s)
        #expect(store.swap(new, for: same) == nil, "Not for itself")
    }

    @Test func whatHasAResultStays() throws {
        let s = try services(), store = s.workouts, workout = store.start()
        store.add([try exercise("machine-chest-press", s), try exercise("leg-press", s)], to: workout)
        let old = workout.orderedItems[0], sets = old.orderedSets
        (sets[0].weightKg, sets[0].reps, sets[1].reps) = (60, 10, 8)
        #expect(store.toggle(sets[0]), "Ticked, and the second one only typed in")
        let new = try #require(store.swap(old, for: try exercise("seated-cable-row", s)))
        #expect(workout.orderedItems.map(\.exerciseSlug) == ["machine-chest-press", "seated-cable-row", "leg-press"])
        #expect(old.orderedSets.map(\.reps) == [10, 8] && old.orderedSets.map(\.order) == [0, 1] && new.orderedSets.count == 1)
        #expect(try count(WorkoutSet.self, s) == 6)
        store.finish()
        #expect(store.sessions.first?.exercises.map(\.exerciseID) == ["machine-chest-press"])
    }

    @Test func aRunningStopwatchKeepsItsTime() throws {
        let s = try services(), store = s.workouts, set = try #require(store.startCardio(try exercise("treadmill-run", s)))
        s.settings.update { $0.cardioTimer = CardioTimer(setID: set.id, goalSeconds: 1200, collected: 300, now: .now) }
        let item = try #require(set.item), bike = try exercise("stationary-bike", s)
        #expect(store.swap(item, for: bike) != nil)
        #expect(set.seconds >= 300 && store.active?.orderedItems.map(\.exerciseSlug) == ["treadmill-run", "stationary-bike"])
    }

    @Test func warmUpGoesFirstAndOnlyOnce() throws {
        let s = try services(), store = s.workouts, workout = store.start()
        store.add([try exercise("machine-chest-press", s)], to: workout)
        let item = workout.orderedItems[0]
        #expect(store.warmUp(for: item).isEmpty, "The weight isn't known yet")
        for set in item.orderedSets { set.weightKg = 60 }
        store.setWeightStep(5, for: item)
        store.addWarmUp(to: item)
        #expect(item.orderedSets.map(\.weightKg) == [30, 45, 60, 60, 60] && item.orderedSets.map(\.isWarmup) == [true, true, false, false, false] && item.orderedSets.map(\.order) == [0, 1, 2, 3, 4])
        store.addWarmUp(to: item)
        #expect(item.orderedSets.count == 5)
        for set in item.orderedSets { if set.reps == 0 { set.reps = 10 }; store.toggle(set) }
        store.finish()
        let session = try #require(store.sessions.first)
        #expect(StrengthAnalytics.totals(session).sets == 3 && StrengthAnalytics.totals(session).volumeKg == 1800, "A warm-up is no volume")
    }

    @Test func aGoalBelongsToItsMachineAndGoesIntoABackup() throws {
        let s = try services(), store = s.workouts, workout = store.start()
        store.add([try exercise("machine-chest-press", s)], to: workout)
        let item = workout.orderedItems[0], set = item.orderedSets[0]
        store.setVariant("A", for: item)
        (set.weightKg, set.reps) = (60, 10)
        store.toggle(set)
        store.finish()
        store.setLiftGoal(80, for: "machine-chest-press", kind: .weighted)
        #expect(s.settings.values.liftGoals == ["machine-chest-press|A": 80])
        let goal = try #require(store.liftGoal(for: "machine-chest-press", kind: .weighted))
        #expect(goal.missingKg == 20 && goal.expected == nil)
        let other = AppSettings(defaults: try #require(UserDefaults(suiteName: "forge.easier.\(UUID().uuidString)")))
        other.update { $0.liftGoals = ["machine-chest-press|A": 90, "x|": 10] }
        other.restore(try #require(s.settings.backupData()))
        #expect(other.values.liftGoals == ["machine-chest-press|A": 90, "x|": 10], "This phone's own goal wins")
        store.setLiftGoal(nil, for: "machine-chest-press", kind: .weighted)
        #expect(s.settings.values.liftGoals.isEmpty)
    }
}
