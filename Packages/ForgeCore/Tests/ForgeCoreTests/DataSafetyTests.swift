import Foundation
import Testing
@testable import ForgeCore

/// Version 0.6.1: backup reminders, sets above 12 repetitions, and steps of the weight.
private let now = Date(timeIntervalSince1970: 1_780_000_000)
private var calendar: Calendar { var c = Calendar(identifier: .iso8601); c.timeZone = .gmt; return c }
private func ago(_ days: Double) -> Date { now.addingTimeInterval(-86_400 * days) }
private func exercise(_ sets: [(Double, Int)], on machine: String = "", kind: ExerciseKind = .weighted) -> ExerciseRecord {
    ExerciseRecord(exerciseID: "row", name: "Wiosłowanie", kind: kind, bodyweightFraction: kind == .assisted ? 1 : 0, muscles: [.init(.lats, .primary)], sets: sets.map { SetRecord(weightKg: $0.0, reps: $0.1) }, variant: machine)
}
/// One workout every three days, the last one two days ago.
private func history(_ results: [ExerciseRecord]) -> [SessionRecord] {
    results.enumerated().map { SessionRecord(date: ago(2 + 3 * Double(results.count - 1 - $0)), exercises: [$1]) }
}

@Suite struct BackupReminderTests {
    private func notice(_ workouts: [Double] = [30, 20, 10], last: Double? = nil, snoozed: Double? = nil, _ every: BackupFrequency = .weekly, at time: Date = now) -> Date? {
        BackupReminder.nextNotice(workouts: workouts.map(ago), last: last.map(ago), snoozedUntil: snoozed.map { now.addingTimeInterval($0 * 86_400) }, every: every, now: time, calendar: calendar)
    }

    @Test func theCardFollowsTheChosenFrequency() {
        func isDue(_ last: Double, _ every: BackupFrequency) -> Bool { BackupReminder.isDue(workouts: 3, last: ago(last), snoozedUntil: nil, every: every, now: now) }
        #expect(isDue(7, .weekly) && !isDue(6.9, .weekly) && !isDue(13, .biweekly) && isDue(14, .biweekly) && !isDue(29, .monthly) && isDue(30, .monthly))
    }

    @Test func oneNoticeInTheEvening() throws {
        let date = try #require(notice(last: 2))
        #expect(calendar.component(.hour, from: date) == 18 && date > now)
        // At least a week after the copy and less than a day more, so the card is there when the notification comes.
        #expect(date.timeIntervalSince(ago(2)) >= 7 * 86_400 && date.timeIntervalSince(ago(2)) < 8 * 86_400)
        #expect(BackupReminder.isDue(workouts: 3, last: ago(2), snoozedUntil: nil, every: .weekly, now: date))
        #expect(notice([5, 4], last: nil) == nil)
    }

