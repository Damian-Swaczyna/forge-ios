import Foundation
import ForgeCore

struct HealthWorkoutData: Sendable {
    var id: String
    var activity: HealthActivity
    var start: Date
    var end: Date
    var sourceName = ""
    var isFromWatch = false
    var activeKcal: Double?
    var basalKcal: Double?
    var distanceMeters: Double?
    var averageHeartRate: Double?
    var maxHeartRate: Double?
}

struct HealthWorkoutChanges: Sendable {
    var workouts: [HealthWorkoutData] = []
    var deleted: [String] = []
    var anchor: Data?
}

struct HealthBodyData: Sendable {
    var id: String
    /// kg for weight, percent for body fat, cm for waist.
    var value: Double
    var date: Date
}

/// Everything FORGE reads from Apple Health. Tests replace it with fixed values.
protocol HealthReading: Sendable {
    var isAvailable: Bool { get }
    func requestAccess() async throws
    /// Workouts started after `start`. With an anchor, only what changed since that anchor.
    func workouts(from start: Date, anchor: Data?) async throws -> HealthWorkoutChanges
    /// One value per day with data, dated at the start of the day.
    func daily(_ kind: HealthMetricKind, from start: Date) async throws -> [Sample]
    func body(_ kind: MeasurementKind, from start: Date) async throws -> [HealthBodyData]
    /// What the watch has passed on since the start of the running FORGE workout.
    func live(since start: Date) async throws -> AppleLiveData
    /// Heart rate in beats per minute.
    func heartRate(from start: Date, to end: Date) async throws -> [Sample]
    /// Periods of sleep. Sources can overlap.
    func sleep(from start: Date, to end: Date) async throws -> [DateInterval]
}
