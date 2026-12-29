import Foundation
import SwiftData
import ForgeCore

@Model
final class UserProfile {
    var name: String = ""
    var birthDate: Date?
    var heightCm: Double = 0
    var sexRaw: String = BiologicalSex.unspecified.rawValue
    var goalRaw: String = FitnessGoal.muscleGain.rawValue
    var activityRaw: String = ActivityLevel.moderate.rawValue
    var weeklyWorkoutGoal: Int = 3
    var targetKcal: Double = 0
    var targetProtein: Double = 0
    var targetCarbs: Double = 0
    var targetFat: Double = 0
    var targetFiber: Double = 0
    var createdAt: Date = Date.now

    init() {}

    var sex: BiologicalSex {
        get { BiologicalSex(rawValue: sexRaw) ?? .unspecified }
        set { sexRaw = newValue.rawValue }
    }
    var goal: FitnessGoal {
        get { FitnessGoal(rawValue: goalRaw) ?? .maintenance }
        set { goalRaw = newValue.rawValue }
    }
    var activity: ActivityLevel {
        get { ActivityLevel(rawValue: activityRaw) ?? .moderate }
        set { activityRaw = newValue.rawValue }
    }
    var age: Int? { birthDate.flatMap { Calendar.current.dateComponents([.year], from: $0, to: .now).year } }
    var targets: Macros {
        get { Macros(kcal: targetKcal, protein: targetProtein, carbs: targetCarbs, fat: targetFat, fiber: targetFiber) }
        set {
            targetKcal = newValue.kcal
            targetProtein = newValue.protein
            targetCarbs = newValue.carbs
            targetFat = newValue.fat
            targetFiber = newValue.fiber
        }
    }
    func suggestedTargets(weightKg: Double?) -> Macros? {
        guard let weightKg, let age else { return nil }
        return NutritionPlanner.suggestedTargets(weightKg: weightKg, heightCm: heightCm, age: age, sex: sex, activity: activity, goal: goal)
    }
}

enum MeasurementKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case weight, bodyFat, waist, chest, hips, arm, thigh, calf, neck
    var id: String { rawValue }
    var title: String {
        switch self {
        case .weight: "Masa ciała"
        case .bodyFat: "Tkanka tłuszczowa"
        case .waist: "Talia"
        case .chest: "Klatka"
        case .hips: "Biodra"
        case .arm: "Ramię"
        case .thigh: "Udo"
        case .calf: "Łydka"
        case .neck: "Szyja"
        }
    }
    /// Plausible values in kg, percent or cm. Anything else is treated as a typing mistake.
    var validRange: ClosedRange<Double> {
        switch self {
        case .weight: 25...350
        case .bodyFat: 2...70
        case .waist, .chest, .hips: 40...250
        case .arm, .calf, .neck: 15...90
        case .thigh: 25...130
        }
    }
}

@Model
final class BodyMeasurement {
    var id: UUID = UUID()
    var kindRaw: String = MeasurementKind.weight.rawValue
    /// kg for weight, percent for body fat, cm for everything else.
    var value: Double = 0
    var date: Date = Date.now
    var sourceRaw: String = WorkoutSource.forge.rawValue
    var healthUUID: String?

    init(kind: MeasurementKind, value: Double, date: Date = .now) {
        kindRaw = kind.rawValue
        self.value = value
        self.date = date
    }

    var kind: MeasurementKind { MeasurementKind(rawValue: kindRaw) ?? .weight }
    var sample: Sample { Sample(date: date, value: value) }
}

/// Stored on the device only.
@Model
final class ProgressPhoto {
    var id: UUID = UUID()
    var date: Date = Date.now
    var poseRaw: String = "front"
    var note: String = ""
    @Attribute(.externalStorage) var imageData: Data?
    init(date: Date = .now, imageData: Data?) {
        self.date = date
        self.imageData = imageData
    }
}

/// One day of one activity type from Apple Health, see `HealthMetricKind`.
@Model
final class HealthMetric {
    var id: UUID = UUID()
    var typeRaw: String = ""
    var value: Double = 0
    var unit: String = ""
    var startDate: Date = Date.now
    var endDate: Date = Date.now
    var sourceName: String = ""
    var healthUUID: String?
    init(type: String, value: Double, unit: String, start: Date, end: Date) {
        typeRaw = type
        self.value = value
        self.unit = unit
        startDate = start
        endDate = end
    }
}

@Model
final class Supplement {
    var id: UUID = UUID()
    var name: String = ""
    var dose: Double = 0
    var unit: String = "g"
    var remindersOn: Bool = false
    /// Minutes after midnight.
    var reminderMinute: Int = 540
    var isArchived: Bool = false
    var createdAt: Date = Date.now
    @Relationship(deleteRule: .cascade, inverse: \SupplementLog.supplement) var logs: [SupplementLog]? = []

    init(name: String, dose: Double, unit: String) {
        self.name = name
        self.dose = dose
        self.unit = unit
    }

    var doseText: String { "\(NumberText.short(dose, decimals: 2)) \(unit)" }
    func log(on day: Date, calendar: Calendar = .current) -> SupplementLog? {
        (logs ?? []).first { calendar.isDate($0.takenAt, inSameDayAs: day) }
    }
}

@Model
final class SupplementLog {
    var id: UUID = UUID()
    var supplement: Supplement?
    var takenAt: Date = Date.now
    var dose: Double = 0
    init(takenAt: Date, dose: Double) {
        self.takenAt = takenAt
        self.dose = dose
    }
}
