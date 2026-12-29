import Foundation
import SwiftData
import ForgeCore

@MainActor
struct NutritionStore {
    let context: ModelContext

    static let webSource = "openFoodFacts"

    func product(barcode: String) -> FoodProduct? {
        (try? context.fetch(FetchDescriptor<FoodProduct>(predicate: #Predicate { $0.barcode == barcode })))?.first
    }

    /// Saves a product from the web. A copy that is already on the phone wins, because the user may have corrected it.
    func save(_ remote: RemoteProduct) -> FoodProduct {
        if let existing = product(barcode: remote.barcode) { return existing }
        let product = FoodProduct(name: remote.name, per100: remote.per100, isLiquid: remote.isLiquid)
        context.insert(product)
        product.brand = remote.brand
        product.barcode = remote.barcode
        product.sourceRaw = Self.webSource
        product.lastAmount = remote.serving ?? 100
        product.unknown = Set(remote.missing)
        context.commit()
        return product
    }

    func delete(_ product: FoodProduct) {
        context.delete(product)
        context.commit()
    }

    func meals(on day: Date) -> [Meal] {
        let key = DayKey.key(for: day)
        return (try? context.fetch(FetchDescriptor<Meal>(predicate: #Predicate { $0.dayKey == key }, sortBy: [SortDescriptor(\.order)]))) ?? []
    }

    /// Finds or creates the meal, so that a day never has the same meal twice.
    func meal(named name: String, order: Int, on day: Date) -> Meal {
        if let existing = meals(on: day).first(where: { $0.name == name }) { return existing }
        let meal = Meal(name: name, order: order, day: Calendar.current.startOfDay(for: day))
        context.insert(meal)
        return meal
    }

    func log(_ product: FoodProduct, amount: Double, in meal: Meal) {
        let entry = FoodEntry(name: product.name, amount: amount, unit: product.unit, macros: product.per100.scaled(toAmount: amount), unknown: product.unknown)
        context.insert(entry)
        entry.product = product
        entry.meal = meal
        product.useCount += 1
        product.lastUsedAt = .now
        product.lastAmount = amount
        context.commit()
    }

    func logQuick(name: String, macros: Macros, unknown: Set<Nutrient> = [], in meal: Meal) {
        let entry = FoodEntry(name: name, amount: 0, unit: "", macros: macros, unknown: unknown)
        context.insert(entry)
        entry.meal = meal
        context.commit()
    }

    /// Changes the amount and rescales what was stored at the time.
    func change(_ entry: FoodEntry, amount: Double) {
        guard entry.amount > 0, amount > 0 else { return }
        entry.set(entry.macros.scaled(toAmount: 100 * amount / entry.amount))
        entry.amount = amount
        context.commit()
    }

    func delete(_ entry: FoodEntry) {
        let meal = entry.meal
        context.delete(entry)
        if let meal, (meal.entries ?? []).filter({ $0.id != entry.id }).isEmpty { context.delete(meal) }
        context.commit()
    }
}
