import Foundation
import SwiftData
import Testing
import ForgeCore
@testable import Forge

/// The choice of a workout, the lighter week, food sets and the widget with the real database.
@MainActor
@Suite(.serialized)
final class EverydayStoreTests {
    private var kept: [AppServices] = []
    private func services() throws -> AppServices {
        let s = try AppServices(container: Database.container(inMemory: true), settings: AppSettings(defaults: #require(UserDefaults(suiteName: "forge.everyday.\(UUID().uuidString)"))), health: FakeHealth())
        kept.append(s)
        return s
    }
    private func plan(_ s: AppServices) throws -> [PlanDay] {
        let context = s.container.mainContext
        let days = ["A", "B"].enumerated().map { index, name in
            let day = PlanDay(name: name, order: index)
            context.insert(day)
            let item = PlanItem(PlanTarget(exerciseID: index == 0 ? "barbell-bench-press" : "leg-press", name: name, sets: 3), order: 0)
            context.insert(item)
            item.day = day
            return day
        }
        try context.save()
        return days
    }
    private func finish(_ workout: Workout, kg: Double, _ s: AppServices) {
        for set in workout.orderedItems.flatMap(\.orderedSets) {
            (set.weightKg, set.reps) = (kg, 10)
            #expect(s.workouts.toggle(set))
        }
        #expect(s.workouts.finish() != nil)
    }

    @Test func aLighterWeekHalvesTheSetsAndKeepsTheWeight() throws {
        let s = try services(), days = try plan(s)
        finish(s.workouts.start(days[0]), kg: 60, s)
        s.settings.update { $0.lighterWeek = .now }
        let light = s.workouts.start(days[0]), item = try #require(light.orderedItems.first)
        #expect(item.orderedSets.count == 2 && item.orderedSets.allSatisfy { $0.weightKg == 60 })
        #expect(s.workouts.planned[light.id]?.targets.first?.sets == 2, "The result is measured against the lighter plan")
        #expect(s.workouts.nextStep(for: item.exerciseSlug, kind: item.kind, variant: item.variant, before: light)?.weightKg == 60)
        #expect(days[0].orderedItems.first?.target.sets == 3, "The plan itself stays")
        finish(light, kg: 60, s)
        s.settings.update { $0.lighterWeek = .now.addingTimeInterval(-8 * 86_400) }
        #expect(s.workouts.start(days[0]).orderedItems.first?.orderedSets.count == 3)
    }

    @Test func anOfferedWorkoutStartsWithItsExercises() throws {
        let s = try services()
        let choice = WorkoutChoice(source: .gaps, name: "Zaległe mięśnie", targets: [PlanTarget(exerciseID: "leg-press", name: "x"), PlanTarget(exerciseID: "gone", name: "y")], isNext: true)
        let workout = s.workouts.start(choice)
        #expect(workout.name == "Zaległe mięśnie" && workout.orderedItems.map(\.exerciseSlug) == ["leg-press"] && workout.orderedItems[0].orderedSets.count == 3)
        #expect(s.workouts.planned[workout.id] == nil)
    }

    @Test func aFoodSetBringsEverythingAndCanBeUndone() throws {
        let s = try services(), store = NutritionStore(context: s.container.mainContext)
        let product = FoodProduct(name: "Skyr", per100: Macros(kcal: 64, protein: 12))
        s.container.mainContext.insert(product)
        let yesterday = Date.now.addingTimeInterval(-86_400)
        let meal = store.meal(named: "Śniadanie", order: 0, on: yesterday)
        store.log(product, amount: 150, in: meal)
        store.logQuick(name: "Kawa", macros: Macros(kcal: 20), unknown: [.protein], in: meal)
        let set = NutritionStore.set(from: meal, name: "Moje śniadanie")
        // A set lives on without its product.
        store.delete(product)
        let ids = store.log(set, on: .now, order: 0)
        let today = try #require(store.meals(on: .now).first)
        #expect(ids.count == 2 && today.orderedEntries.map(\.name) == ["Skyr", "Kawa"] && today.total == meal.total && today.gaps(.protein) == 1)
        store.undoCopy(ids)
        #expect(store.meals(on: .now).isEmpty && meal.orderedEntries.count == 2)
    }

    @Test func setsTravelWithABackupAndOwnOnesWin() throws {
        let old = try services(), new = try services()
        let item = FoodSet.Item(name: "Skyr", amount: 150, unit: "g", macros: Macros(kcal: 96))
        old.settings.update { $0.foodSets = [FoodSet(name: "Śniadanie", meal: "Śniadanie", items: [item]), FoodSet(name: "Obiad", meal: "Obiad", items: [item])] }
        new.settings.update { $0.foodSets = [FoodSet(name: "Obiad", meal: "Obiad", items: [item, item])] }
        new.settings.restore(try #require(old.settings.backupData()))
        #expect(new.settings.values.foodSets.map(\.name) == ["Śniadanie", "Obiad"] && new.settings.values.foodSets[1].items.count == 2)
    }

    @Test func theWidgetKnowsTheNextDayAndTheWeek() throws {
        let s = try services(), days = try plan(s)
        #expect(WidgetLink.board(workouts: s.workouts, settings: s.settings, snapshot: nil).next == "A")
        finish(s.workouts.start(days[0]), kg: 60, s)
        let board = WidgetLink.board(workouts: s.workouts, settings: s.settings, snapshot: nil)
        #expect(board.next == "B" && board.exercises == ["B"] && board.count(inWeekOf: .now) == 1)
        s.settings.update { $0.locksApp = true }
        #expect(WidgetLink.board(workouts: s.workouts, settings: s.settings, snapshot: nil).exercises.isEmpty)
        #expect(WidgetBoardStore.save(board) && WidgetBoardStore.load() == board, "The simulator has the shared folder")
    }
}