    @Test func openingTheAppDoesNotMoveIt() throws {
        let date = try #require(notice(last: 2))
        for hours in stride(from: 1.0, to: 100, by: 9) { #expect(notice(last: 2, at: now.addingTimeInterval(hours * 3600)) == date) }
        // Ignored: the next one comes a whole period later, not at the next launch.
        #expect(notice(last: 2, at: date.addingTimeInterval(60)) == date.addingTimeInterval(7 * 86_400))
    }

    @Test func withoutACopyOrAfterSnoozing() throws {
        #expect(try #require(notice(last: nil)) > now)
        #expect(try #require(notice(last: 20, snoozed: 7)) >= now.addingTimeInterval(7 * 86_400))
        #expect(try #require(notice(last: -3)) > now, "A copy from the future must not silence it")
        #expect(notice([4000, 3999, 3998], last: nil) != nil)
    }
}

@Suite struct LongSetTests {
    @Test func moreRepsWithTheSameWeightAreBetter() {
        #expect(StrengthAnalytics.compare(exercise([(40, 15)]), exercise([(40, 17)]))?.result == .better)
        #expect(StrengthAnalytics.compare(exercise([(40, 17)]), exercise([(40, 15)]))?.result == .worse)
        #expect(StrengthAnalytics.compare(exercise([(40, 15), (40, 13)]), exercise([(40, 15)]))?.result == .same)
        #expect(StrengthAnalytics.compare(exercise([(40, 15)]), exercise([(45, 15)]))?.result == .better)
        // Heavier but shorter needs a formula, and there is none for long sets.
        #expect(StrengthAnalytics.compare(exercise([(40, 20)]), exercise([(50, 13)]))?.result == .unclear)
        // A heavier set on top hides nothing, and lighter sets afterwards decide nothing.
        #expect(StrengthAnalytics.compare(exercise([(40, 15)]), exercise([(50, 5), (40, 17)]))?.new.reps == 17)
        #expect(StrengthAnalytics.compare(exercise([(45, 12), (40, 15)]), exercise([(45, 13), (40, 12)]))?.result == .better)
        #expect(StrengthAnalytics.compare(exercise([(30, 10)], kind: .assisted), exercise([(20, 10)], kind: .assisted))?.result == .better)
    }

    @Test func differentThingsAreNeverCompared() {
        #expect(StrengthAnalytics.compare(exercise([(40, 15)], on: "A"), exercise([(40, 17)], on: "B")) == nil)
        #expect(StrengthAnalytics.compare(exercise([(40, 15)]), exercise([(40, 17)], kind: .assisted)) == nil)
        #expect(StrengthAnalytics.compare(exercise([]), exercise([(40, 17)])) == nil)
        let sessions = history([exercise([(40, 15)], on: "A"), exercise([(40, 30)], on: "B"), exercise([(40, 17)], on: "A")])
        #expect(StrengthAnalytics.repsAtWeights(exerciseID: "row", variant: "A", sessions: sessions).map { $0.points.map(\.value) } == [[15, 17]])
        #expect(StrengthAnalytics.repsAtWeights(exerciseID: "row", variant: "", sessions: sessions).isEmpty)
    }

    @Test func theLastTwoWorkouts() throws {
        func last(_ e: [ExerciseRecord], _ variant: String = "") -> StrengthAnalytics.LastChange? { StrengthAnalytics.lastChange(exerciseID: "row", variant: variant, sessions: history(e)) }
        let better = try #require(last([exercise([(40, 20)]), exercise([(40, 15), (30, 20)]), exercise([(40, 17), (30, 20)])]))
        #expect(better.result == .better && better.old.reps == 15 && better.new.reps == 17 && better.new.weightKg == 40)
        #expect(last([exercise([(40, 17)])]) == nil)
        #expect(last([exercise([(40, 15)], on: "A"), exercise([(40, 17)], on: "B")], "B") == nil, "Another machine is no comparison")
        #expect(last([exercise([(40, 15)]), exercise([(40, 17)], kind: .assisted)]) == nil)
    }

    @Test func theChartSaysWhatItLeavesOut() {
        let sessions = history([exercise([(40, 15), (40, 13)]), exercise([(40, 15), (40, 12)]), exercise([(40, 16)], on: "A")])
        #expect(StrengthAnalytics.workoutsWithoutEstimate(exerciseID: "row", variant: "", sessions: sessions) == 1)
    }

    @Test func eachWeightHasItsOwnSeries() {
        let sessions = history([exercise([(40, 15), (40, 14)]), exercise([(40, 16), (45, 13)]), exercise([(45, 14)]), exercise([(40, 17)])])
        let series = StrengthAnalytics.repsAtWeights(exerciseID: "row", variant: "", sessions: sessions)
        #expect(series.map(\.weightKg) == [40, 45] && series[0].points.map(\.value) == [15, 16, 17] && series[1].points.map(\.value) == [13, 14])
        // Pounds stored as kilograms.
        let lb = WeightUnit.lb.toKg(90)
        #expect(StrengthAnalytics.repsAtWeights(exerciseID: "row", variant: "", sessions: history([exercise([(lb, 15)]), exercise([(lb + 0.000001, 16)])])).count == 1)
    }

