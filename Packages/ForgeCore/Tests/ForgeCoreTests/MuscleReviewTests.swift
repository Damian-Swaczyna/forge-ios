import Foundation
import Testing
@testable import ForgeCore

private let calendar: Calendar = {
    var c = Calendar(identifier: .iso8601)
    c.timeZone = TimeZone(identifier: "Europe/Warsaw")!
    return c
}()
private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: "\(text)T17:00:00Z")! }
private func record(_ id: String, _ sets: [SetRecord], variant: String = "") -> ExerciseRecord {
    let d = ExerciseCatalog.definition(id)!
    return ExerciseRecord(exerciseID: id, name: d.name, kind: d.kind, isPerSide: d.isPerSide, bodyweightFraction: d.bodyweightFraction, muscles: d.muscles, sets: sets, variant: variant)
}
private func session(_ day: String, _ parts: (String, Int)..., rpe: Double? = nil) -> SessionRecord {
    SessionRecord(date: date(day), exercises: parts.map { part in record(part.0, (0..<part.1).map { _ in SetRecord(weightKg: 50, reps: 10, rpe: rpe) }) })
}

@Suite struct MuscleReviewTests {
    // A Wednesday.
    private let now = date("2026-12-30")
    private func review(_ period: ReviewPeriod, _ sessions: [SessionRecord], goals: MuscleGoals = .init(), now: Date? = nil) -> MuscleReview {
        MuscleReview(period, sessions: sessions, now: now ?? self.now, calendar: calendar, goals: goals)
    }
    private var week: ReviewPeriod { .week(0, now: now, calendar: calendar) }
    private var last: ReviewPeriod { .week(1, now: now, calendar: calendar) }

