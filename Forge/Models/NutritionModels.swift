import Foundation
import SwiftData
import ForgeCore

/// Rows from before database version 3 can't tell a missing value from 0. Only fibre was often left out there.
let legacyUnknown = "?"
private func knownGaps(_ raw: String, fiber: Double) -> Set<Nutrient> { raw == legacyUnknown ? (fiber == 0 ? [.fiber] : []) : Nutrient.list(raw) }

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
    /// Nutrients the label doesn't give, see `unknown`. They are stored as 0, which isn't the same as containing none.
    var unknownRaw: String = "?"
    /// One serving in g or ml. 0 when unknown.
    var serving: Double = 0
    /// What a serving is called, such as "kromka". Empty means "porcja".
    var servingName: String = ""
    @Relationship(deleteRule: .nullify, inverse: \FoodEntry.product) var entries: [FoodEntry]? = []

    init(name: String, per100: Macros, isLiquid: Bool = false) {
        self.name = name
        self.isLiquid = isLiquid
        unknownRaw = ""
        self.per100 = per100
    }

    var unknown: Set<Nutrient> {
        get { knownGaps(unknownRaw, fiber: fiber) }
        set { unknownRaw = Nutrient.text(newValue) }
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
    var servingTitle: String { servingName.isEmpty ? "porcja" : servingName }
}

@Model
final class Meal {
    var id: UUID = UUID()
    var name: String = ""
    var order: Int = 0
    /// Start of the day in the time zone where the meal was logged. Kept for old backups; `dayKey` decides.
    var day: Date = Date.now
    /// The calendar day, see `DayKey`. It doesn't change when the user travels. 0 until `SeedService` fills it in for old rows.
    var dayKey: Int = 0
    @Relationship(deleteRule: .cascade, inverse: \FoodEntry.meal) var entries: [FoodEntry]? = []

    init(name: String, order: Int, day: Date) {
        self.name = name
        self.order = order
        self.day = day
        dayKey = DayKey.key(for: day)
    }

    /// Start of the meal's day where the phone is now.
    var localDay: Date { DayKey.date(from: dayKey) ?? day }

    var orderedEntries: [FoodEntry] { (entries ?? []).sorted { $0.loggedAt < $1.loggedAt } }
    var total: Macros { (entries ?? []).map(\.macros).reduce(Macros(), +) }
    /// How many entries lack a value. Their total is then too low.
    func gaps(_ nutrient: Nutrient) -> Int { (entries ?? []).count { $0.unknown.contains(nutrient) } }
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
    /// See `FoodProduct.unknownRaw`.
    var unknownRaw: String = "?"

    init(name: String, amount: Double, unit: String, macros: Macros, unknown: Set<Nutrient> = []) {
        unknownRaw = Nutrient.text(unknown)
        self.name = name
        self.amount = amount
        self.unit = unit
        set(macros)
    }

    var unknown: Set<Nutrient> { knownGaps(unknownRaw, fiber: fiber) }
    func set(_ macros: Macros) {
        kcal = macros.kcal
        protein = macros.protein
        carbs = macros.carbs
        fat = macros.fat
        fiber = macros.fiber
    }
    var macros: Macros { Macros(kcal: kcal, protein: protein, carbs: carbs, fat: fat, fiber: fiber) }
}
