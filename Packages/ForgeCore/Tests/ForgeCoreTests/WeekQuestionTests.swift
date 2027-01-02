import Foundation
import Testing
@testable import ForgeCore

private let calendar: Calendar = {
    var c = Calendar(identifier: .iso8601)
    c.timeZone = TimeZone(identifier: "Europe/Warsaw")!
    return c
}()
private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: "\(text)T17:00:00Z")! }
private func session(_ day: String, _ parts: (String, Int, Int)..., rpe: Double? = nil) -> SessionRecord {
    SessionRecord(date: date(day), exercises: parts.map { part in
        let d = ExerciseCatalog.definition(part.0)!
        return ExerciseRecord(exerciseID: part.0, name: d.name, kind: d.kind, muscles: d.muscles, sets: (0..<part.1).map { _ in SetRecord(weightKg: 50, reps: part.2, rpe: rpe) })
    })
}
private let now = date("2026-12-30")
private let press = "machine-chest-press"

@Suite struct WeekQuestionTests {
    private func snapshot(_ sessions: [SessionRecord], plan: [PlanDayRecord] = []) -> AgentSnapshot {
        AgentSnapshot(now: now, calendar: calendar, sessions: sessions, weeklyWorkoutGoal: 2, plan: plan)
    }
    private let growing = [session("2026-12-22", (press, 4, 10), ("leg-press", 4, 10)), session("2026-12-26", (press, 4, 11), ("leg-press", 4, 10)), session("2026-12-29", (press, 4, 12), ("leg-press", 4, 10))]
    private let day = PlanDayRecord(name: "Trening A", targets: ["triceps-pushdown", "lateral-raise", "barbell-curl", press, "lat-pulldown", "leg-press", "pec-fly-machine"].map { PlanTarget(exerciseID: $0, name: ExerciseCatalog.definition($0)!.name, sets: 4) })

    @Test func theSevenQuestionsOfTheBriefAreUnderstood() {
        let known = ExerciseCatalog.all.map { AgentAnswers.KnownExercise(id: $0.id, name: $0.name) }
        func route(_ text: String) -> AgentAnswers.Route { AgentAnswers.route(text, exercises: known) }
        #expect(route("Które mięśnie trenowałem najmniej w tym tygodniu?") == .question(.weekLeast, exerciseID: nil))
        #expect(route("Czy mój trening był wystarczający?") == .question(.wasEnough, exerciseID: nil))
        #expect(route("Co powinienem poprawić w następnym tygodniu?") == .question(.nextWeek, exerciseID: nil))
        #expect(route("Czy robię postępy w klatce piersiowej?") == .question(.partProgress, exerciseID: "chest"))
        #expect(route("Co mogę skrócić, gdy mam mało czasu?") == .question(.shorten, exerciseID: nil))
        #expect(route("Jak zmodyfikować dzisiejszy trening?") == .question(.modifyToday, exerciseID: nil))
        #expect(route("Czy moje wyniki wskazują na stagnację?") == .question(.stagnation, exerciseID: nil))
        #expect(route("Jak zmodyfikować trening, gdy boli mnie bark?") == .medical)
        #expect(AgentAnswers.answer(.medical, text: "x", snapshot([])).summary.contains("Coś mnie boli"))
    }
    @Test(arguments: [AgentQuestion.weekLeast, .wasEnough, .nextWeek, .partProgress, .shorten, .modifyToday, .stagnation]) func withoutDataItSaysSo(_ question: AgentQuestion) {
        let a = AgentAnswers.answer(question, snapshot([]))
        #expect(!a.isAnswered && !a.summary.isEmpty && !a.missing.isEmpty && !a.title.isEmpty)
    }
    @Test func theRunningWeekIsNotJudgedAsFinished() {
        let a = AgentAnswers.answer(.weekLeast, snapshot(growing))
        #expect(a.isAnswered && a.summary.contains("3 z 7 dni") && !a.summary.contains("klatka"))
        // Wednesday with one workout out of two: the advice comes from the last full week.
        #expect(AgentAnswers.answer(.nextWeek, snapshot(growing)).insights.first!.reason.hasPrefix("Poprzedni tydzień"))
    }
    @Test func theLastWorkoutIsSeenWithinItsWeek() {
        let a = AgentAnswers.answer(.wasEnough, snapshot(growing))
        #expect(a.summary.contains("8 serii roboczych") && a.summary.contains("1 trening z celu 2") && a.missing.contains { $0.contains("RPE") })
    }
    @Test func aPartIsJudgedByItsOwnExercises() {
        let s = snapshot(growing)
        #expect(AgentAnswers.answer(.partProgress, exerciseID: "chest", s).summary.hasPrefix("Tak"))
        #expect(AgentAnswers.answer(.partProgress, exerciseID: "legs", s).summary.hasPrefix("Na razie nie"))
        #expect(!AgentAnswers.answer(.partProgress, exerciseID: "back", s).isAnswered)
    }
    @Test func stagnationIsNotReadFromShortHistories() {
        #expect(AgentAnswers.answer(.stagnation, snapshot(growing)).summary.hasPrefix("Nie widać"))
        let flat = ["2026-12-01", "2026-12-08", "2026-12-15", "2026-12-22", "2026-12-29"].map { session($0, (press, 3, 10), ("leg-press", 3, 10)) }
        #expect(AgentAnswers.answer(.stagnation, snapshot(flat)).summary.hasPrefix("Tak"))
    }
    @Test func shorteningNamesWhatGoesAndWhy() {
        let a = AgentAnswers.answer(.shorten, snapshot(growing, plan: [day]))
        #expect(a.isAnswered && a.summary.contains("45 min") && !a.insights.isEmpty && a.insights.allSatisfy { !$0.reason.isEmpty })
        #expect(!a.summary.contains(ExerciseCatalog.definition(press)!.name))
    }
    @Test func todaysChangesFollowTheLastDays() {
        let a = AgentAnswers.answer(.modifyToday, snapshot(growing, plan: [day]))
        #expect(a.summary.contains("dzisiaj lub wczoraj") && a.exercises.count == day.targets.count)
    }
    @Test func ownGoalsReachTheAgent() {
        var s = snapshot(growing)
        s.ownMuscleGoals = ["lats": 1]
        #expect(s.muscleGoals[.lats] == 1 && s.muscleGoals[.chest] == 10)
    }
}
