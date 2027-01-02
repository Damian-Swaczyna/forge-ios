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
    case cardio, muscles, activity, weight, nutrition, supplements, lastWorkout, records, waist
    var id: String { rawValue }
    var title: String {
        switch self {
        case .cardio: "Cardio"
        case .muscles: "Tydzień treningowy"
        case .activity: "Aktywność"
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
        case .cardio: "heart"
        case .muscles: "figure.strengthtraining.traditional"
        case .activity: "figure.walk"
        case .weight: "scalemass"
        case .nutrition: "fork.knife"
        case .supplements: "pills"
        case .lastWorkout: "dumbbell"
        case .records: "trophy"
        case .waist: "ruler"
        }
    }
}

/// Who measures heart rate and calories during a workout. The watch runs one recording at a time.
enum WorkoutRecording: String, Codable, CaseIterable, Identifiable {
    case appleWorkout, forge
    var id: String { rawValue }
    var title: String { self == .appleWorkout ? "Apple Trening" : "FORGE na zegarku" }
}

/// How much light there is around things that happen.
enum EffectsLevel: String, CaseIterable, Identifiable {
    case off, gentle, full
    var id: String { rawValue }
    var title: String {
        switch self {
        case .off: "Wyłączone"
        case .gentle: "Delikatne"
        case .full: "Pełne"
        }
    }
    var detail: String {
        switch self {
        case .off: "Tylko zmiana koloru i stanu, bez ruchu."
        case .gentle: "Krótkie światło, bez iskier i cząsteczek."
        case .full: "Światło, iskry i świetlne ramki."
        }
    }
}

extension AppSettings.Values {
    var effectsLevel: EffectsLevel {
        get { !lightEffects ? .off : gentleEffects ? .gentle : .full }
        set { (lightEffects, gentleEffects) = (newValue != .off, newValue == .gentle) }
    }
}