    @Test func directAndHelpingSetsAreKeptApart() {
        let r = review(last, [session("2026-12-22", ("machine-chest-press", 4), ("triceps-pushdown", 3)), session("2026-12-25", ("pec-fly-machine", 3))])
        #expect(r[.chest].directSets == 7 && r[.chest].indirectSets == 0 && r[.chest].workouts == 2 && r[.chest].estimatedSets == 7)
        #expect(r[.triceps].directSets == 3 && r[.triceps].indirectSets == 4 && r[.triceps].estimatedSets == 5)
        // Real sets are counted once, although one set trains several muscles.
        #expect(r.workingSets == 10 && r.workouts == 2 && !r.isRunning && r.weeks == 1)
        #expect(r[.chest].level == .part && r[.triceps].level == .part && r[.quads].level == .none && r[.chest].daysSince == 5)
    }
    @Test func cardioWarmUpsAndOpenSetsDoNotCount() {
        let run = SessionRecord(date: date("2026-12-23"), exercises: [record("treadmill-run", [SetRecord(seconds: 1800)])])
        let warm = SessionRecord(date: date("2026-12-24"), exercises: [record("leg-press", [SetRecord(weightKg: 50, reps: 10, isWarmup: true), SetRecord(weightKg: 90, reps: 10, isCompleted: false)])])
        let r = review(last, [run, warm])
        #expect(r.isEmpty && r.workouts == 0 && r.gap != nil && r.reading == r.gap)
    }
    @Test func ownGoalsDecideTheLevel() {
        let s = [session("2026-12-22", ("barbell-curl", 4), ("machine-chest-press", 4))]
        let r = review(last, s, goals: MuscleGoals(usual: 10, own: ["biceps": 4, "chest": 20]))
        #expect(r[.biceps].level == .well && r[.chest].level == .little && r.major(.well).map(\.muscle) == [.biceps])
        #expect(MuscleGoals(usual: 8, own: ["biceps": 0, "chest": .nan])[.biceps] == 8 && MuscleGoals(usual: 8, own: ["chest": .nan])[.chest] == 8)
        let light = MuscleHighlighter().byVolume(r.loads, goals: MuscleGoals(usual: 10, own: ["biceps": 4, "chest": 20]), weeks: r.weeks)
        #expect(light[.biceps] == 1 && light[.chest]! < 0.5 && light[.quads] == nil)
    }
    @Test func aRunningWeekIsNotAFinishedOne() {
        let r = review(week, [session("2026-12-28", ("machine-chest-press", 4)), session("2026-12-22", ("leg-press", 4))])
        #expect(r.isRunning && r.elapsedDays == 3 && r.days == 7 && r.gap!.contains("3 dni z 7"))
        #expect(r.title(.none) == "Jeszcze bez pracy" && !r.reading.contains("Pominięte"))
        #expect(review(last, [session("2026-12-22", ("leg-press", 4))]).reading.contains("Pominięte"))
        // On Sunday the week is full.
        #expect(!review(.week(0, now: date("2027-01-03"), calendar: calendar), [session("2026-12-28", ("machine-chest-press", 4))], now: date("2027-01-03")).isRunning)
    }
    @Test func aRunningWeekMeetsTheSameDaysOfTheLastOne() throws {
        let sessions = [session("2026-12-28", ("machine-chest-press", 4)), session("2026-12-22", ("machine-chest-press", 4)), session("2026-12-26", ("machine-chest-press", 4))]
        let cut = last.cut(to: week, now: now, calendar: calendar)
        #expect(cut.days(calendar) == 3)
        let fair = try #require(MuscleChange.list(review(week, sessions), before: review(cut, sessions))).first { $0.muscle == .chest }!
        #expect(fair.direction == .same && fair.now == 4 && fair.before == 4)
        #expect(last.cut(to: .week(2, now: now, calendar: calendar), now: now, calendar: calendar) == last)
        #expect(MuscleChange.list(review(week, sessions), before: review(.week(5, now: now, calendar: calendar), sessions)) == nil, "Nothing to compare with")
    }
    @Test func periodsOfDifferentLengthAreComparedPerWeek() throws {
        let sessions = ["2026-11-10", "2026-11-17", "2026-11-24", "2026-12-08", "2026-12-15", "2026-12-22", "2026-12-29"].map { session($0, ("leg-press", 4)) }
        let month = review(.fourWeeks(now: now, calendar: calendar), sessions), one = review(last, sessions)
        #expect(month.weeks == 4 && month[.quads].directSets == 16 && month[.quads].goal == 40)
        let change = try #require(MuscleChange.list(one, before: month)).first { $0.muscle == .quads }!
        #expect(change.now == 4 && change.before == 4)
        #expect(MuscleChange(muscle: .quads, now: 10, before: 9).direction == .same && MuscleChange(muscle: .quads, now: 10, before: 7).direction == .up && MuscleChange(muscle: .quads, now: 0, before: 3).direction == .down)
    }
    @Test func aHistoryThatStartsLateIsSaid() {
        let r = review(.fourWeeks(now: now, calendar: calendar), [session("2026-12-22", ("leg-press", 4))])
        #expect(r.startsLate && r.weeks < 2 && r.gap!.contains("Historia"))
        #expect(ReviewPeriod.choices([session("2026-12-22", ("leg-press", 4))], now: now, calendar: calendar).map(\.title) == ["Ten tydzień", "Poprzedni tydzień", "Ostatnie 4 tygodnie"])
    }
    @Test func effortNeedsHalfOfTheSets() {
        let full = session("2026-12-22", ("leg-press", 4), rpe: 8)
        #expect(review(last, [full])[.quads].rpe == 8)
        #expect(review(last, [full, session("2026-12-24", ("leg-press", 5))])[.quads].rpe == nil)
    }
    @Test func clockChangesDontMoveDays() {
        // The last week of October 2026 has an extra hour.
        let october = date("2026-10-27"), r = ReviewPeriod.week(1, now: october, calendar: calendar)
        #expect(r.days(calendar) == 7 && ReviewPeriod.fourWeeks(now: october, calendar: calendar).days(calendar) == 28)
    }
}

@Suite struct ExerciseProgressTests {
    private let id = "machine-chest-press", now = date("2026-12-30")
    /// Every fourth day, the last one two days ago.
    private func history(_ results: [(Double, Int, Double?)], sets: [Int]? = nil, every: Int = 4, until: Int = 2, variant: String = "") -> [SessionRecord] {
        results.enumerated().map { n, r in
            SessionRecord(date: now.addingTimeInterval(-86_400 * Double(until + (results.count - 1 - n) * every)),
                          exercises: [record(id, (0..<(sets?[n] ?? 3)).map { _ in SetRecord(weightKg: r.0, reps: r.1, rpe: r.2) }, variant: variant)])
        }
    }
    private func progress(_ sessions: [SessionRecord]) -> ExerciseProgress? {
        let s = AgentSnapshot(now: now, calendar: calendar, sessions: sessions)
        return ExerciseProgress(id, sessions: sessions, now: now, calendar: calendar, step: AgentAnswers.step(id, s))
    }

