import Foundation
import Testing
@testable import ForgeCore

private let now = Date(timeIntervalSince1970: 1_780_000_000)
private let calendar: Calendar = { var c = Calendar(identifier: .iso8601); c.timeZone = .gmt; return c }()
private func done(_ id: String, _ weight: Double, _ reps: [Int], variant: String = "") -> ExerciseRecord {
    let d = ExerciseCatalog.definition(id)!
    return ExerciseRecord(exerciseID: id, name: d.name, kind: d.kind, isPerSide: d.isPerSide, bodyweightFraction: d.bodyweightFraction, muscles: d.muscles,
                          sets: reps.map { d.kind == .timed ? SetRecord(seconds: $0) : SetRecord(weightKg: weight, reps: $0) }, variant: variant)
}
private func session(_ daysAgo: Double, _ exercises: ExerciseRecord...) -> SessionRecord { SessionRecord(date: now.addingTimeInterval(-86_400 * daysAgo), exercises: exercises) }
private func target(_ id: String, sets: Int = 3, _ low: Int = 8, _ high: Int = 12) -> PlanTarget { PlanTarget(exerciseID: id, name: ExerciseCatalog.definition(id)!.name, sets: sets, low: low, high: high) }
private let a = PlanDayRecord(name: "A", targets: [target("machine-chest-press"), target("leg-press")])
private let b = PlanDayRecord(name: "B", targets: [target("lat-pulldown")])
private func planned(_ day: PlanDayRecord) -> PlannedSession { PlannedSession(dayID: day.id, dayName: day.name, targets: day.targets) }

@Suite struct PlanTests {
    @Test func daysTakeTurns() {
        let first = session(9, done("leg-press", 100, [10])), second = session(5, done("lat-pulldown", 40, [10])), free = session(1, done("plank", 0, [60]))
        #expect(TrainingPlanner.nextDay([], sessions: [first], planned: [:]) == nil)
        #expect(TrainingPlanner.nextDay([a, b], sessions: [first], planned: [:]) == a)
        #expect(TrainingPlanner.nextDay([a, b], sessions: [first], planned: [first.id: planned(a)]) == b)
        // A workout outside the plan doesn't move it on, and the order of the list doesn't matter.
        #expect(TrainingPlanner.nextDay([a, b], sessions: [first, free, second], planned: [first.id: planned(a), second.id: planned(b)]) == a)
        // The last day was removed from the plan, so the one before it counts.
        #expect(TrainingPlanner.nextDay([a], sessions: [second, first], planned: [first.id: planned(a), second.id: planned(b)]) == a)
        let empty = PlanDayRecord(name: "C", targets: [])
        #expect(TrainingPlanner.nextDay([empty], sessions: [], planned: [:]) == nil)
        #expect(TrainingPlanner.nextDay([a, empty, b], sessions: [first], planned: [first.id: planned(a)]) == b)
    }

    @Test func extraSetsDoNotReplaceMissingOnes() {
        let result = PlanFulfillment(session(1, done("machine-chest-press", 55, [12, 12, 7, 6], variant: "X")), plan: planned(a))
        #expect(result.plannedSets == 6 && result.doneSets == 3 && result.share == 0.5)
        #expect(result.items[0].doneSets == 4 && result.items[0].hitSets == 2)
        #expect(result.skipped.map(\.exerciseID) == ["leg-press"])
        #expect(PlanFulfillment(session(1), plan: PlannedSession(dayID: UUID(), dayName: "", targets: [])).share == 0)
    }

    @Test func aTargetComesFromRealSets() throws {
        #expect(try #require(PlanTarget(from: done("leg-press", 120, [12, 14, 12]))).text == "3 × 12–15")
        #expect(try #require(PlanTarget(from: done("leg-press", 120, [10, 9]))).text == "2 × 8–12")
        #expect(try #require(PlanTarget(from: done("leg-press", 120, [5]))).text == "1 × 4–6")
        #expect(try #require(PlanTarget(from: done("plank", 0, [45, 60]))).text == "2 × 60–75 s")
        #expect(PlanTarget(from: done("leg-press", 120, [])) == nil)
        #expect(PlanTarget(exerciseID: "x", name: "x", sets: 0, low: 12, high: 8).range == 8...12)
    }

    @Test func theRangeOfThePlanDecidesWhenWeightGoesUp() throws {
        let twelve = done("machine-chest-press", 55, [12, 12, 12])
        #expect(try #require(Coach.nextStep(for: twelve, previous: nil)).action == .addWeight)
        let more = try #require(Coach.nextStep(for: twelve, previous: nil, range: 12...15))
        #expect(more.action == .addReps && more.weightKg == 55 && more.reps == 13)
        let up = try #require(Coach.nextStep(for: done("machine-chest-press", 55, [15, 15, 15]), previous: nil, range: 12...15))
        #expect(up.action == .addWeight && up.weightKg == 57.5 && up.reps == 12)
    }