/// What FORGE knows about the last backup after it left the app.
enum BackupCheck: String, Codable {
    /// The saved file was read back and is the same as the one that was opened and checked after encryption.
    case verified
    /// It was saved, but the place didn't let FORGE read it back.
    case unchecked
    /// It went through the share sheet. iOS doesn't tell where to.
    case shared
    var text: String {
        switch self {
        case .verified: "sprawdzona"
        case .unchecked: "nie udało się sprawdzić"
        case .shared: "udostępniona, bez sprawdzenia"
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
        /// Light around sets, records, the rest countdown and charts.
        var lightEffects = true
        /// Only short light, without sparks and particles.
        var gentleEffects = false
        /// Cards grow into the screen that they open.
        var growsCards = true
        /// The figure on the page of an exercise starts to move by itself.
        var playsExercises = true
        var touches = true
        /// Light goes over the figure once a workout is saved.
        var scansMuscles = true
        /// The bigger light of a record or a goal. The result itself is always shown.
        var celebrates = true
        var didOnboard = false
        var cards: [DashboardCard] = DashboardCard.allCases
        var weighting = MuscleWeighting()
        var primaryIntensity = 1.0
        var secondaryIntensity = 0.45
        /// Weekly effective sets at which a muscle is fully lit on the weekly map.
        var weeklySetTarget = 10.0
        /// Minutes of cardio a week that fill the heart.
        var weeklyCardioMinutes = 90
        /// The stopwatch of a cardio set. It belongs to this phone and never goes into a backup.
        var cardioTimer: CardioTimer?
        var defaultRest = 90
        var autoRest = true
        var restAlerts = true
        var mealNames = ["Śniadanie", "Drugie śniadanie", "Obiad", "Kolacja", "Przekąski"]
        var healthConnected = false
        /// The Shortcuts app brings the numbers of Apple Health.
        var healthFromShortcut = false
        /// Belongs to one run of the shortcut.
        var healthShortcutCode: HealthShortcutCode?
        /// Reading sleep was added later, so people who connected earlier have to be asked once more.
        var healthAskedForSleep = false
        var healthLastSync: Date?
        /// Where the last Apple Health workout import ended.
        var healthAnchor: Data?
        /// False until all imported workouts were read with their resting calories.
        var healthHasBasal = false
        /// When an encrypted backup was last saved.
        var lastBackup: Date?
        var lastBackupCheck: BackupCheck?
        var remindsOfBackup = true
        var backupFrequency = BackupFrequency.weekly
        var backupSnoozedUntil: Date?
        /// Keeps the screen on while the workout is open.
        var keepsScreenOn = true
        /// Rest chosen for an exercise, by its slug.
        var restByExercise: [String: Int] = [:]
        /// Steps of the weight in kilograms, set for an exercise on one machine. The keys come from `WeightSteps`.
        var weightSteps: [String: Double] = [:]
        /// Weights to reach in kilograms, with the same keys as `weightSteps`.
        var liftGoals: [String: Double] = [:]
        /// Asks for Face ID, Touch ID or the passcode of the phone.
        var locksApp = false
        /// Seconds away from FORGE after which it asks again.
        var lockDelay = 0
        /// Hides the screen in the app switcher.
        var coversApp = true
        var recording = WorkoutRecording.appleWorkout
        /// Apple Health recordings that the user linked or separated by hand, by their id from Apple Health.
        var healthChoices: [String: HealthMatcher.Choice] = [:]
        /// The user's taste. `favorites` stays empty here, because the exercises themselves know.
        var agent = AgentPreferences()
        /// What was shown, accepted and rejected.
        var decisions: [InsightDecision] = []
        /// Puts the cards for this kind of day first on the start screen.
        var arrangesHome = true
        /// The gyms the user trains in. Without one, every exercise is offered.
        var gyms: [GymProfile] = []
        var gymID: UUID?
        /// The bar in kilograms, set for an exercise by its slug.
        var barByExercise: [String: Double] = [:]
        /// Weeks of friends, from the files they sent.
        var crew: [CrewWeek] = []
        /// A random number that stands for this user in those files.
        var crewID: UUID?
        var crewName = ""
        /// Food that is added with one tap.
        var foodSets: [FoodSet] = []
        /// When the running or the last lighter week started.
        var lighterWeek: Date?
        /// "Nie teraz" keeps the offer away until then.
        var lighterWeekSnoozed: Date?
        /// Weekly sets wanted for single muscles, by their raw value. The others use `weeklySetTarget`.
        var muscleGoals: [String: Double] = [:]
        /// The time last chosen for a shorter workout.
        var shortMinutes = 45
        /// How single workouts differed from their plan, by the id of the workout.
        var adjustments: [String: WorkoutAdjustment] = [:]
    }

    private(set) var values: Values
    private let defaults: UserDefaults
    private static let key = "forge.settings"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        values = defaults.data(forKey: Self.key).flatMap(Self.decode) ?? Values()
    }

    /// Settings saved by an older version lack the newer keys. Those get their defaults, the rest is kept.
    private static func decode(_ data: Data) -> Values? {
        guard let stored = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let encoded = try? JSONEncoder().encode(Values()),
              let defaults = try? JSONSerialization.jsonObject(with: encoded) as? [String: Any],
              let merged = try? JSONSerialization.data(withJSONObject: defaults.merging(stored) { $1 }),
              var values = try? JSONDecoder().decode(Values.self, from: merged) else { return nil }
        // The activity card arrived together with Apple Health.
        if stored["healthConnected"] == nil, !values.cards.contains(.activity) { values.cards.insert(.activity, at: min(1, values.cards.count)) }
        // So did the heart, together with its goal in 0.7.2.
        if stored["weeklyCardioMinutes"] == nil, !values.cards.contains(.cardio) { values.cards.insert(.cardio, at: 0) }
        return values
    }

    func update(_ change: (inout Values) -> Void) {
        change(&values)
        if let data = try? JSONEncoder().encode(values) { defaults.set(data, forKey: Self.key) }
    }

    /// Preferences for a backup, without what belongs to this phone only.
    func backupData() -> Data? {
        var copy = values
        copy.healthConnected = false
        copy.healthFromShortcut = false
        copy.healthShortcutCode = nil
        copy.healthAskedForSleep = false
        copy.healthLastSync = nil
        copy.healthAnchor = nil
        copy.healthHasBasal = false
        copy.lastBackup = nil
        copy.lastBackupCheck = nil
        (copy.locksApp, copy.lockDelay, copy.coversApp) = (false, 0, true)
        copy.backupSnoozedUntil = nil
        copy.cardioTimer = nil
        copy.lighterWeekSnoozed = nil
        copy.decisions.removeAll(where: \.dependsOnAppleHealth)
        return try? JSONEncoder().encode(copy)
    }

