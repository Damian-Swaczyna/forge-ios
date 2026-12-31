import Foundation
import Testing
@testable import ForgeCore

private let now = Date(timeIntervalSince1970: 1_798_700_000)
private func ago(_ days: Double) -> Date { now.addingTimeInterval(-days * 86_400) }
private func session(_ date: Date, _ id: String, kind: ExerciseKind = .weighted, variant: String = "", _ sets: [SetRecord]) -> SessionRecord {
    SessionRecord(date: date, exercises: [ExerciseRecord(exerciseID: id, name: id, kind: kind, muscles: [], sets: sets, variant: variant)])
}
private let catalog = ExerciseCatalog.all.map { Swap.Option(id: $0.id, kind: $0.kind, muscles: $0.muscles) }

@Suite struct SwapTests {
    @Test func offersTheSameMusclesAndOwnExercisesFirst() throws {
        let press = try #require(catalog.first { $0.id == "machine-chest-press" })
        let own = try #require(catalog.first { o in o.id != press.id && o.kind == .weighted && o.muscles.contains { $0.muscle == .chest && $0.role == .primary } }).id
        let found = Swap.options(for: press, in: catalog, alreadyInWorkout: [], sessions: [session(ago(3), own, [SetRecord(weightKg: 20, reps: 10)]), session(ago(3), "leg-press", [SetRecord(weightKg: 100, reps: 10)])])
        #expect(found.known == [own] && found.new.count == 4 && !found.new.contains(own))
        for id in found.known + found.new {
            let option = try #require(catalog.first { $0.id == id })
            #expect(id != press.id && option.kind != .cardio && option.muscles.contains { $0.muscle == .chest && $0.role == .primary })
        }
    }
    @Test func leavesOutWhatIsAlreadyInTheWorkout() throws {
        let press = try #require(catalog.first { $0.id == "machine-chest-press" })
        let first = try #require(Swap.options(for: press, in: catalog, alreadyInWorkout: [], sessions: []).new.first)
        #expect(!Swap.options(for: press, in: catalog, alreadyInWorkout: [first], sessions: []).new.contains(first))
    }
    @Test func everyBuiltInExerciseStaysWithinItsKind() {
        for taken in catalog {
            let found = Swap.options(for: taken, in: catalog, alreadyInWorkout: [], sessions: [])
            #expect(found.new.count <= 5 && Set(found.new).count == found.new.count)
            for id in found.new { #expect((catalog.first { $0.id == id }?.kind == .cardio) == (taken.kind == .cardio), "\(taken.id) → \(id)") }
        }
    }
}

@Suite struct WarmUpTests {
    @Test func weightsExistOnTheMachine() {
        #expect(WarmUp.sets(workingKg: 60, stepKg: 5).map(\.weightKg) == [30, 45])
        #expect(WarmUp.sets(workingKg: 60, stepKg: 5).map(\.reps) == [10, 5])
        // A stack of 7 kg plates: 59, 52, 45, 38, 31, 24.
        #expect(WarmUp.sets(workingKg: 59, stepKg: 7).map(\.weightKg) == [24, 38])
        #expect(WarmUp.sets(workingKg: 120, stepKg: 10).map(\.weightKg) == [40, 70, 90])
    }
    @Test func neverZeroNeverTwiceAlwaysBelowTheWorkingWeight() {
        #expect(WarmUp.sets(workingKg: 0, stepKg: 5).isEmpty && WarmUp.sets(workingKg: 5, stepKg: 5).isEmpty && WarmUp.sets(workingKg: .nan, stepKg: nil).isEmpty)
        for kg in stride(from: 1.0, through: 300, by: 1.25) {
            for step in [nil, 1, 1.25, 2.5, 5, 7, 20, 0, -1] as [Double?] {
                let weights = WarmUp.sets(workingKg: kg, stepKg: step).map(\.weightKg)
                #expect(weights == weights.sorted() && Set(weights).count == weights.count && weights.allSatisfy { $0 > 0 && $0 < kg })
            }
        }
    }
}

@Suite struct RecentExerciseTests {
    @Test func newestFirstOnceEachWithTheHeaviestSet() {
        let list = RecentExercise.list([
            session(ago(9), "a", [SetRecord(weightKg: 90, reps: 5)]),
            session(ago(2), "a", [SetRecord(weightKg: 50, reps: 12), SetRecord(weightKg: 60, reps: 8), SetRecord(weightKg: 99, reps: 1, isWarmup: true)]),
            session(ago(4), "b", kind: .assisted, [SetRecord(weightKg: 30, reps: 8), SetRecord(weightKg: 20, reps: 6)]),
            session(ago(1), "c", [SetRecord(weightKg: 10, reps: 10, isCompleted: false)])])
        #expect(list.map(\.id) == ["a", "b"] && list[0].best.weightKg == 60 && list[1].best.weightKg == 20)
        #expect(RecentExercise.list((0..<20).map { session(ago(Double($0)), "e\($0)", [SetRecord(weightKg: 1, reps: 1)]) }).count == 6)
    }
}

@Suite struct LiftGoalTests {
    private func points(_ values: [Double], every days: Double = 7) -> [ProgressPoint] {
        values.enumerated().map { ProgressPoint(id: UUID(), date: ago(Double(values.count - 1 - $0) * days), value: $1) }
    }
    @Test func aSteadyPaceGivesADate() throws {
        let goal = try #require(LiftGoal(goalKg: 80, points: points([50, 52.5, 55, 57.5, 60]), now: now))
        #expect(goal.currentKg == 60 && goal.missingKg == 20 && goal.workouts == 5 && goal.level == 0.75 && !goal.isReached)
        let expected = try #require(goal.expected)
        #expect(abs(expected.timeIntervalSince(now) / 86_400 - 56) < 0.01)
    }
    @Test func oneTypingErrorDoesNotMoveTheDate() throws {
        let clean = try #require(LiftGoal(goalKg: 80, points: points([50, 52, 54, 56, 58, 60]), now: now)?.expected)
        let dirty = try #require(LiftGoal(goalKg: 80, points: points([50, 52, 5, 56, 58, 60]), now: now)?.expected)
        #expect(abs(clean.timeIntervalSince(dirty)) < 15 * 86_400)
    }
    @Test func silentWithoutGoodReasons() {
        #expect(LiftGoal(goalKg: 80, points: points([50, 55, 60]), now: now)?.expected == nil, "Too few")
        #expect(LiftGoal(goalKg: 80, points: points([50, 52, 54, 56], every: 3), now: now)?.expected == nil, "Too short")
        #expect(LiftGoal(goalKg: 80, points: points([60, 60, 60, 60, 60]), now: now)?.expected == nil, "Standing still")
        #expect(LiftGoal(goalKg: 80, points: points([64, 63, 62, 61, 60]), now: now)?.expected == nil, "Going down")
        #expect(LiftGoal(goalKg: 500, points: points([50, 51, 52, 53, 54]), now: now)?.expected == nil, "Years away")
        #expect(LiftGoal(goalKg: 80, points: points([50, 55, 60, 65]), now: now.addingTimeInterval(40 * 86_400))?.expected == nil, "A long break")
        #expect(LiftGoal(goalKg: 0, points: points([50]), now: now) == nil && LiftGoal(goalKg: 80, points: [], now: now) == nil)
    }
    @Test func reached() throws {
        let goal = try #require(LiftGoal(goalKg: 60, points: points([50, 55, 58, 60]), now: now))
        #expect(goal.isReached && goal.missingKg == 0 && goal.level == 1 && goal.expected == nil)
    }
}

@Suite struct CardioTrendTests {
    private func ride(_ days: Double, _ seconds: Int, _ meters: Double?, _ id: String = "bike", done: Bool = true) -> SessionRecord {
        session(ago(days), id, kind: .cardio, [SetRecord(seconds: seconds, isCompleted: done, distanceMeters: meters)])
    }
    @Test func weeksWithGapsAndWithoutStrength() {
        var calendar = Calendar(identifier: .gregorian)
        (calendar.timeZone, calendar.firstWeekday) = (TimeZone(identifier: "Europe/Warsaw")!, 2)
        let weeks = CardioTrend.weeklyMinutes([ride(0, 1830, nil), ride(14, 1200, 5000), ride(14, 600, nil), ride(0, 6000, nil, done: false), session(ago(0), "row", [SetRecord(weightKg: 50, reps: 10)]), ride(70, 9000, nil)], weeks: 4, now: now, calendar: calendar)
        #expect(weeks.map(\.value) == [0, 30, 0, 30])
    }
    @Test func speedComparesTheStartWithNow() throws {
        let found = CardioTrend.speeds([ride(30, 1200, 6000), ride(20, 1200, 6600), ride(10, 1200, 7200), ride(2, 1200, 7800), ride(1, 200, 9000), ride(1, 1200, nil), ride(3, 1800, 5000, "run")])
        #expect(found.map(\.name) == ["bike", "run"])
        let bike = try #require(found.first), before = try #require(bike.before)
        #expect(bike.workouts == 4 && abs(bike.meters(in: 1200) - 7500) < 0.01 && abs(before * 1200 - 6300) < 0.01)
        #expect(found[1].before == nil)
    }
}

@Suite struct SessionReviewTests {
    private func lift(_ id: String, _ sets: [(Double, Int)], variant: String = "", rest: Int? = nil, kind: ExerciseKind = .weighted) -> ExerciseRecord {
        ExerciseRecord(exerciseID: id, name: id, kind: kind, muscles: [], sets: sets.map { SetRecord(weightKg: $0.0, reps: $0.1, restedSeconds: rest) }, variant: variant)
    }
    @Test func comparesEachExerciseWithItsOwnLastTime() throws {
        let history = [
            SessionRecord(date: ago(3), exercises: [lift("a", [(60, 10)]), lift("d", [(40, 10)])]),
            SessionRecord(date: ago(9), exercises: [lift("a", [(90, 10)]), lift("b", [(50, 10)]), lift("c", [(30, 12)]), lift("e", [(20, 10)], variant: "X")]),
            SessionRecord(date: now.addingTimeInterval(86_400), exercises: [lift("b", [(500, 10)])])]
        let today = SessionRecord(date: now, exercises: [lift("a", [(62.5, 10)]), lift("b", [(50, 8)]), lift("c", [(30, 12)]), lift("d", [(45, 7)]), lift("e", [(20, 10)], variant: "Y"), lift("a", [(20, 5)])])
        let review = SessionReview(today, history: history + [today])
        #expect(review.items.map(\.name) == ["a", "b", "c", "d", "e"])
        #expect(review.items.map { $0.change?.result } == [.better, .worse, .same, .unclear, nil])
        #expect(review.count(.better) == 1 && review.count(.worse) == 1 && review.count(.same) == 1 && review.count(.unclear) == 1 && review.firstTimes == 1)
        #expect(review.items[0].change?.old.weightKg == 60 && review.items[0].previousDate == ago(3) && review.items[4].previousDate == nil)
    }
    @Test func tirednessNeedsThreeSetsWithOneWeight() throws {
        let tired = try #require(SessionReview.fatigue(lift("a", [(60, 12), (60, 10), (60, 7)], rest: 60)))
        #expect(tired.reps == [12, 10, 7] && abs(tired.drop - 5.0 / 12) < 0.0001 && tired.suggestedRest == 105)
        #expect(SessionReview.fatigue(lift("a", [(60, 12), (50, 10), (40, 7)])) == nil && SessionReview.fatigue(lift("a", [(60, 12), (60, 6)])) == nil)
        #expect(SessionReview.fatigue(lift("a", [(60, 12), (60, 11), (60, 10)], rest: 60))?.suggestedRest == nil, "A small drop is normal")
        #expect(SessionReview.fatigue(lift("a", [(60, 12), (60, 10), (60, 6)]))?.suggestedRest == nil, "The rest wasn't timed")
        #expect(SessionReview.fatigue(lift("a", [(60, 12), (60, 10), (60, 6)], rest: 180))?.suggestedRest == nil, "It was long already")
        #expect(SessionReview.fatigue(lift("a", [(60, 8), (60, 9), (60, 10)], rest: 60))?.drop == 0)
    }
}
