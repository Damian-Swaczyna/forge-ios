import Foundation
import SwiftData
import ForgeCore

/// Daily values read from Apple Health. The raw value is stored in `HealthMetric.typeRaw`.
enum HealthMetricKind: String, CaseIterable, Identifiable, Sendable {
    case steps, activeEnergy, distance, cycling, restingHeartRate, basalEnergy
    var id: String { rawValue }
    var title: String {
        switch self {
        case .steps: "Kroki"
        case .activeEnergy: "Kalorie aktywne"
        case .distance: "Marsz i bieg"
        case .cycling: "Rower"
        case .restingHeartRate: "Tętno spoczynkowe"
        case .basalEnergy: "Kalorie spoczynkowe"
        }
    }
    /// Unit of the stored value.
    var unit: String {
        switch self {
        case .steps: "kroków"
        case .activeEnergy, .basalEnergy: "kcal"
        case .distance, .cycling: "m"
        case .restingHeartRate: "ud./min"
        }
    }
}

/// A workout read from Apple Health. It never holds sets: Apple Health doesn't have them.
/// `sessionID` and `isDuplicate` are recalculated by `HealthSync.reconcile()`.
@Model
final class HealthWorkout {
    var healthUUID: String = ""
    var activityRaw: String = HealthActivity.other.rawValue
    var sourceName: String = ""
    var isFromWatch: Bool = false
    var startedAt: Date = Date.now
    var endedAt: Date = Date.now
    var activeKcal: Double?
    /// What the body would have used anyway in that time. Nil when Apple Health doesn't say.
    var basalKcal: Double?
    var distanceMeters: Double?
    var averageHeartRate: Double?
    var maxHeartRate: Double?
    /// The FORGE workout recorded at the same time.
    var sessionID: UUID?
    /// Repeats another workout, for example one run saved by two apps.
    var isDuplicate: Bool = false

    init(healthUUID: String) { self.healthUUID = healthUUID }

    var activity: HealthActivity { HealthActivity(rawValue: activityRaw) ?? .other }
    var duration: TimeInterval { endedAt.timeIntervalSince(startedAt) }
    var totals: HealthTotals { HealthTotals([.init(duration: duration, activeKcal: activeKcal, basalKcal: basalKcal, averageHeartRate: averageHeartRate, maxHeartRate: maxHeartRate)]) }
    var source: WorkoutSource { isFromWatch ? .appleWatch : .appleHealth }
    var sourceText: String { isFromWatch ? "Apple Watch" : sourceName.isEmpty ? "Apple Zdrowie" : "Apple Zdrowie: \(sourceName)" }
}
