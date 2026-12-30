import Foundation
import Testing
@testable import ForgeCore

/// Cardio has a time and maybe a distance. It must never look like strength training.
@Suite struct CardioTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)
    private func run(_ daysAgo: Double, seconds: Int, meters: Double?) -> SessionRecord {
        let legs = ExerciseRecord(exerciseID: "leg-press", name: "Suwnica", kind: .weighted, muscles: [.init(.quads, .primary)], sets: [SetRecord(weightKg: 100, reps: 10)])
        let run = ExerciseRecord(exerciseID: "treadmill-run", name: "Bieżnia", kind: .cardio, muscles: [.init(.quads, .primary), .init(.calves, .primary)], sets: [SetRecord(seconds: seconds, distanceMeters: meters)])
        return SessionRecord(date: now.addingTimeInterval(-86_400 * daysAgo), exercises: [legs, run])
    }

    @Test func itIsCountedApartFromSets() {
        let session = run(0, seconds: 1200, meters: 3500), totals = StrengthAnalytics.totals(session)
        #expect(totals.sets == 1 && totals.reps == 10 && totals.volumeKg == 1000 && totals.setsWithoutLoad == 0)
        #expect(totals.cardioSeconds == 1200 && totals.cardioMeters == 3500)
        #expect(StrengthAnalytics.totals(run(0, seconds: 600, meters: nil)).cardioMeters == 0)
        let loads = MuscleAnalytics.loads([session]), without = MuscleAnalytics.loads([SessionRecord(date: now, exercises: [session.exercises[0]])])
        #expect(loads[.quads]?.effectiveSets == without[.quads]?.effectiveSets && loads[.calves]?.effectiveSets ?? 0 == 0)
    }

    @Test func recordsAreTimeAndDistance() {
        let sessions = [run(3, seconds: 1200, meters: 3500), run(0, seconds: 1100, meters: 4000)]
        let found = StrengthAnalytics.records(sessions: sessions).filter { $0.exerciseID == "treadmill-run" }
        #expect(!found.contains { $0.metric == .longestHold } && found.first { $0.metric == .longestDistance }?.value == 4000)
        #expect(StrengthAnalytics.progression(.longestDistance, exerciseID: "treadmill-run", variant: "", sessions: sessions).map(\.value) == [3500, 4000])
        #expect(Coach.nextStep(for: sessions[1].exercises[1], previous: sessions[0].exercises[1]) == nil, "No double progression for a run")
    }

    @Test func thePlanSpeaksInMinutes() {
        #expect(PlanTarget(exerciseID: "a", name: "A", kind: .cardio, sets: 1, low: 1200, high: 1200).text == "20 min")
        #expect(PlanTarget(exerciseID: "a", name: "A", kind: .cardio, sets: 2, low: 600, high: 1200).text == "2 × 10–20 min")
        let target = PlanTarget(from: run(0, seconds: 1230, meters: nil).exercises[1])
        #expect(target?.sets == 1 && target?.low == 1200 && target?.high == 1200)
    }

    @Test func theCatalogAgreesWithItself() {
        let cardio = ExerciseCatalog.all.filter { $0.category == .cardio }
        #expect(cardio.count == 14 && cardio.allSatisfy { $0.kind == .cardio && $0.bodyweightFraction == 0 && !$0.isPerSide })
        #expect(ExerciseCatalog.all.allSatisfy { ($0.kind == .cardio) == ($0.category == .cardio) })
        #expect(ExerciseCatalog.primaryMuscleNames["machine-triceps-press"] == "Triceps")
        #expect(ExerciseCatalog.primaryMuscleNames.count == ExerciseCatalog.all.count)
    }

    /// Typing filters the whole catalog for every letter, so it has to be quick.
    @Test func searchingIsQuick() {
        let clock = ContinuousClock()
        _ = ExerciseFinder.Search("a").fit(slug: "treadmill-run", name: "", extra: [])
        let time = clock.measure {
            for text in ["", "w", "wy", "wyc", "wyci", "wycis", "machine chest press", "bieżnia"] {
                let search = ExerciseFinder.Search(text)
                for e in ExerciseCatalog.all { _ = search.fit(slug: e.id, name: e.name, extra: []) }
            }
        }
        #expect(time < .seconds(1), "\(time)")
    }
}