    @Test func moreRepetitionsWithTheSameWeightAreProgress() throws {
        let p = try #require(progress(history([(55, 12, nil), (55, 13, nil), (55, 14, nil)])))
        #expect(p.verdict == .progress && p.isStable == true && p.gains == ["powtórzenia z 12 do 14 przy tym samym ciężarze (55 kg)"])
        #expect(p.advice == .raise && p.adviceText.contains("57") && p.adviceText.contains("bliska upadku"), "\(p.adviceText)")
    }
    @Test func moreWeightForFarFewerRepetitionsIsNotSimplyBetter() throws {
        let p = try #require(progress(history([(55, 14, nil), (55, 14, nil), (70, 5, nil)])))
        #expect(p.verdict == .mixed && p.advice != .raise && p.summary.contains("nie musi"), "\(p.summary)")
        let better = try #require(progress(history([(60, 8, nil), (60, 8, nil), (65, 7, nil)])))
        #expect(better.verdict == .progress && better.summary.contains("szacowana"))
    }
    @Test func oneOrTwoWorkoutsDecideNothing() throws {
        for count in 1...2 { #expect(try #require(progress(history(Array(repeating: (55, 12, 8), count: count)))).verdict == .tooLittle) }
        #expect(progress([]) == nil)
    }
    @Test func effortMatters() throws {
        let easier = try #require(progress(history([(55, 12, 9.5), (55, 12, 9), (55, 12, 8)])))
        #expect(easier.verdict == .progress && easier.gains.first!.hasPrefix("wysiłek") && easier.adviceText.contains("zapas"))
        let hard = try #require(progress(history([(55, 12, 9), (55, 13, 9), (55, 14, 10)])))
        #expect(hard.verdict == .progress && hard.advice == .stay, "At the limit the weight stays")
        let nine = try #require(progress(history([(55, 12, 8), (55, 13, 8), (55, 14, 9)])))
        #expect(nine.advice == .raise && nine.adviceText.contains("najmniejszy krok"))
    }
    @Test func standstillNeedsTimeAndWorkouts() throws {
        let short = try #require(progress(history(Array(repeating: (55, 10, 8), count: 4))))
        #expect(short.verdict == .steady, "Twelve days are too short")
        let long = try #require(progress(history(Array(repeating: (55, 10, 8), count: 5), every: 7)))
        #expect(long.verdict == .stagnation && long.advice == .change)
        #expect(try #require(progress(history([(55, 10, 8), (55, 11, 8), (55, 11, 8), (55, 11, 8), (55, 11, 8)], every: 7))).verdict != .stagnation)
    }
    @Test func aFallIsSaidWithoutDrama() throws {
        let p = try #require(progress(history([(55, 12, 8), (55, 12, 8), (55, 10, 8)])))
        #expect(p.verdict == .drop && p.isStable == nil && p.summary.contains("nie przesądza"))
        let shaky = try #require(progress(history([(55, 12, 8), (55, 10, 8), (55, 13, 8)])))
        #expect(shaky.verdict == .progress && shaky.isStable == false)
    }
    @Test func moreSetsAreNamedButNotProgressByThemselves() throws {
        let p = try #require(progress(history([(55, 10, 8), (55, 10, 8), (55, 10, 8)], sets: [3, 3, 4])))
        #expect(p.verdict == .steady && p.gains == ["serie robocze z 3 do 4"])
    }
    @Test func machinesAndBreaksAreKeptApart() throws {
        let other = history([(80, 12, 8), (80, 12, 8)], until: 30, variant: "Technogym"), own = history([(50, 10, 8), (50, 11, 8), (50, 12, 8)])
        let p = try #require(progress(other + own))
        #expect(p.points.count == 3 && p.verdict == .progress && p.notes.contains { $0.contains("innych maszyn") })
        let back = try #require(progress(history([(60, 12, 8), (60, 12, 8), (60, 12, 8)], until: 60) + history([(50, 10, 8)])))
        #expect(back.verdict == .tooLittle && back.notes.contains { $0.contains("przerwy") })
        #expect(try #require(progress(history([(60, 12, 8), (60, 12, 8), (60, 12, 8)], until: 30))).verdict == .paused)
        #expect(try #require(progress(history([(55, 10, 8), (55, 11, 8), (55, 12, 8)], every: 14))).notes.contains { $0.contains("14 dni") })
    }
    @Test func helpFromAMachineGoesTheOtherWay() throws {
        let sessions = [40.0, 35, 30].enumerated().map { n, kg in SessionRecord(date: now.addingTimeInterval(-86_400 * Double(2 + (2 - n) * 4)), exercises: [record("assisted-pull-up", [SetRecord(weightKg: kg, reps: 8)])]) }
        let p = try #require(ExerciseProgress("assisted-pull-up", sessions: sessions, now: now, calendar: calendar))
        #expect(p.verdict == .progress && p.gains.first!.hasPrefix("pomoc maszyny z 40"), "\(p.summary)")
        #expect(!p.summary.contains("powt.."))
        let run = SessionRecord(date: now, exercises: [record("treadmill-run", [SetRecord(seconds: 900)])])
        #expect(ExerciseProgress("treadmill-run", sessions: [run], now: now, calendar: calendar) == nil)
    }
}
