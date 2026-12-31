import Foundation
import Observation
import SwiftData
import Testing
import ForgeCore
@testable import Forge

/// A screen redraws only when SwiftData says that something it read has changed.
@MainActor
@Suite(.serialized)
final class InstantChangeTests {
    private final class Heard: @unchecked Sendable { var value = false }
    private var kept: [AppServices] = []
    private func services() throws -> AppServices {
        let s = try AppServices(container: Database.container(inMemory: true), settings: AppSettings(defaults: #require(UserDefaults(suiteName: "forge.instant.\(UUID().uuidString)"))), health: FakeHealth())
        kept.append(s)
        return s
    }
    private func exercise(_ slug: String, _ s: AppServices) throws -> Exercise {
        try #require(try s.container.mainContext.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.slug == slug })).first)
    }
    /// Whether a screen that shows `read` hears about the change while it happens.
    private func hears<T>(_ read: () -> T, _ change: () -> Void) -> Bool {
        let heard = Heard()
        withObservationTracking({ _ = read() }, onChange: { heard.value = true })
        change()
        return heard.value
    }

    @Test func anAddedExerciseShowsUpAtOnce() throws {
        let s = try services(), store = s.workouts, workout = store.start()
        let press = try exercise("machine-chest-press", s), row = try exercise("seated-cable-row", s)
        #expect(hears({ workout.orderedItems.map(\.id) }) { store.add([press], to: workout) }, "first exercise")
        #expect(hears({ workout.orderedItems.map(\.id) }) { store.add([row], to: workout) }, "second exercise")
        #expect(workout.orderedItems.map(\.exerciseSlug) == ["machine-chest-press", "seated-cable-row"])
        #expect(workout.orderedItems.allSatisfy { $0.orderedSets.map(\.order) == [0, 1, 2] })
        let item = try #require(workout.orderedItems.first)
        #expect(hears({ item.orderedSets.map(\.id) }) { store.addSet(to: item) }, "a set")
        #expect(item.orderedSets.count == 4)
        #expect(hears({ item.orderedSets.map(\.id) }) { store.deleteWithUndo(item.orderedSets[1]) }, "a deleted set")
        #expect(item.orderedSets.map(\.order) == [0, 1, 2])
        #expect(hears({ item.orderedSets.map(\.id) }) { store.undoDelete() }, "a set that came back")
        #expect(item.orderedSets.map(\.order) == [0, 1, 2, 3])
        #expect(hears({ workout.orderedItems.map(\.id) }) { store.remove(item) }, "a removed exercise")
        #expect(workout.orderedItems.map(\.exerciseSlug) == ["seated-cable-row"])
        #expect(try s.container.mainContext.fetchCount(FetchDescriptor<WorkoutExercise>()) == 1)
        #expect(try s.container.mainContext.fetchCount(FetchDescriptor<WorkoutSet>()) == 3)
    }

    // 0.7.0 set only the other side (`item.workout = workout`). Two earlier tests expected that to be silent, and on the Mac it was heard at once,
    // so it doesn't explain the late exercises seen on a phone. The screen therefore also listens to the store itself.
    @Test func theStoreItselfAnnouncesEveryChange() throws {
        let s = try services(), store = s.workouts, workout = store.start(), press = try exercise("machine-chest-press", s)
        #expect(hears({ store.changes }) { store.add([press], to: workout) }, "an exercise")
        let item = try #require(workout.orderedItems.first)
        #expect(hears({ store.changes }) { store.addSet(to: item) }, "a set")
        #expect(hears({ store.changes }) { store.deleteWithUndo(item.orderedSets[0]) }, "a deleted set")
        #expect(hears({ store.changes }) { store.undoDelete() }, "a set that came back")
        #expect(hears({ store.changes }) { store.remove(item) }, "a removed exercise")
    }

    @Test func foodShowsUpAtOnce() throws {
        let s = try services(), store = NutritionStore(context: s.container.mainContext), meal = store.meal(named: "Obiad", order: 0, on: .now)
        func names() -> [String] { meal.orderedEntries.map(\.name) }
        #expect(hears(names) { store.logQuick(name: "Zupa", macros: Macros(kcal: 200), in: meal) }, "typed in")
        let product = FoodProduct(name: "Ryż", per100: Macros(kcal: 350))
        s.container.mainContext.insert(product)
        #expect(hears(names) { store.log(product, amount: 100, in: meal) }, "a product")
        #expect(Set(names()) == ["Zupa", "Ryż"])
        let soup = try #require(meal.orderedEntries.first { $0.name == "Zupa" })
        var deleted: NutritionStore.DeletedEntry?
        #expect(hears(names) { deleted = store.delete(soup) }, "deleted")
        #expect(names() == ["Ryż"])
        #expect(hears(names) { store.restore(deleted!) }, "came back")
        #expect(hears(names) { _ = store.copy([meal], to: .now) }, "copied")
        #expect(names().count == 4)
    }

    @Test func aTickedSupplementShowsUpAtOnce() throws {
        let s = try services(), store = SupplementStore(context: s.container.mainContext, notifications: s.notifications), creatine = Supplement(name: "Kreatyna", dose: 5, unit: "g")
        s.container.mainContext.insert(creatine)
        #expect(hears({ creatine.log(on: .now) != nil }) { store.toggle(creatine) })
        #expect(creatine.log(on: .now) != nil)
        #expect(hears({ creatine.log(on: .now) != nil }) { store.toggle(creatine) })
        #expect(creatine.log(on: .now) == nil)
    }

    /// Finishing drops what wasn't done, and must not take anything else with it.
    @Test func finishingKeepsExactlyTheTickedSets() throws {
        let s = try services(), store = s.workouts, workout = store.start()
        store.add(try ["machine-chest-press", "seated-cable-row"].map { try exercise($0, s) }, to: workout)
        let sets = workout.orderedItems[0].orderedSets
        (sets[0].reps, sets[1].reps) = (10, 8)
        #expect(store.toggle(sets[0]) && store.toggle(sets[1]))
        store.finish()
        #expect(store.sessions.first?.exercises.map(\.exerciseID) == ["machine-chest-press"] && store.sessions.first?.exercises[0].sets.map(\.reps) == [10, 8])
        #expect(try s.container.mainContext.fetchCount(FetchDescriptor<WorkoutExercise>()) == 1)
        #expect(try s.container.mainContext.fetchCount(FetchDescriptor<WorkoutSet>()) == 2)
    }

    @Test func cardioFromStartToBackup() throws {
        let s = try services(), store = s.workouts, workout = store.start()
        store.add([try exercise("treadmill-run", s)], to: workout)
        let item = try #require(workout.orderedItems.first), set = try #require(item.orderedSets.first)
        #expect(item.kind == .cardio && item.orderedSets.count == 1 && item.restSeconds == 0)
        #expect(!store.toggle(set), "Nothing entered yet")
        (set.seconds, set.distanceMeters) = (1200, 3500)
        store.deleteWithUndo(set)
        #expect(item.orderedSets.isEmpty && store.undoDelete())
        let back = try #require(item.orderedSets.first)
        #expect(back.distanceMeters == 3500 && store.toggle(back) && store.rest == nil)
        store.finish()
        let session = try #require(store.sessions.first), totals = StrengthAnalytics.totals(session)
        #expect(totals.sets == 0 && totals.cardioSeconds == 1200 && totals.cardioMeters == 3500)
        #expect(s.settings.describe(session.exercises[0].sets[0], kind: .cardio) == "20:00 · 3,5 km" || s.settings.describe(session.exercises[0].sets[0], kind: .cardio) == "20:00 · 3.5 km")

        let service = BackupService(context: s.container.mainContext), backup = try JSONDecoder().decode(Backup.self, from: JSONEncoder().encode(service.export()))
        #expect(backup.workouts.first?.items.first?.sets.first?.distance == 3500)
        #expect(String(decoding: try service.csv(locale: Locale(identifier: "en_US")), as: UTF8.self).split(separator: "\n").last?.hasSuffix(",3500.0") == true)

        #expect(store.repeatWorkout(try #require(try s.container.mainContext.fetch(FetchDescriptor<Workout>()).first)).orderedItems.first?.orderedSets.first?.distanceMeters == 3500)
        #expect(s.workouts.active?.orderedItems.count == 1)
    }
}
