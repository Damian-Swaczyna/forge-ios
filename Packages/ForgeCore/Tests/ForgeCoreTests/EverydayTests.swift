import Foundation
import Testing
@testable import ForgeCore

private let calendar: Calendar = {
    var c = Calendar(identifier: .iso8601)
    c.timeZone = TimeZone(identifier: "Europe/Warsaw")!
    return c
}()
private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: "\(text)T17:00:00Z")! }
private func lift(_ id: String, _ weight: Double, _ reps: Int = 8, sets: Int = 3) -> ExerciseRecord {
    let d = ExerciseCatalog.definition(id)!
    return ExerciseRecord(exerciseID: id, name: d.name, kind: d.kind, isPerSide: d.isPerSide, bodyweightFraction: d.bodyweightFraction, muscles: d.muscles,
                          sets: (0..<sets).map { _ in SetRecord(weightKg: weight, reps: reps) })
}
private let bench = "barbell-bench-press", legs = "leg-press"

@Suite struct WorkoutChoiceTests {
    private let days = ["A", "B", "C"].map { PlanDayRecord(name: $0, targets: [PlanTarget(exerciseID: bench, name: "Ławka")]) }

    @Test func everyDayOfThePlanCanBeChosenAndTheNextOneIsFirst() {
        let done = SessionRecord(date: date("2026-12-28"), exercises: [lift(bench, 60)])
        let choices = WorkoutChoice.all(days, sessions: [done], planned: [done.id: PlannedSession(dayID: days[0].id, dayName: "A", targets: [])], gaps: nil)
        #expect(choices.map(\.name) == ["B", "C", "A"] && choices.map(\.isNext) == [true, false, false])
    }
    @Test func aWorkoutForTheGapsComesLastAndAlsoWithoutAPlan() {
        let snapshot = AgentSnapshot(now: date("2027-01-01"), calendar: calendar, sessions: [SessionRecord(date: date("2026-12-28"), exercises: [lift(bench, 60)])])
        let gaps = AgentAnswers.missingWork(snapshot)
        let alone = WorkoutChoice.all([], sessions: snapshot.sessions, planned: [:], gaps: gaps)
        #expect(alone.count == 1 && alone[0].source == .gaps && alone[0].isNext && !alone[0].targets.isEmpty)
        #expect(WorkoutChoice.all(days, sessions: [], planned: [:], gaps: gaps).last?.source == .gaps)
        #expect(WorkoutChoice.all([], sessions: [], planned: [:], gaps: nil).isEmpty)
    }
    @Test func emptyDaysAreNotOffered() {
        let choices = WorkoutChoice.all(days + [PlanDayRecord(name: "Pusty", targets: [])], sessions: [], planned: [:], gaps: nil)
        #expect(choices.map(\.name) == ["A", "B", "C"])
    }
}

@Suite struct LighterWeekTests {
    private let now = date("2027-01-01")
    private func history(_ count: Int, _ weight: (Int) -> Double) -> AgentSnapshot {
        let sessions = (0..<count).map { n in SessionRecord(date: now.addingTimeInterval(-86_400 * Double(1 + (count - 1 - n) * 4)), exercises: [lift(bench, weight(n)), lift(legs, weight(n) * 2)]) }
        return AgentSnapshot(now: now, calendar: calendar, sessions: sessions, weeklyWorkoutGoal: 2)
    }
    @Test func itIsOfferedOnlyAfterManyWeeksWithoutProgress() throws {
        let still = history(14) { _ in 60 }
        let proposal = try #require(LighterWeek.proposal(still, last: nil))
        #expect(proposal.stuck.count == 2 && proposal.judged == 2 && proposal.weeks >= 6)
        #expect(LighterWeek.proposal(history(14) { 60 + Double($0) * 2.5 }, last: nil) == nil, "Growing needs no lighter week")
        #expect(LighterWeek.proposal(history(7) { _ in 60 }, last: nil) == nil, "Four weeks are too few")
        #expect(LighterWeek.proposal(still, last: now.addingTimeInterval(-20 * 86_400)) == nil && LighterWeek.proposal(still, last: now.addingTimeInterval(-50 * 86_400)) != nil)
    }
    @Test func itEndsByItselfAndHalvesTheSets() {
        #expect([1, 2, 3, 4, 5].map(LighterWeek.sets) == [1, 1, 2, 2, 3])
        #expect(LighterWeek.isActive(start: now, now: now) && LighterWeek.isActive(start: now, now: now.addingTimeInterval(6.9 * 86_400)))
        #expect(!LighterWeek.isActive(start: now, now: now.addingTimeInterval(7 * 86_400)) && !LighterWeek.isActive(start: nil, now: now))
    }
}