    /// Takes over the preferences of a backup. The link to Apple Health stays as it is on this phone.
    func restore(_ data: Data) {
        guard let new = Self.decode(data) else { return }
        update {
            let old = $0
            $0 = new
            $0.didOnboard = true
            $0.healthConnected = old.healthConnected
            $0.healthFromShortcut = old.healthFromShortcut
            $0.healthShortcutCode = old.healthShortcutCode
            $0.healthAskedForSleep = old.healthAskedForSleep
            $0.healthLastSync = old.healthLastSync
            $0.healthAnchor = old.healthAnchor
            $0.healthHasBasal = old.healthHasBasal
            $0.lastBackup = old.lastBackup
            $0.lastBackupCheck = old.lastBackupCheck
            ($0.locksApp, $0.lockDelay, $0.coversApp) = (old.locksApp, old.lockDelay, old.coversApp)
            $0.backupSnoozedUntil = old.backupSnoozedUntil
            $0.cardioTimer = old.cardioTimer
            // What was decided on this phone wins.
            $0.weightSteps.merge(old.weightSteps) { $1 }
            $0.liftGoals.merge(old.liftGoals) { $1 }
            $0.healthChoices.merge(old.healthChoices) { $1 }
            $0.barByExercise.merge(old.barByExercise) { $1 }
            let ownGyms = Set(old.gyms.map(\.id))
            $0.gyms = old.gyms + $0.gyms.filter { !ownGyms.contains($0.id) }
            $0.gymID = old.gymID ?? $0.gymID
            for week in old.crew { _ = Crew.add(week, to: &$0.crew) }
            $0.crewID = old.crewID ?? $0.crewID
            if !old.crewName.isEmpty { $0.crewName = old.crewName }
            for set in old.foodSets { FoodSet.add(set, to: &$0.foodSets) }
            $0.lighterWeek = old.lighterWeek ?? $0.lighterWeek
            $0.lighterWeekSnoozed = old.lighterWeekSnoozed
            $0.muscleGoals.merge(old.muscleGoals) { $1 }
            $0.adjustments.merge(old.adjustments) { $1 }
            let known = Set($0.decisions.map(\.id))
            $0.decisions += old.decisions.filter { !known.contains($0.id) }
        }
    }

    func binding<T>(_ path: WritableKeyPath<Values, T>) -> Binding<T> {
        Binding(get: { self.values[keyPath: path] }, set: { new in self.update { $0[keyPath: path] = new } })
    }

    var highlighter: MuscleHighlighter {
        MuscleHighlighter(primaryIntensity: values.primaryIntensity, secondaryIntensity: values.secondaryIntensity)
    }

    var muscleGoals: MuscleGoals { MuscleGoals(usual: values.weeklySetTarget, own: values.muscleGoals) }
    /// The same number as for all muscles needs no entry of its own.
    func setGoal(_ sets: Double?, for muscle: MuscleGroup) {
        update { $0.muscleGoals[muscle.rawValue] = sets == $0.weeklySetTarget ? nil : sets }
    }

    func isLighterWeek(now: Date = .now) -> Bool { LighterWeek.isActive(start: values.lighterWeek, now: now) }

    // MARK: Gym

    /// Where the user trains now. Nil means no limits.
    var gym: GymProfile? { values.gymID.flatMap { id in values.gyms.first { $0.id == id } } }
    /// Changes the gym in use. The first change makes one.
    func updateGym(_ change: (inout GymProfile) -> Void) {
        update { values in
            let index = values.gyms.firstIndex { $0.id == values.gymID }
            var gym = index.map { values.gyms[$0] } ?? GymProfile(name: "Moja siłownia", platesKg: Self.standardPlates(values.weightUnit))
            change(&gym)
            if let index { values.gyms[index] = gym } else { values.gyms.append(gym) }
            values.gymID = gym.id
        }
    }
    static func standardPlates(_ unit: WeightUnit) -> [Double] { unit == .kg ? Plates.standardKg : Plates.standardLb.map(unit.toKg) }
    var platesKg: [Double] { gym?.platesKg ?? Self.standardPlates(values.weightUnit) }
    func barKg(for slug: String) -> Double { values.barByExercise[slug] ?? values.weightUnit.toKg(values.weightUnit == .kg ? Plates.barsKg[0] : Plates.barsLb[0]) }

