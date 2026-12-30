import Foundation
import HealthKit
import ForgeCore

/// The only file that talks to HealthKit. It reads and, outside of tests, never writes.
struct HealthKitReader: HealthReading {
    private let store = HKHealthStore()
    /// Used by UI tests in the simulator only, see `HealthTestData`.
    var share: Set<HKSampleType> = []
    var afterAccess: (@Sendable (HKHealthStore) async throws -> Void)?

    static let readTypes: Set<HKObjectType> = [
        HKObjectType.workoutType(), HKQuantityType(.heartRate), HKQuantityType(.restingHeartRate), HKQuantityType(.activeEnergyBurned),
        HKQuantityType(.basalEnergyBurned), HKQuantityType(.stepCount), HKQuantityType(.distanceWalkingRunning), HKQuantityType(.distanceCycling),
        HKQuantityType(.bodyMass), HKQuantityType(.bodyFatPercentage), HKQuantityType(.waistCircumference),
        HKCategoryType(.sleepAnalysis),
    ]
    private static let bpm = HKUnit.count().unitDivided(by: .minute())

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func requestAccess() async throws {
        try await store.requestAuthorization(toShare: share, read: Self.readTypes)
        try await afterAccess?(store)
    }

    func workouts(from start: Date, anchor: Data?) async throws -> HealthWorkoutChanges {
        let old = try anchor.flatMap { try NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: $0) }
        let query = HKAnchoredObjectQueryDescriptor(predicates: [.workout(HKQuery.predicateForSamples(withStart: start, end: nil))], anchor: old)
        let result = try await query.result(for: store)
        return HealthWorkoutChanges(workouts: result.addedSamples.map(Self.data), deleted: result.deletedObjects.map(\.uuid.uuidString),
                                    anchor: try NSKeyedArchiver.archivedData(withRootObject: result.newAnchor, requiringSecureCoding: true))
    }

    private static func data(_ workout: HKWorkout) -> HealthWorkoutData {
        let heart = workout.statistics(for: HKQuantityType(.heartRate))
        let distances = [HKQuantityType(.distanceWalkingRunning), HKQuantityType(.distanceCycling)]
            .compactMap { workout.statistics(for: $0)?.sumQuantity()?.doubleValue(for: .meter()) }
        return HealthWorkoutData(id: workout.uuid.uuidString, activity: activity(workout.workoutActivityType), start: workout.startDate, end: workout.endDate,
                                 sourceName: workout.sourceRevision.source.name,
                                 isFromWatch: workout.sourceRevision.productType?.hasPrefix("Watch") ?? false,
                                 activeKcal: workout.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie()),
                                 basalKcal: workout.statistics(for: HKQuantityType(.basalEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie()),
                                 distanceMeters: distances.max(),
                                 averageHeartRate: heart?.averageQuantity()?.doubleValue(for: bpm),
                                 maxHeartRate: heart?.maximumQuantity()?.doubleValue(for: bpm))
    }

    private static func activity(_ type: HKWorkoutActivityType) -> HealthActivity {
        switch type {
        case .traditionalStrengthTraining, .functionalStrengthTraining: .strength
        case .coreTraining: .core
        case .highIntensityIntervalTraining, .crossTraining, .mixedCardio: .hiit
        case .running: .running
        case .walking, .hiking: .walking
        case .cycling, .handCycling: .cycling
        case .swimming: .swimming
        case .rowing: .rowing
        case .elliptical: .elliptical
        case .stairs, .stairClimbing, .stepTraining: .stairs
        case .yoga, .pilates, .flexibility, .mindAndBody: .yoga
        default: .other
        }
    }

    func daily(_ kind: HealthMetricKind, from start: Date) async throws -> [Sample] {
        let (type, unit): (HKQuantityType, HKUnit) = switch kind {
        case .steps: (HKQuantityType(.stepCount), .count())
        case .activeEnergy: (HKQuantityType(.activeEnergyBurned), .kilocalorie())
        case .basalEnergy: (HKQuantityType(.basalEnergyBurned), .kilocalorie())
        case .distance: (HKQuantityType(.distanceWalkingRunning), .meter())
        case .cycling: (HKQuantityType(.distanceCycling), .meter())
        case .restingHeartRate: (HKQuantityType(.restingHeartRate), Self.bpm)
        }
        let isAverage = kind == .restingHeartRate
        // Statistics merge the iPhone and the Watch, so steps counted by both are not added twice.
        let query = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: type, predicate: HKQuery.predicateForSamples(withStart: start, end: nil, options: .strictStartDate)),
            options: isAverage ? .discreteAverage : .cumulativeSum,
            anchorDate: Calendar.current.startOfDay(for: start), intervalComponents: DateComponents(day: 1))
        return try await query.result(for: store).statistics().compactMap { day in
            (isAverage ? day.averageQuantity() : day.sumQuantity()).map { Sample(date: day.startDate, value: $0.doubleValue(for: unit)) }
        }
    }

    func body(_ kind: MeasurementKind, from start: Date) async throws -> [HealthBodyData] {
        let source: (HKQuantityType, HKUnit)? = switch kind {
        case .weight: (HKQuantityType(.bodyMass), .gramUnit(with: .kilo))
        case .bodyFat: (HKQuantityType(.bodyFatPercentage), .percent())
        case .waist: (HKQuantityType(.waistCircumference), .meterUnit(with: .centi))
        default: nil
        }
        guard let (type, unit) = source else { return [] }
        // HealthKit gives percentages as fractions.
        let factor = kind == .bodyFat ? 100.0 : 1
        return try await samples(type, from: start, to: nil).map { HealthBodyData(id: $0.uuid.uuidString, value: $0.quantity.doubleValue(for: unit) * factor, date: $0.endDate) }
    }

    func heartRate(from start: Date, to end: Date) async throws -> [Sample] {
        try await samples(HKQuantityType(.heartRate), from: start, to: end).map { Sample(date: $0.startDate, value: $0.quantity.doubleValue(for: Self.bpm)) }
    }

    func live(since start: Date) async throws -> AppleLiveData {
        let now = Date.now
        // Only samples of a watch: a chest strap or an app on the iPhone says nothing about a workout on the wrist.
        let heart = try await samples(HKQuantityType(.heartRate), from: max(start, now.addingTimeInterval(-15 * 60)), to: now)
            .filter { $0.sourceRevision.productType?.hasPrefix("Watch") ?? false }
            .map { Sample(date: $0.startDate, value: $0.quantity.doubleValue(for: Self.bpm)) }
        // Statistics merge the iPhone and the watch, so nothing is counted twice.
        let energy = try await HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(.activeEnergyBurned), predicate: HKQuery.predicateForSamples(withStart: start, end: now, options: .strictStartDate)),
            options: .cumulativeSum).result(for: store)?.sumQuantity()?.doubleValue(for: .kilocalorie())
        // Without the strict option this finds every workout that overlaps the time.
        let saved = try await HKSampleQueryDescriptor(predicates: [.workout(HKQuery.predicateForSamples(withStart: start, end: now))],
                                                      sortDescriptors: [SortDescriptor(\.endDate)]).result(for: store)
            .filter { Self.activity($0.workoutActivityType).canBeLifting && $0.endDate > start }
        return AppleLiveData(heartRate: heart, activeKcal: energy, finishedDuration: saved.isEmpty ? nil : saved.map(\.duration).reduce(0, +), finishedAt: saved.last?.endDate)
    }

    func sleep(from start: Date, to end: Date) async throws -> [DateInterval] {
        // Only sleep itself. Time in bed and awake phases are left out.
        let asleep = HKCategoryValueSleepAnalysis.predicateForSamples(equalTo: HKCategoryValueSleepAnalysis.allAsleepValues)
        let night = HKQuery.predicateForSamples(withStart: start, end: end)
        return try await HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: NSCompoundPredicate(andPredicateWithSubpredicates: [night, asleep]))],
            sortDescriptors: [SortDescriptor(\.startDate)]).result(for: store).map { DateInterval(start: $0.startDate, end: $0.endDate) }
    }

    private func samples(_ type: HKQuantityType, from start: Date, to end: Date?) async throws -> [HKQuantitySample] {
        try await HKSampleQueryDescriptor(predicates: [.quantitySample(type: type, predicate: HKQuery.predicateForSamples(withStart: start, end: end))],
                                          sortDescriptors: [SortDescriptor(\.endDate)]).result(for: store)
    }
}
