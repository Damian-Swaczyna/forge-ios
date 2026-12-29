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

    public var looksInconsistent: Bool {
        guard kcal > 0, energyFromMacros > 0 else { return false }
        return abs(energyFromMacros - kcal) > max(40, kcal * 0.3)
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
