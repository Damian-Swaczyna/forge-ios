import Foundation

public enum FitnessGoal: String, Codable, CaseIterable, Sendable, Identifiable {
    case muscleGain, fatLoss, recomposition, maintenance
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .muscleGain: "Budowa mięśni"
        case .fatLoss: "Redukcja"
        case .recomposition: "Rekompozycja"
        case .maintenance: "Utrzymanie"
        }
    }
    var energyFactor: Double {
        switch self {
        case .muscleGain: 1.10
        case .fatLoss: 0.82
        case .recomposition: 0.95
        case .maintenance: 1
        }
    }
    var proteinPerKg: Double {
        switch self {
        case .muscleGain: 1.8
        case .fatLoss, .recomposition: 2.0
        case .maintenance: 1.6
        }
    }
}

public enum ActivityLevel: String, Codable, CaseIterable, Sendable, Identifiable {
    case sedentary, light, moderate, high, veryHigh
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .sedentary: "Głównie siedzący"
        case .light: "Lekko aktywny"
        case .moderate: "Aktywny"
        case .high: "Bardzo aktywny"
        case .veryHigh: "Praca fizyczna"
        }
    }
    public var multiplier: Double {
        switch self {
        case .sedentary: 1.2
        case .light: 1.375
        case .moderate: 1.55
        case .high: 1.725
        case .veryHigh: 1.9
        }
    }
}

public enum BiologicalSex: String, Codable, CaseIterable, Sendable, Identifiable {
    case male, female, unspecified
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .male: "Mężczyzna"
        case .female: "Kobieta"
        case .unspecified: "Nie podaję"
        }
    }
    var offset: Double {
        switch self {
        case .male: 5
        case .female: -161
        case .unspecified: -78
        }
    }
}

public struct Macros: Codable, Hashable, Sendable {
    public var kcal: Double
    public var protein: Double
    public var carbs: Double
    public var fat: Double
    public var fiber: Double

    public init(kcal: Double = 0, protein: Double = 0, carbs: Double = 0, fat: Double = 0, fiber: Double = 0) {
        self.kcal = kcal
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.fiber = fiber
    }

    public static func + (a: Macros, b: Macros) -> Macros {
        Macros(kcal: a.kcal + b.kcal, protein: a.protein + b.protein, carbs: a.carbs + b.carbs, fat: a.fat + b.fat, fiber: a.fiber + b.fiber)
    }

    /// Values are per 100 g or 100 ml.
    public func scaled(toAmount amount: Double) -> Macros {
        let k = max(0, amount) / 100
        return Macros(kcal: kcal * k, protein: protein * k, carbs: carbs * k, fat: fat * k, fiber: fiber * k)
    }

    /// Energy implied by the macros (4/4/9). Used to warn about typing mistakes, not to overwrite labels.
    public var energyFromMacros: Double { protein * 4 + carbs * 4 + fat * 9 }

    /// Labels differ in what they do with fibre: in the EU it is listed next to the carbohydrates and gives 2 kcal/g, elsewhere it is part of them.
    /// Both are right, so only calories outside of that range (plus a margin) look like a typing mistake.
    public var looksInconsistent: Bool {
        guard kcal > 0, energyFromMacros > 0 else { return false }
        let low = energyFromMacros - 4 * min(fiber, carbs), high = energyFromMacros + 2 * fiber
        let margin = max(40, kcal * 0.3)
        return kcal < low - margin || kcal > high + margin
    }
}

public enum NutritionPlanner {
    /// Mifflin–St Jeor resting energy × activity, adjusted for the goal. A starting point, not a prescription.
    public static func suggestedTargets(weightKg: Double, heightCm: Double, age: Int, sex: BiologicalSex,
                                        activity: ActivityLevel, goal: FitnessGoal) -> Macros? {
        guard (30...300).contains(weightKg), (120...230).contains(heightCm), (14...100).contains(age) else { return nil }
        let resting = 10 * weightKg + 6.25 * heightCm - 5 * Double(age) + sex.offset
        let kcal = (max(resting, resting * activity.multiplier * goal.energyFactor) / 10).rounded() * 10
        let protein = (weightKg * goal.proteinPerKg).rounded()
        let fat = (max(weightKg * 0.8, kcal * 0.25 / 9)).rounded()
        let carbs = max(0, ((kcal - protein * 4 - fat * 9) / 4).rounded())
        return Macros(kcal: kcal, protein: protein, carbs: carbs, fat: fat, fiber: (kcal / 1000 * 14).rounded())
    }
}

/// Averages over the days on which something was logged. Empty days are unknown, not zero.
public struct NutritionSummary: Equatable, Sendable {
    public var loggedDays = 0
    public var average = Macros()
    /// Days within 10% of the calorie target.
    public var daysOnCalories = 0
    /// Days with at least 95% of the protein target.
    public var daysOnProtein = 0

    public init(days: [Macros], target: Macros) {
        let logged = days.filter { $0.kcal > 0 }
        guard !logged.isEmpty else { return }
        loggedDays = logged.count
        average = logged.reduce(Macros(), +).scaled(toAmount: 100 / Double(logged.count))
        if target.kcal > 0 { daysOnCalories = logged.count { abs($0.kcal - target.kcal) <= target.kcal * 0.1 } }
        if target.protein > 0 { daysOnProtein = logged.count { $0.protein >= target.protein * 0.95 } }
    }
}

extension Macros {
    /// Share of energy from protein, carbohydrates and fat, adding up to 1. Nil without macros.
    public var energyShares: (protein: Double, carbs: Double, fat: Double)? {
        let total = energyFromMacros
        guard total > 0 else { return nil }
        return (protein * 4 / total, carbs * 4 / total, fat * 9 / total)
    }
}
