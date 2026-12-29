import Foundation
import Testing
@testable import ForgeCore

@Suite struct CoachTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)
    private var calendar: Calendar { var c = Calendar(identifier: .iso8601); c.timeZone = .gmt; return c }
    private func exercise(_ sets: [(Double, Int)], kind: ExerciseKind = .weighted, perSide: Bool = false, fraction: Double = 0, muscle: MuscleGroup = .chest, rpe: Double? = nil) -> ExerciseRecord {
        ExerciseRecord(exerciseID: "x", name: "X", kind: kind, isPerSide: perSide, bodyweightFraction: fraction, muscles: [.init(muscle, .primary)],
                       sets: sets.map { SetRecord(weightKg: $0.0, reps: $0.1, rpe: rpe) })
    }
    private func session(_ daysAgo: Double, _ exercises: [ExerciseRecord] = []) -> SessionRecord {
        SessionRecord(date: now.addingTimeInterval(-86_400 * daysAgo), exercises: exercises)
    }
    private func ids(_ c: Coach.Context) -> [String] { Coach.advice(c, calendar: calendar).map(\.id) }

    @Test func repsComeBeforeWeight() throws {
        let more = try #require(Coach.nextStep(for: exercise([(60, 12), (60, 10), (60, 9), (50, 15)]), previous: nil))
        #expect(more.action == .addReps && more.weightKg == 60 && more.reps == 10)
        let heavier = try #require(Coach.nextStep(for: exercise([(60, 12), (60, 12)]), previous: nil))
        #expect(heavier.action == .addWeight && heavier.weightKg == 62.5 && heavier.reps == 8)
        #expect(Coach.nextStep(for: exercise([(100, 12)], muscle: .quads), previous: nil)?.weightKg == 105)
        #expect(Coach.nextStep(for: exercise([(12, 12)], perSide: true), previous: nil)?.weightKg == 14)
        let strength = try #require(Coach.nextStep(for: exercise([(100, 6), (100, 6)]), previous: nil))
        #expect(strength.action == .addWeight && strength.reps == 4)
        let pounds = try #require(Coach.nextStep(for: exercise([(WeightUnit.lb.toKg(100), 12)]), previous: nil, unit: .lb))
        #expect(abs(WeightUnit.lb.fromKg(pounds.weightKg) - 105) < 0.001)
    }

    @Test func aBadDayOrMaximumEffortDoesNotAddWeight() {
        #expect(Coach.nextStep(for: exercise([(60, 12)], rpe: 10), previous: nil)?.action == .keep)
        let worse = Coach.nextStep(for: exercise([(60, 6)]), previous: exercise([(60, 11)]))
        #expect(worse?.action == .lighter && worse?.weightKg == 52.5)
        // Fewer repetitions at a higher weight are progress, not a bad day.
        #expect(Coach.nextStep(for: exercise([(65, 7)]), previous: exercise([(60, 12)]))?.action == .addReps)
    }

    @Test func otherKindsOfExercise() {
        #expect(Coach.nextStep(for: exercise([(20, 12), (25, 12)], kind: .assisted, fraction: 1), previous: nil)?.weightKg == 15)
        #expect(Coach.nextStep(for: exercise([(0, 12)], kind: .bodyweight, fraction: 1), previous: nil)?.weightKg == 2.5)
        #expect(Coach.nextStep(for: exercise([(0, 20)], kind: .bodyweight), previous: nil).map { $0.action == .addReps && $0.reps == 21 } == true)
        let plank = ExerciseRecord(exerciseID: "p", name: "P", kind: .timed, muscles: [], sets: [SetRecord(seconds: 60)])
        #expect(Coach.nextStep(for: plank, previous: nil)?.seconds == 65)
        #expect(Coach.nextStep(for: exercise([]), previous: nil) == nil)
    }

    @Test func missingDataGivesNoAdvice() {
        #expect(ids(.init(now: now, history: [session(0)], target: Macros(kcal: 2700, protein: 160))).isEmpty)
        #expect(ids(.init(now: now, history: [session(0)], eaten: Macros(kcal: 2000, protein: 60))).isEmpty)
    }

    @Test func foodAndSleep() throws {
        let c = Coach.Context(now: now, history: [session(0)], eaten: Macros(kcal: 1900, protein: 92), target: Macros(kcal: 2700, protein: 160), sleepHours: 5.5)
        let advice = Coach.advice(c, calendar: calendar)
        #expect(advice.map(\.id) == ["sleep", "protein"])
        #expect(advice[0].reason.contains("5 h 30 min") && advice[1].title.contains("70 g") && advice[1].reason.contains("92 g z 160 g"))
        #expect(ids(.init(now: now, history: [], eaten: Macros(kcal: 2600, protein: 150), target: Macros(kcal: 2700, protein: 160), sleepHours: 7.5)).isEmpty)
        #expect(ids(.init(now: now, history: [], eaten: Macros(kcal: 900, protein: 160), target: Macros(kcal: 2700, protein: 160))) == ["calories"])
    }

    @Test func restAndNeglectedMuscles() throws {
        #expect(ids(.init(now: now, history: (0..<4).map { session(Double($0)) })) == ["rest"])
        #expect(ids(.init(now: now, history: (0..<3).map { session(Double($0)) })).isEmpty)
        let chest = exercise(Array(repeating: (60, 10), count: 10))
        let advice = Coach.advice(.init(now: now, history: [session(0, [chest]), session(20, [chest])]), calendar: calendar)
        #expect(advice.map(\.id) == ["muscles"] && !advice[0].title.contains("klatka"))
    }

    @Test func overlappingSleepIsCountedOnce() {
        let a = DateInterval(start: now, duration: 4 * 3600), b = DateInterval(start: now + 3600, duration: 2 * 3600), c = DateInterval(start: now + 5 * 3600, duration: 3600)
        #expect(Coach.hours([c, a, b]) == 5 && Coach.hours([]) == 0)
    }
}