    @Test func theChartIsNotEmpty() {
        func metric(_ e: [ExerciseRecord], _ variant: String = "") -> StrengthMetric { StrengthAnalytics.suggestedMetric(kind: .weighted, bodyweightFraction: 0, exerciseID: "row", variant: variant, sessions: history(e)) }
        #expect(metric([exercise([(40, 15)]), exercise([(40, 17)])]) == .repsAtWeight)
        #expect(metric([exercise([(40, 15)])]) == .repsAtWeight)
        #expect(metric([exercise([(40, 10)]), exercise([(42.5, 10)])]) == .estimatedOneRepMax)
        // One short set long ago must not hide the rest.
        #expect(metric([exercise([(40, 10)]), exercise([(40, 15)]), exercise([(40, 16)]), exercise([(40, 17)])]) == .repsAtWeight)
        #expect(metric([]) == .estimatedOneRepMax)
        #expect(StrengthAnalytics.suggestedMetric(kind: .timed, bodyweightFraction: 0, exerciseID: "row", variant: "", sessions: []) == .longestHold)
        // The estimate itself stays as it was.
        #expect(StrengthAnalytics.estimatedOneRepMax(loadKg: 40, reps: 13) == nil && StrengthAnalytics.best(.repsAtWeight, exercise([(40, 15)]), bodyweightKg: nil) == nil)
    }

    private func trend(_ e: [ExerciseRecord]) -> StrengthTrend? { StrengthTrend("row", in: AgentSnapshot(now: now, calendar: calendar, sessions: history(e))) }

    @Test func theAssistantSeesLongSets() throws {
        let growing = try #require(trend((0..<8).map { exercise([(40, 14 + $0 / 2)]) }))
        #expect(growing.metric == .repsAtWeight && growing.weightKg == 40 && growing.status == .growing)
        let s = AgentSnapshot(now: now, calendar: calendar, sessions: history((0..<8).map { exercise([(40, 14 + $0 / 2)]) }))
        let insight = TrainingAnalyst.insight(growing, s)
        #expect(insight.title.contains("wynik rośnie") && insight.evidence.allSatisfy { $0.nature == .calculated && $0.metric.contains("40 kg") && $0.unit == "powt." } && insight.limitations.contains { $0.contains("niewiarygodny") })
        #expect(trend((0..<8).map { _ in exercise([(40, 15)]) })?.status == .stalled)
        #expect(trend((0..<5).map { exercise([(40, 14 + $0)]) })?.status == .unclear)
        #expect(trend((0..<8).map { exercise([(40 + 2.5 * Double($0), 15)]) })?.status == .unclear, "Every time another weight, so nothing to compare")
    }

    @Test func aLighterSetAfterAHeavierOneIsNoLoss() {
        // 40 kg was the main weight, now it follows 50 kg.
        let e = (0..<6).map { _ in exercise([(40, 18)]) } + (0..<3).map { _ in exercise([(50, 14), (40, 13)]) }
        #expect(trend(e)?.status == .unclear)
    }

    @Test func shortSetsKeepTheEstimate() {
        let t = trend((0..<8).map { exercise([(40 + 2.5 * Double($0), 8), (30, 15)]) })
        #expect(t?.metric == .estimatedOneRepMax && t?.weightKg == nil && t?.status == .growing)
    }

