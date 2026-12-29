#if DEBUG
import Foundation
import HealthKit

/// Fills the simulator's Apple Health for the UI test that starts the app with `-forgeTestHealth`. Compiled out of release builds.
enum HealthTestData {
    static let types: Set<HKSampleType> = [
        HKObjectType.workoutType(), HKQuantityType(.heartRate), HKQuantityType(.restingHeartRate), HKQuantityType(.activeEnergyBurned),
        HKQuantityType(.stepCount), HKQuantityType(.distanceWalkingRunning), HKQuantityType(.bodyMass),
    ]

    static func reader(session: DateInterval?) -> HealthKitReader {
        HealthKitReader(share: types) { store in try await seed(store, session: session) }
    }

    private static func seed(_ store: HKHealthStore, session: DateInterval?) async throws {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let bpm = HKUnit.count().unitDivided(by: .minute())
        func sample(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, _ value: Double, _ start: Date, _ end: Date) -> HKQuantitySample {
            HKQuantitySample(type: HKQuantityType(id), quantity: HKQuantity(unit: unit, doubleValue: value), start: start, end: end)
        }
        var samples: [HKSample] = []
        for back in 0..<60 {
            guard let day = calendar.date(byAdding: .day, value: -back, to: today) else { continue }
            let start = day.addingTimeInterval(60), end = min(Date.now, day.addingTimeInterval(3600))
            guard end > start else { continue }
            let wave = Double((back * 37) % 11)
            samples.append(sample(.stepCount, .count(), 6200 + wave * 510, start, end))
            samples.append(sample(.distanceWalkingRunning, .meter(), 4300 + wave * 360, start, end))
            samples.append(sample(.activeEnergyBurned, .kilocalorie(), 320 + wave * 31, start, end))
            samples.append(sample(.restingHeartRate, bpm, 56 + wave / 3, start, start))
        }
        samples.append(sample(.bodyMass, .gramUnit(with: .kilo), 81.4, today.addingTimeInterval(-86_400 * 3), today.addingTimeInterval(-86_400 * 3)))
        try await store.save(samples)

        func workout(_ type: HKWorkoutActivityType, _ interval: DateInterval, base: Double, kcal: Double, meters: Double?) async throws {
            let configuration = HKWorkoutConfiguration()
            configuration.activityType = type
            let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
            try await builder.beginCollection(at: interval.start)
            var parts: [HKSample] = stride(from: 0.0, to: interval.duration - 20, by: 20).map { offset in
                let at = interval.start.addingTimeInterval(offset)
                return sample(.heartRate, bpm, (base + 22 * sin(offset / 170) + 6 * sin(offset / 41)).rounded(), at, at)
            }
            parts.append(sample(.activeEnergyBurned, .kilocalorie(), kcal, interval.start, interval.end))
            if let meters { parts.append(sample(.distanceWalkingRunning, .meter(), meters, interval.start, interval.end)) }
            try await builder.addSamples(parts)
            try await builder.endCollection(at: interval.end)
            _ = try await builder.finishWorkout()
        }
        if let session {
            try await workout(.traditionalStrengthTraining, DateInterval(start: session.start.addingTimeInterval(120), end: session.end.addingTimeInterval(60)), base: 118, kcal: 342, meters: nil)
        }
        let run = DateInterval(start: today.addingTimeInterval(-86_400 + 25_200), duration: 1930)
        try await workout(.running, run, base: 148, kcal: 388, meters: 5240)
        // The same run saved by a second app.
        try await workout(.running, DateInterval(start: run.start.addingTimeInterval(20), duration: 1900), base: 148, kcal: 380, meters: 5210)
    }
}
#endif
