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
        product.serving = remote.serving ?? 0
        context.commit()
        return product
    }

    /// A deleted product, complete enough to bring it back. Eaten portions keep their own values in any case.
    struct DeletedProduct {
        let name: String
        fileprivate let restore: @MainActor (FoodProduct) -> Void
        fileprivate let entries: [UUID]
    }

    @discardableResult
    func delete(_ product: FoodProduct) -> DeletedProduct {
        let (id, name, brand, barcode, isLiquid, per100, unknown) = (product.id, product.name, product.brand, product.barcode, product.isLiquid, product.per100, product.unknownRaw)
        let (isFavorite, useCount, lastAmount, lastUsedAt, source, serving, servingName) = (product.isFavorite, product.useCount, product.lastAmount, product.lastUsedAt, product.sourceRaw, product.serving, product.servingName)
        let deleted = DeletedProduct(name: name, restore: { new in
            (new.id, new.brand, new.barcode, new.isLiquid, new.unknownRaw) = (id, brand, barcode, isLiquid, unknown)
            new.per100 = per100
            (new.isFavorite, new.useCount, new.lastAmount, new.lastUsedAt, new.sourceRaw) = (isFavorite, useCount, lastAmount, lastUsedAt, source)
            (new.serving, new.servingName) = (serving, servingName)
        }, entries: (product.entries ?? []).map(\.id))
        context.delete(product)
        context.commit()
        return deleted
    }

    func restore(_ deleted: DeletedProduct) {
        let product = FoodProduct(name: deleted.name, per100: Macros())
        context.insert(product)
        deleted.restore(product)
        let ids = deleted.entries
        for entry in (try? context.fetch(FetchDescriptor<FoodEntry>(predicate: #Predicate { ids.contains($0.id) }))) ?? [] { entry.product = product }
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

    /// Corrects an entry that was typed in without a product.
    func change(_ entry: FoodEntry, name: String, macros: Macros, unknown: Set<Nutrient>) {
        entry.name = name
        entry.set(macros)
        entry.unknownRaw = Nutrient.text(unknown)
        context.commit()
    }

    /// Copies food to another day, into meals of the same names. Returns the new entries, for undoing.
    func copy(_ meals: [Meal], to day: Date) -> [UUID] {
        var ids: [UUID] = []
        // Counted first: copying within one day would otherwise go on with its own copies.
        for (meal, entries) in meals.map({ ($0, $0.orderedEntries) }) where !entries.isEmpty {
            let target = self.meal(named: meal.name, order: meal.order, on: day)
            for old in entries {
                let new = FoodEntry(name: old.name, amount: old.amount, unit: old.unit, macros: old.macros)
                new.unknownRaw = old.unknownRaw
                context.insert(new)
                new.product = old.product
                new.meal = target
                // Keeps the order.
                new.loggedAt = Date.now.addingTimeInterval(Double(ids.count) / 1000)
                ids.append(new.id)
            }
        }
        context.commit()
        return ids
    }
    func undoCopy(_ ids: [UUID]) {
        for entry in (try? context.fetch(FetchDescriptor<FoodEntry>(predicate: #Predicate { ids.contains($0.id) }))) ?? [] { delete(entry) }
    }

    func delete(_ entry: FoodEntry) {
        let meal = entry.meal
        context.delete(entry)
        if let meal, (meal.entries ?? []).filter({ $0.id != entry.id }).isEmpty { context.delete(meal) }
        context.commit()
    }
}