    @Test func theAssistantFollowsThePlan() throws {
        let last = session(4, done("machine-chest-press", 55, [12, 12, 12]), done("leg-press", 114, [12, 12, 12])), old = session(8, done("lat-pulldown", 40, [12, 12, 12]))
        var s = AgentSnapshot(now: now, calendar: calendar, sessions: [last, old], plan: [a, b], planned: [last.id: planned(a), old.id: planned(b)])
        let answer = AgentAnswers.answer(.nextWorkout, s)
        #expect(answer.summary.contains("„B”") && answer.exercises.map(\.exerciseID) == ["lat-pulldown"] && answer.exercises[0].step?.weightKg == 42.5)
        s.plan = []
        #expect(AgentAnswers.answer(.nextWorkout, s).summary.contains("Proponuję"))
        // Works before the first workout too.
        #expect(AgentAnswers.answer(.nextWorkout, AgentSnapshot(now: now, calendar: calendar, plan: [a])).exercises.count == 2)
    }

    @Test func missedExercisesAreFound() throws {
        let good = (0..<3).map { session(Double($0) * 4 + 1, done("machine-chest-press", 55, [12, 12, 12]), done("leg-press", 114, [12, 12, 12])) }
        let poor = (0..<3).map { session(Double($0) * 4 + 1, done("machine-chest-press", 55, [12, 12, 12])) }
        func insight(_ sessions: [SessionRecord]) -> Insight? {
            TrainingPlanner.fulfillment(AgentSnapshot(now: now, calendar: calendar, sessions: sessions, plan: [a], planned: Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, planned(a)) })))
        }
        let fine = try #require(insight(good)), bad = try #require(insight(poor))
        #expect(fine.suggestion == nil && fine.reason.contains("18 z 18") && !fine.dependsOnAppleHealth)
        #expect(bad.suggestion != nil && bad.reason.contains("9 z 18") && bad.reason.contains("suwnicy, 3 razy"))
        #expect(insight(Array(good.prefix(2))) == nil)
    }

    @Test func totalCaloriesNeedBothHalves() {
        #expect(HealthTotals([.init(duration: 60, activeKcal: 150, basalKcal: 50), .init(duration: 60, activeKcal: 40, basalKcal: 10)]).totalKcal == 250)
        #expect(HealthTotals([.init(duration: 60, activeKcal: 150, basalKcal: 50), .init(duration: 60, activeKcal: 40)]).totalKcal == nil)
        #expect(HealthTotals([.init(duration: 60, basalKcal: 50)]).totalKcal == nil && HealthTotals([]).totalKcal == nil)
    }
}

/// Machines with their own steps, and workouts that aren't three equal sets.
@Suite struct OwnStepTests {
    private func press(_ sets: (Double, Int)...) -> ExerciseRecord {
        var e = done("leg-press", 0, [])
        e.sets = sets.map { SetRecord(weightKg: $0.0, reps: $0.1) }
        return e
    }

    @Test func theStepComesFromTheMachine() throws {
        let last = press((120, 12), (120, 12)), old = [press((114, 12), (114, 12)), press((108, 12)), press((102, 12))]
        #expect(try #require(Coach.nextStep(for: last, previous: old[0], history: old)).weightKg == 126)
        // Two weights say nothing about the machine yet.
        #expect(try #require(Coach.nextStep(for: last, previous: old[0], history: [old[0]])).weightKg == 125)
        // Big jumps are a habit, not a step.
        #expect(Coach.ownIncrement([press((60, 5)), press((90, 5)), press((120, 5))], .kg) == nil)
        #expect(Coach.ownIncrement([press((WeightUnit.lb.toKg(100), 5)), press((WeightUnit.lb.toKg(110), 5)), press((WeightUnit.lb.toKg(120), 5))], .lb).map { abs(WeightUnit.lb.fromKg($0) - 10) < 0.01 } == true)
        // Less, but still a weight that exists.
        let after = try #require(Coach.nextStep(for: last, previous: old[0], daysSince: 40, history: old))
        #expect(after.action == .lighter && after.weightKg == 108)
    }

    @Test func allSetsComeBeforeMoreWeight() throws {
        let step = try #require(Coach.nextStep(for: press((60, 12), (55, 12), (55, 12)), previous: nil))
        #expect(step.action == .keep && step.weightKg == 60 && step.reps == 8)
        #expect(Coach.nextStep(for: press((60, 12), (60, 12), (55, 12)), previous: nil)?.action == .addWeight)
        // Building up to one heavy set is fine.
        #expect(Coach.nextStep(for: press((40, 12), (50, 12), (60, 12)), previous: nil)?.action == .addWeight)
    }

    @Test func aShortLightDayIsNotTheNewStart() throws {
        let step = try #require(Coach.nextStep(for: press((96, 12)), previous: nil, history: [press((120, 10), (120, 10))]))
        #expect(step.action == .keep && step.weightKg == 120 && step.reps == 10)
        // Three lighter sets are a decision, so FORGE builds on them.
        #expect(Coach.nextStep(for: press((96, 12), (96, 12)), previous: nil, history: [press((120, 10), (120, 10))])?.weightKg == 101)
    }
}