    // MARK: Formatting

    func weight(_ kg: Double, decimals: Int = 1) -> String {
        "\(NumberText.short(values.weightUnit.fromKg(kg), decimals: decimals)) \(values.weightUnit.rawValue)"
    }
    func volume(_ kg: Double) -> String {
        "\(values.weightUnit.fromKg(kg).formatted(.number.precision(.fractionLength(0)))) \(values.weightUnit.rawValue)"
    }
    func length(_ cm: Double) -> String { "\(NumberText.short(values.lengthUnit.fromCm(cm))) \(values.lengthUnit.rawValue)" }

    func distance(_ meters: Double) -> String {
        "\(NumberText.short(displayDistance(meters), decimals: 2)) \(distanceUnit)"
    }
    func displayDistance(_ meters: Double) -> Double { meters / (values.lengthUnit == .cm ? 1000 : 1609.344) }
    func storedDistance(_ value: Double) -> Double { value * (values.lengthUnit == .cm ? 1000 : 1609.344) }
    var distanceUnit: String { values.lengthUnit == .cm ? "km" : "mi" }

    func display(_ value: Double, for kind: MeasurementKind) -> Double {
        switch kind {
        case .weight: values.weightUnit.fromKg(value)
        case .bodyFat: value
        default: values.lengthUnit.fromCm(value)
        }
    }
    func stored(_ value: Double, for kind: MeasurementKind) -> Double {
        switch kind {
        case .weight: values.weightUnit.toKg(value)
        case .bodyFat: value
        default: values.lengthUnit.toCm(value)
        }
    }
    func unit(for kind: MeasurementKind) -> String {
        switch kind {
        case .weight: values.weightUnit.rawValue
        case .bodyFat: "%"
        default: values.lengthUnit.rawValue
        }
    }

    func text(_ value: Double, metric: StrengthMetric) -> String {
        switch metric.unit {
        case .weight: metric == .sessionVolume ? volume(value) : weight(value)
        case .reps: "\(Int(value)) powt."
        case .seconds: NumberText.duration(Int(value))
        case .distance: distance(value)
        }
    }
    func display(_ value: Double, metric: StrengthMetric) -> Double {
        switch metric.unit {
        case .weight: values.weightUnit.fromKg(value)
        case .distance: displayDistance(value)
        case .reps, .seconds: value
        }
    }
    /// The other way round: a value from a chart as text.
    func text(displayed value: Double, metric: StrengthMetric) -> String {
        switch metric.unit {
        case .weight: text(values.weightUnit.toKg(value), metric: metric)
        case .distance: text(storedDistance(value), metric: metric)
        case .reps, .seconds: text(value, metric: metric)
        }
    }

    func describe(_ step: NextStep) -> String {
        describe(SetRecord(weightKg: step.weightKg, reps: step.reps, seconds: step.seconds), kind: step.kind)
    }

    /// The same for a set that is still to be done: without repetitions only the weight, and nothing when neither is known.
    func describe(planned set: SetRecord, kind: ExerciseKind) -> String? {
        guard kind.usesReps, set.reps == 0 else { return describe(set, kind: kind) }
        guard set.weightKg > 0 else { return nil }
        return (kind == .weighted ? "" : kind == .assisted ? "−" : "+") + weight(set.weightKg, decimals: 2)
    }

    /// "60 kg × 12", "+10 kg × 5", "−30 kg × 8", "12 powt.", "1:00", "20:00 · 3,5 km"
    func describe(_ set: SetRecord, kind: ExerciseKind) -> String {
        switch kind {
        case .weighted: "\(weight(set.weightKg, decimals: 2)) × \(set.reps)"
        case .bodyweight: set.weightKg > 0 ? "+\(weight(set.weightKg, decimals: 2)) × \(set.reps)" : "\(set.reps) powt."
        case .assisted: "−\(weight(set.weightKg, decimals: 2)) × \(set.reps)"
        case .timed: NumberText.duration(set.seconds)
        case .cardio: [NumberText.duration(set.seconds), (set.distanceMeters ?? 0) > 0 ? distance(set.distanceMeters ?? 0) : ""].filter { !$0.isEmpty }.joined(separator: " · ")
        }
    }
}
