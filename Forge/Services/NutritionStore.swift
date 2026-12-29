import Foundation
import SwiftData
import ForgeCore

@MainActor
struct NutritionStore {
    let context: ModelContext

    func meals(on day: Date) -> [Meal] {
        let start = Calendar.current.startOfDay(for: day)
        return (try? context.fetch(FetchDescriptor<Meal>(predicate: #Predicate { $0.day == start }, sortBy: [SortDescriptor(\.order)]))) ?? []
    }

    /// Finds or creates the meal, so that a day never has the same meal twice.
    func meal(named name: String, order: Int, on day: Date) -> Meal {
        if let existing = meals(on: day).first(where: { $0.name == name }) { return existing }
        let meal = Meal(name: name, order: order, day: Calendar.current.startOfDay(for: day))
        context.insert(meal)
        return meal
    }

    func log(_ product: FoodProduct, amount: Double, in meal: Meal) {
        let entry = FoodEntry(name: product.name, amount: amount, unit: product.unit, macros: product.per100.scaled(toAmount: amount))
        context.insert(entry)
        entry.product = product
        entry.meal = meal
        product.useCount += 1
        product.lastUsedAt = .now
        product.lastAmount = amount
        try? context.save()
    }

    func logQuick(name: String, macros: Macros, in meal: Meal) {
        let entry = FoodEntry(name: name, amount: 0, unit: "", macros: macros)
        context.insert(entry)
        entry.meal = meal
        try? context.save()
    }

    /// Changes the amount and rescales what was stored at the time.
    func change(_ entry: FoodEntry, amount: Double) {
        guard entry.amount > 0, amount > 0 else { return }
        entry.set(entry.macros.scaled(toAmount: 100 * amount / entry.amount))
        entry.amount = amount
        try? context.save()
    }

    func delete(_ entry: FoodEntry) {
        let meal = entry.meal
        context.delete(entry)
        if let meal, (meal.entries ?? []).filter({ $0.id != entry.id }).isEmpty { context.delete(meal) }
        try? context.save()
    }
}
