import Foundation
import Observation
import SwiftUI
import ForgeCore

enum AppTheme: String, Codable, CaseIterable, Identifiable {
    case dark, light, system
    var id: String { rawValue }
    var title: String {
        switch self {
        case .dark: "Ciemny"
        case .light: "Jasny"
        case .system: "Systemowy"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .dark: .dark
        case .light: .light
        case .system: nil
        }
    }
}

enum DashboardCard: String, Codable, CaseIterable, Identifiable {
    case muscles, weight, nutrition, supplements, lastWorkout, records, waist
    var id: String { rawValue }
    var title: String {
        switch self {
        case .muscles: "Tydzień treningowy"
        case .weight: "Masa ciała"
        case .nutrition: "Kalorie i białko"
        case .supplements: "Suplementy"
        case .lastWorkout: "Ostatni trening"
        case .records: "Rekordy"
        case .waist: "Talia"
        }
    }
    var icon: String {
        switch self {
        case .muscles: "figure.strengthtraining.traditional"
        case .weight: "scalemass"
        case .nutrition: "fork.knife"
        case .supplements: "pills"
        case .lastWorkout: "dumbbell"
        case .records: "trophy"
        case .waist: "ruler"
        }
    }
}

/// Preferences, kept as one JSON value in UserDefaults. Personal data lives in SwiftData instead.
@MainActor @Observable
final class AppSettings {
    struct Values: Codable, Equatable {
        var weightUnit: WeightUnit = .kg
        var lengthUnit: LengthUnit = .cm
        var theme: AppTheme = .dark
        var didOnboard = false
        var cards: [DashboardCard] = DashboardCard.allCases
        var weighting = MuscleWeighting()
        var primaryIntensity = 1.0
        var secondaryIntensity = 0.45
        /// Weekly effective sets at which a muscle is fully lit on the weekly map.
        var weeklySetTarget = 10.0
        var defaultRest = 90
        var autoRest = true
        var restAlerts = true
        var mealNames = ["Śniadanie", "Drugie śniadanie", "Obiad", "Kolacja", "Przekąski"]
    }

    private(set) var values: Values
    private let defaults: UserDefaults
    private static let key = "forge.settings"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        values = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Values.self, from: $0) } ?? Values()
    }

    func update(_ change: (inout Values) -> Void) {
        change(&values)
        if let data = try? JSONEncoder().encode(values) { defaults.set(data, forKey: Self.key) }
    }

    func binding<T>(_ path: WritableKeyPath<Values, T>) -> Binding<T> {
        Binding(get: { self.values[keyPath: path] }, set: { new in self.update { $0[keyPath: path] = new } })
    }

    var highlighter: MuscleHighlighter {
        MuscleHighlighter(primaryIntensity: values.primaryIntensity, secondaryIntensity: values.secondaryIntensity)
    }

    // MARK: Formatting

    func weight(_ kg: Double, decimals: Int = 1) -> String {
        "\(NumberText.short(values.weightUnit.fromKg(kg), decimals: decimals)) \(values.weightUnit.rawValue)"
    }
    func volume(_ kg: Double) -> String {
        "\(values.weightUnit.fromKg(kg).formatted(.number.precision(.fractionLength(0)))) \(values.weightUnit.rawValue)"
    }
    func length(_ cm: Double) -> String { "\(NumberText.short(values.lengthUnit.fromCm(cm))) \(values.lengthUnit.rawValue)" }

    func display(_ value: Double, for kind: MeasurementKind) -> Double {
        kind == .weight ? values.weightUnit.fromKg(value) : values.lengthUnit.fromCm(value)
    }
    func stored(_ value: Double, for kind: MeasurementKind) -> Double {
        kind == .weight ? values.weightUnit.toKg(value) : values.lengthUnit.toCm(value)
    }
    func unit(for kind: MeasurementKind) -> String { kind == .weight ? values.weightUnit.rawValue : values.lengthUnit.rawValue }

    func text(_ value: Double, metric: StrengthMetric) -> String {
        switch metric.unit {
        case .weight: metric == .sessionVolume ? volume(value) : weight(value)
        case .reps: "\(Int(value)) powt."
        case .seconds: NumberText.duration(Int(value))
        }
    }
    func display(_ value: Double, metric: StrengthMetric) -> Double {
        metric.unit == .weight ? values.weightUnit.fromKg(value) : value
    }

    /// "60 kg × 12", "+10 kg × 5", "−30 kg × 8", "12 powt.", "1:00"
    func describe(_ set: SetRecord, kind: ExerciseKind) -> String {
        switch kind {
        case .weighted: "\(weight(set.weightKg, decimals: 2)) × \(set.reps)"
        case .bodyweight: set.weightKg > 0 ? "+\(weight(set.weightKg, decimals: 2)) × \(set.reps)" : "\(set.reps) powt."
        case .assisted: "−\(weight(set.weightKg, decimals: 2)) × \(set.reps)"
        case .timed: NumberText.duration(set.seconds)
        }
    }
}