@Suite struct MonthSummaryTests {
    private func snapshot(goal: Int = 1) -> AgentSnapshot {
        let november = ["2026-11-03", "2026-11-10", "2026-11-17", "2026-11-24"], december = ["2026-12-01", "2026-12-08", "2026-12-15", "2026-12-22", "2026-12-29"]
        let sessions = november.map { SessionRecord(date: date($0), exercises: [lift(bench, 60), lift(legs, 100)]) } + december.map { SessionRecord(date: date($0), exercises: [lift(bench, 65), lift(legs, 100)]) }
        let weight = [("2026-12-02", 80.0), ("2026-12-12", 79.5), ("2026-12-20", 79), ("2026-12-30", 78.5)].map { TracedSample(date: date($0.0), value: $0.1, source: .manual) }
        return AgentSnapshot(now: date("2027-01-01"), calendar: calendar, sessions: sessions, weeklyWorkoutGoal: goal, weight: weight)
    }
    @Test func itSaysWhatGrewAndWhatStands() throws {
        let s = snapshot(), month = MonthSummary.suggestedMonth(s)
        #expect(calendar.component(.month, from: month) == 12)
        let summary = try #require(MonthSummary(s, month: month))
        #expect(summary.now.workouts == 5 && summary.before.workouts == 4 && !summary.isRunning)
        #expect(summary.growing.map(\.id) == ["\(bench)|"] && summary.standing.map(\.id) == ["\(legs)|"])
        #expect(abs((summary.growing.first?.change ?? 0) - 5.0 / 60) < 0.001)
        #expect((summary.weightChange ?? 0) < 0)
        #expect(!summary.improvement.hasPrefix("Regularność"))
    }
    @Test func comingAtAllMattersMost() throws {
        let s = snapshot(goal: 3)
        #expect(try #require(MonthSummary(s, month: date("2026-12-10"))).improvement.hasPrefix("Regularność"))
        let january = try #require(MonthSummary(s, month: s.now))
        #expect(january.isRunning && january.now.workouts == 0 && january.growing.isEmpty)
    }
    @Test func theHeadlineOnlySaysWhatIsKnown() {
        #expect(ProgressHeadline.text(AgentSnapshot(now: date("2027-01-01"), calendar: calendar)).hasPrefix("Zapisz kilka"))
        let text = ProgressHeadline.text(snapshot())
        #expect(text.contains("ćwicze") && text.contains("masa −") && text.hasSuffix("."))
    }
}

@Suite struct FoodSetTests {
    @Test func theSameNameReplacesTheOldSet() {
        var list: [FoodSet] = []
        let oats = FoodSet.Item(name: "Owsianka", amount: 60, unit: "g", macros: Macros(kcal: 220, protein: 8))
        FoodSet.add(FoodSet(name: "Moje śniadanie", meal: "Śniadanie", items: [oats]), to: &list)
        let id = list[0].id
        FoodSet.add(FoodSet(name: "moje śniadanie", meal: "Śniadanie", items: [oats, oats]), to: &list)
        #expect(list.count == 1 && list[0].id == id && list[0].total.kcal == 440)
    }
    @Test func namesFollowPolish() {
        #expect(["Śniadanie", "Obiad", "Kolacja", "Po treningu"].map(FoodSet.suggestedName) == ["Moje śniadanie", "Mój obiad", "Moja kolacja", "Po treningu"])
    }
}

@Suite struct WidgetBoardTests {
    @Test func aNewWeekStartsAtZeroByItself() {
        let board = WidgetBoard(next: "A", weeklyGoal: 2, workouts: [date("2026-12-28"), date("2026-12-31"), date("2026-12-22")])
        #expect(board.count(inWeekOf: date("2027-01-01"), calendar: calendar) == 2 && board.count(inWeekOf: date("2027-01-04"), calendar: calendar) == 0)
        #expect(board.days(ofWeekOf: date("2027-01-01"), calendar: calendar).map(\.isDone) == [true, false, false, true, false, false, false])
    }
    @Test func theSharedFolderIsReadFromTheSignature() {
        let plist = "junk<?xml version=\"1.0\"?><plist version=\"1.0\"><dict><key>Entitlements</key><dict><key>com.apple.security.application-groups</key><array><string>group.x.TEAM</string></array></dict></dict></plist>junk"
        #expect(WidgetBoardStore.groups(in: Data(plist.utf8)) == ["group.x.TEAM"] && WidgetBoardStore.groups(in: Data("nothing".utf8)).isEmpty)
    }
}
