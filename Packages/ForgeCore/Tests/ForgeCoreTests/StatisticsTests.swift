import Foundation
import Testing
@testable import ForgeCore

@Suite struct StatisticsTests {
    private let day = 86_400.0
    private let start = Date(timeIntervalSince1970: 1_780_000_000)

    @Test func compositionNeedsAMeasuredValueAndACloseWeight() {
        let weights = [Sample(date: start, value: 80), Sample(date: start + 30 * day, value: 78)]
        let fat = [Sample(date: start + day, value: 20), Sample(date: start + 15 * day, value: 19), Sample(date: start + 30 * day, value: 15)]
        let out = BodyComposition.series(weights: weights, fat: fat)
        #expect(out.map(\.weightKg) == [80, 78] && out[0].fatKg == 16 && out[0].leanKg == 64)
        #expect(BodyComposition.series(weights: weights, fat: []).isEmpty && BodyComposition.series(weights: [], fat: fat).isEmpty)
    }

    @Test func statistics() throws {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        func session(_ n: Int, kg: Double, reps: Int) -> SessionRecord {
            let press = ExerciseRecord(exerciseID: "x", name: "X", kind: .weighted, muscles: [.init(.chest, .primary)],
                                       sets: [SetRecord(weightKg: kg, reps: reps), SetRecord(weightKg: kg, reps: 15)])
            return SessionRecord(date: start + Double(n) * 7 * day, exercises: [press])
        }
        let s = TrainingStatistics(sessions: [session(3, kg: 110, reps: 1), session(0, kg: 100, reps: 1), session(1, kg: 100, reps: 1), session(2, kg: 110, reps: 1)], calendar: calendar)
        #expect(s.setsByRange == [.strength: 4, .endurance: 4] && s.setsPerWorkout == 2 && s.exercisesPerWorkout == 1)
        #expect(s.weekdays.count == 7 && s.weekdays[0].weekday == 2 && s.weekdays.map(\.count).max() == 4)
        let gain = try #require(s.gains.first)
        #expect(abs(gain.change - 0.1) < 0.0001 && gain.sessions == 4)
        let few = TrainingStatistics(sessions: [session(0, kg: 100, reps: 1)], calendar: calendar)
        #expect(few.gains.isEmpty && TrainingStatistics(sessions: []).setsPerWorkout == 0)
    }
}
