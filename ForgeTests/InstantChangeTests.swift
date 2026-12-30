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
}
