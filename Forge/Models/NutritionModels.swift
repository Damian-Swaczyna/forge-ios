import Foundation
import SwiftData
import ForgeCore

@Model
final class FoodProduct {
    var id: UUID = UUID()
    var name: String = ""
    var brand: String = ""
    var barcode: String?
    var isLiquid: Bool = false
    // Values per 100 g or 100 ml.
    var kcal: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0
    var fiber: Double = 0
    var isFavorite: Bool = false
    var useCount: Int = 0
    var lastAmount: Double = 100
    var lastUsedAt: Date = Date.now
    var sourceRaw: String = "manual"
    @Relationship(deleteRule: .nullify, inverse: \FoodEntry.product) var entries: [FoodEntry]? = []

    init(name: String, per100: Macros, isLiquid: Bool = false) {
        self.name = name
        self.isLiquid = isLiquid
        self.per100 = per100
    }

    var per100: Macros {
        get { Macros(kcal: kcal, protein: protein, carbs: carbs, fat: fat, fiber: fiber) }
        set {
            kcal = newValue.kcal
            protein = newValue.protein
            carbs = newValue.carbs
            fat = newValue.fat
            fiber = newValue.fiber
        }
    }
    var unit: String { isLiquid ? "ml" : "g" }
}

@Model
final class Meal {
    var id: UUID = UUID()
    var name: String = ""
    var order: Int = 0
    /// Start of the day the meal belongs to.
    var day: Date = Date.now
    @Relationship(deleteRule: .cascade, inverse: \FoodEntry.meal) var entries: [FoodEntry]? = []

    init(name: String, order: Int, day: Date) {
        self.name = name
        self.order = order
        self.day = day
    }

    var orderedEntries: [FoodEntry] { (entries ?? []).sorted { $0.loggedAt < $1.loggedAt } }
    var total: Macros { (entries ?? []).map(\.macros).reduce(Macros(), +) }
}

/// What was eaten. Nutrition is copied, so later edits of a product don't rewrite history.
@Model
final class FoodEntry {
    var id: UUID = UUID()
    var meal: Meal?
    var product: FoodProduct?
    var name: String = ""
    var amount: Double = 0
    var unit: String = "g"
    var kcal: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0
    var fiber: Double = 0
    var loggedAt: Date = Date.now

    init(name: String, amount: Double, unit: String, macros: Macros) {
        self.name = name
        self.amount = amount
        self.unit = unit
        set(macros)
    }

    func set(_ macros: Macros) {
        kcal = macros.kcal
        protein = macros.protein
        carbs = macros.carbs
        fat = macros.fat
        fiber = macros.fiber
    }
    var macros: Macros { Macros(kcal: kcal, protein: protein, carbs: carbs, fat: fat, fiber: fiber) }
}