    @Test func statisticsShowRepsWhereThereIsNoEstimate() throws {
        let long = TrainingStatistics(sessions: history([15, 15, 16, 17, 17].map { exercise([(40, $0)]) }), calendar: calendar)
        let gain = try #require(long.repGains.first)
        #expect(long.gains.isEmpty && gain.weightKg == 40 && gain.firstReps == 15 && gain.lastReps == 17 && gain.change == 2 && gain.sessions == 5)
        let short = TrainingStatistics(sessions: history([10, 10, 11, 12].map { exercise([(40, $0)]) }), calendar: calendar)
        #expect(short.repGains.isEmpty && short.gains.count == 1)
        #expect(TrainingStatistics(sessions: history([15, 16, 17].map { exercise([(40, $0)]) }), calendar: calendar).repGains.isEmpty)
        let mixed = TrainingStatistics(sessions: history((0..<8).map { exercise([($0 % 2 == 0 ? 40 : 80, 15)], on: $0 % 2 == 0 ? "A" : "B") }), calendar: calendar)
        #expect(Set(mixed.repGains.map(\.id)) == ["row|A", "row|B"] && mixed.repGains.allSatisfy { $0.change == 0 })
    }
}

@Suite struct WeightStepTests {
    private func next(_ sets: [(Double, Int)], step: Double?, kind: ExerciseKind = .weighted, days: Int? = nil, history: [ExerciseRecord] = [], unit: WeightUnit = .kg) -> NextStep? {
        Coach.nextStep(for: exercise(sets, kind: kind), previous: nil, unit: unit, daysSince: days, history: history, machineStep: step)
    }

    @Test func theStepOfTheMachineIsUsed() {
        for step in [1.25, 2.5, 5, 10] { #expect(next([(40, 12)], step: step)?.weightKg == 40 + step) }
        #expect(next([(40, 12)], step: nil)?.weightKg == 42.5 && next([(40, 12)], step: 0)?.weightKg == 42.5)
        // It wins over what the history seems to say.
        let past = [exercise([(37.5, 12)]), exercise([(35, 12)]), exercise([(32.5, 12)])]
        #expect(next([(40, 12)], step: 10, history: past)?.weightKg == 50)
    }

    @Test func lighterWeightsCanBeSetToo() throws {
        let less = try #require(next([(70, 12)], step: 10, days: 40))
        #expect(less.action == .lighter && less.weightKg == 60)
        #expect(next([(47, 12)], step: 5, days: 40)?.weightKg == 42, "Counted from a weight that exists")
        #expect(next([(10, 12)], step: 10, days: 40)?.weightKg == 10, "Nothing lighter is left")
        #expect(next([(20, 12)], step: 7, kind: .assisted)?.weightKg == 13 && next([(5, 12)], step: 7, kind: .assisted)?.weightKg == 0)
    }

    @Test func anUnknownMachineIsNotTakenForKnown() {
        #expect(next([(48.4, 12)], step: nil)?.reason.contains("ustaw jej skok") == true)
        #expect(next([(48.4, 12)], step: 2.2).map { abs($0.weightKg - 50.6) < 0.001 && !$0.reason.contains("ustaw") } == true)
        #expect(next([(40, 12)], step: nil)?.reason.contains("ustaw") == false)
    }

    @Test func typedSteps() {
        #expect(WeightSteps.kg(5, .kg) == 5 && abs(WeightSteps.kg(10, .lb)! - WeightUnit.lb.toKg(10)) < 0.0001)
        #expect(WeightSteps.kg(0, .kg) == nil && WeightSteps.kg(-5, .kg) == nil && WeightSteps.kg(.nan, .kg) == nil && WeightSteps.kg(500, .kg) == nil)
        #expect(WeightSteps.key("row", "A") != WeightSteps.key("row", "B"))
    }

    @Test func theAssistantUsesItForItsMachineOnly() {
        var s = AgentSnapshot(now: now, calendar: calendar, sessions: history([exercise([(40, 12)], on: "A")]))
        s.weightSteps = [WeightSteps.key("row", "A"): 10]
        #expect(AgentAnswers.step("row", s)?.weightKg == 50)
        s.weightSteps = [WeightSteps.key("row", "B"): 10]
        #expect(AgentAnswers.step("row", s)?.weightKg == 42.5)
    }
}
