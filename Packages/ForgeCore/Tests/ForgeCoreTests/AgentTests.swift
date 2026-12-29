import Foundation
import Testing
@testable import ForgeCore

private let now = Date(timeIntervalSince1970: 1_780_000_000)
private let calendar: Calendar = { var c = Calendar(identifier: .iso8601); c.timeZone = .gmt; return c }()
private func ago(_ days: Double) -> Date { now.addingTimeInterval(-86_400 * days) }
private func record(_ id: String, _ weight: Double, _ reps: Int, sets: Int = 3, rpe: Double? = nil, variant: String = "", rest: Int? = nil) -> ExerciseRecord {
    let d = ExerciseCatalog.definition(id)!
    return ExerciseRecord(exerciseID: id, name: d.name, kind: d.kind, isPerSide: d.isPerSide, bodyweightFraction: d.bodyweightFraction, muscles: d.muscles,
                          sets: (0..<sets).map { _ in SetRecord(weightKg: weight, reps: reps, rpe: rpe, restedSeconds: rest) }, variant: variant)
}
private func session(_ daysAgo: Double, _ exercises: ExerciseRecord...) -> SessionRecord { SessionRecord(date: ago(daysAgo), exercises: exercises) }
private func snapshot(_ sessions: [SessionRecord] = [], goal: FitnessGoal = .recomposition, workouts: Int = 2) -> AgentSnapshot {
    AgentSnapshot(now: now, calendar: calendar, sessions: sessions, goal: goal, weeklyWorkoutGoal: workouts)
}
/// `count` workouts, every `gap` days, the last one two days ago.
private func history(_ count: Int, gap: Double = 4, _ make: (Int) -> ExerciseRecord) -> [SessionRecord] {
    (0..<count).map { session(2 + Double(count - 1 - $0) * gap, make($0)) }
}
private func samples(_ values: [(Double, Double)], _ source: DataSource = .manual) -> [TracedSample] { values.map { TracedSample(date: ago($0.0), value: $0.1, source: source) } }

@Suite struct ProvenanceTests {
    @Test func aSourceFollowsTheNumber() {
        let mixed = samples([(20, 82), (18, 82), (16, 82)]) + samples([(8, 81), (4, 81)], .appleHealth) + samples([(2, 81)])
        var s = snapshot()
        s.weight = mixed.sorted { $0.date < $1.date }
        let trend = BodyAnalyst.weight(s)!
        #expect(trend.evidence.allSatisfy { $0.inputs == [.manual, .appleHealth] && $0.source == .derived })
        #expect(trend.dependsOnAppleHealth)
        s.weight = s.weight.map { TracedSample(date: $0.date, value: $0.value, source: .manual) }
        #expect(!BodyAnalyst.weight(s)!.dependsOnAppleHealth)
    }

    /// A pull-up's 1RM contains the body weight. If that came from Apple Health, so does the finding.
    @Test func healthDataHidesInStrengthToo() throws {
        func pullUps(_ source: DataSource) -> [SessionRecord] {
            history(8) { _ in record("pull-up", 5, 8) }.map { var s = $0; s.bodyweightKg = 80; s.bodyweightSource = source; return s }
        }
        #expect(try #require(TrainingAnalyst.insights(snapshot(pullUps(.appleHealth))).first { $0.kind == .strengthStalled }).dependsOnAppleHealth)
        #expect(try #require(TrainingAnalyst.insights(snapshot(pullUps(.manual))).first { $0.kind == .strengthStalled }).dependsOnAppleHealth == false)
    }

    @Test func unknownOriginIsPrivate() {
        #expect(Evidence("x", 1, "", period: "", samples: 1, nature: .calculated, inputs: []).dependsOnAppleHealth)
        #expect(Evidence("x", 1, "", period: "", samples: 1, nature: .calculated, inputs: [.derived]).dependsOnAppleHealth)
        #expect(Insight(id: "x", module: .body, kind: .weightTrend, title: "", reason: "", evidence: [], confidence: .high).dependsOnAppleHealth)
        #expect(Evidence("x", 1, "", period: "", samples: 1, nature: .measured, inputs: [.manual]).source == .manual)
    }
}

@Suite struct PrivacyTests {
    /// Every rule at once, with every Apple Health value set to a number that can be searched for.
    private var full: AgentSnapshot {
        var sessions = (0..<12).map { n in session(2 + Double(n) * 5, record("barbell-bench-press", 60 + Double(11 - n), 8, rpe: 9.5), record("pull-up", 2.5, 8)) }
        for i in sessions.indices { (sessions[i].bodyweightKg, sessions[i].bodyweightSource) = (77.7, .appleHealth) }
        var s = snapshot(sessions)
        s.weight = samples([(20, 77.7), (18, 77.7), (16, 77.7), (6, 77.7), (4, 77.7), (1, 77.7)], .appleHealth)
        s.waist = samples([(50, 88), (45, 88), (40, 88), (20, 86), (10, 86), (1, 86)])
        s.bodyFat = samples([(50, 17.7), (45, 17.7), (40, 17.7), (20, 17.7), (10, 17.7), (1, 17.7)], .appleHealth)
        s.sleep = samples((0..<7).map { (Double($0), 5.55) }, .appleHealth)
        s.restingHeartRate = samples((0..<34).map { (Double($0), $0 < 7 ? 66.6 : 55) }, .appleHealth)
        s.target = Macros(kcal: 2500, protein: 150)
        s.food = (1..<14).map { .init(date: calendar.startOfDay(for: ago(Double($0))), meals: [Macros(kcal: 1200, protein: 40), Macros(kcal: 1000, protein: 50)]) }
        return s
    }

    @Test func nothingFromAppleHealthLeaves() throws {
        let all = AgentReport(full).insights
        #expect(Set(all.map(\.module)) == Set(AgentModule.allCases))
        #expect(all.contains { $0.dependsOnAppleHealth } && all.contains { !$0.dependsOnAppleHealth })
        for question in AgentQuestion.allCases {
            let insights = all + AgentAnswers.answer(question, full).insights
            let request = try #require(PrivacyFilter.request(topic: question, insights: insights, policy: .init(isSendingAllowed: true)))
            let text = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
            for secret in ["77,7", "77.7", "17,7", "17.7", "5,55", "5.55", "5 h 33", "66,6", "66.6", "Tętno", "Sen", "Śpisz"] { #expect(!text.contains(secret), "\(question.rawValue): \(secret)") }
            #expect(PrivacyFilter.shareable(insights).allSatisfy { i in i.evidence.allSatisfy { !$0.inputs.contains(.appleHealth) } })
        }
    }

    @Test func nothingIsSentWithoutConsent() {
        #expect(PrivacyFilter.request(topic: .improve, insights: AgentReport(full).insights, policy: .init()) == nil)
        let onlyHealth = AgentReport(full).insights.filter(\.dependsOnAppleHealth)
        #expect(PrivacyFilter.request(topic: .improve, insights: onlyHealth, policy: .init(isSendingAllowed: true)) == nil)
    }

    @Test func aModelMayNotInventNumbers() throws {
        let request = try #require(PrivacyFilter.request(topic: .neglected, insights: AgentReport(full).insights, policy: .init(isSendingAllowed: true)))
        #expect(request.accepts("Trenuj dalej spokojnie."))
        #expect(!request.accepts("Dodaj 987 kg."))
        let known = try #require(request.allowedNumbers.first)
        #expect(request.accepts("Wynik to \(known)."))
    }

    @Test func aProposalChangesNothingByItself() {
        var p = ChangeProposal(title: "Cel serii", current: 10, proposed: 12, reason: "")
        #expect(p.effective == 10)
        p.undo()
        #expect(p.status == .waiting)
        p.approve()
        #expect(p.effective == 12)
        p.reject()
        #expect(p.status == .approved)
        p.undo()
        #expect(p.effective == 10 && p.status == .undone)
        p.approve()
        #expect(p.effective == 10)
    }
}

@Suite struct TrainingAnalystTests {
    private func status(_ sessions: [SessionRecord], variant: String? = nil) -> StrengthTrend.Status? { StrengthTrend("leg-press", variant: variant, in: snapshot(sessions))?.status }

    @Test func strengthNeedsSixComparableWorkouts() {
        #expect(status(history(2) { _ in record("leg-press", 100, 8) }) == .unclear)
        #expect(status(history(5) { _ in record("leg-press", 100, 8) }) == .unclear)
        #expect(status(history(6) { _ in record("leg-press", 100, 8) }) == .stalled)
        #expect(status(history(8) { record("leg-press", 100 + Double($0) * 2.5, 8) }) == .growing)
        #expect(status(history(8) { record("leg-press", 130 - Double($0) * 5, 8) }) == .falling)
        #expect(status([]) == nil)
        // One bad day doesn't decide.
        #expect(status(history(8) { record("leg-press", $0 == 7 ? 60 : 100 + Double($0) * 2.5, 8) }) == .growing)
    }

    @Test func aLongBreakStartsANewPeriod() {
        let old = (0..<6).map { session(70 + Double($0) * 4, record("leg-press", 150, 8)) }
        #expect(status(old + history(3) { _ in record("leg-press", 100, 8) }) == .unclear)
        #expect(status(old) == .unclear)
    }

    @Test func machinesAreJudgedApart() {
        let sessions = history(12) { record("leg-press", $0 % 2 == 0 ? 100 : 180, 8, variant: $0 % 2 == 0 ? "A" : "B") }
        #expect(status(sessions, variant: "A") == .stalled && status(sessions, variant: "B") == .stalled)
        #expect(Set(TrainingAnalyst.trends(snapshot(sessions)).map(\.variant)) == ["A", "B"])
        #expect(status(history(8) { record("leg-press", 100, 8, variant: $0 < 4 ? "A" : "B") }, variant: "B") == .unclear)
    }

    @Test func anEstimateIsNeverCalledAMeasurement() {
        let insight = TrainingAnalyst.insights(snapshot(history(8) { _ in record("leg-press", 100, 8) })).first { $0.kind == .strengthStalled }
        #expect(insight?.evidence.allSatisfy { $0.nature == .estimated } == true && insight?.limitations.contains { $0.contains("szacowany") } == true)
        #expect(insight?.missing.isEmpty == false && insight?.confidence == .medium)
    }

    @Test func aBreakComesFirst() {
        let report = AgentReport(snapshot((0..<8).map { session(30 + Double($0) * 4, record("leg-press", 100, 8)) }))
        #expect(report.insights.first?.kind == .comeback && report.insights.first?.priority == .safety)
    }

    @Test func neglectedMusclesNeedFourWeeks() {
        #expect(TrainingAnalyst.neglected(snapshot([session(2, record("leg-press", 100, 10)), session(9, record("leg-press", 100, 10))])) == nil)
        let s = snapshot((0..<10).map { session(Double($0) * 3.5 + 1, record("barbell-bench-press", 60, 10, sets: 5)) })
        #expect(TrainingAnalyst.neglected(s)?.confidence == .high && TrainingAnalyst.neglected(s)?.title.contains("klatka") == false)
        #expect(TrainingAnalyst.balance(s)?.title.contains("ciągnięcia") == true)
    }

    @Test func periodsAndPlan() {
        let sessions = (0..<16).map { session(Double($0) * 3.5 + 1, record("leg-press", 100, 10, sets: $0 < 8 ? 6 : 3)) }
        #expect(TrainingAnalyst.volume(snapshot(sessions))?.title.contains("więcej") == true)
        #expect(TrainingAnalyst.adherence(snapshot(sessions))?.suggestion == nil)
        #expect(TrainingAnalyst.adherence(snapshot(sessions, workouts: 5))?.priority == .goal)
        #expect(TrainingAnalyst.effort(snapshot((0..<8).map { session(Double($0) * 3 + 1, record("leg-press", 100, 8, rpe: 10)) })) != nil)
        #expect(TrainingAnalyst.effort(snapshot(sessions)) == nil)
    }

    @Test func daysSinceCountsMainMusclesOnly() {
        let days = TrainingAnalyst.daysSinceTrained([session(3, record("barbell-bench-press", 60, 10)), session(9, record("barbell-bench-press", 60, 10))], now: now, calendar: calendar)
        #expect(days == [.chest: 3])
    }
}

@Suite struct DietAnalystTests {
    private func day(_ back: Int, _ meals: [Macros], unknown: Set<Nutrient> = []) -> AgentSnapshot.FoodDay { .init(date: calendar.startOfDay(for: ago(Double(back))), meals: meals, unknown: unknown) }
    private let meal = Macros(kcal: 1000, protein: 50)
    private func food(_ days: [AgentSnapshot.FoodDay]) -> AgentSnapshot {
        var s = snapshot()
        s.food = days
        s.target = Macros(kcal: 2500, protein: 150)
        return s
    }

    @Test func aFullDayNeedsTwoMealsAndEnoughEnergy() {
        func isFull(_ d: AgentSnapshot.FoodDay) -> Bool { DietAnalyst.isFull(d, target: Macros(kcal: 2500), now: now, calendar: calendar) }
        #expect(isFull(day(1, [meal, meal])))
        #expect(!isFull(day(1, [Macros(kcal: 2000)])) && !isFull(day(1, [Macros(kcal: 300), Macros(kcal: 300)])))
        // Today isn't over, and food without calories makes the sum unknown.
        #expect(!isFull(day(0, [meal, meal])) && !isFull(day(1, [meal, meal], unknown: [.kcal])))
    }

    @Test func oneDayProvesNothing() {
        let few = DietAnalyst.insights(food([day(1, [Macros(kcal: 5000), meal])]))
        #expect(few.map(\.kind) == [.dietRegularity, .dietUnclear] && few[1].missing.first?.contains("6") == true)
        #expect(DietAnalyst.insights(food([])).map(\.kind) == [.dietUnclear])
    }

    @Test func missingDaysAndValuesAreNotZero() throws {
        let days = (1...8).map { day($0, [meal, meal, Macros(kcal: 400, protein: 40)], unknown: $0 <= 2 ? [.protein] : []) }
        let average = try #require(DietAnalyst.insights(food(days)).first { $0.kind == .dietAverage })
        #expect(average.evidence.first { $0.metric == "Średnie kalorie" }?.value == 2400)
        #expect(average.evidence.first { $0.metric == "Średnie białko" }.map { $0.value == 140 && $0.sampleCount == 6 } == true)
        #expect(average.title.contains("blisko"))
    }

    @Test func proteinBelowTheTarget() throws {
        let insights = DietAnalyst.insights(food((1...12).map { day($0, [Macros(kcal: 1400, protein: 60), Macros(kcal: 1100, protein: 15)]) }))
        let average = try #require(insights.first { $0.kind == .dietAverage })
        #expect(average.priority == .goal && average.suggestion?.contains("75 g") == true && average.confidence == .high)
        #expect(insights.contains { $0.kind == .proteinShare && $0.confidence == .low })
    }
}

@Suite struct BodyAnalystTests {
    @Test func aTrendNeedsThreeMeasurementsTwice() {
        var s = snapshot()
        s.weight = samples([(20, 82), (18, 82), (4, 80), (2, 80), (1, 80)])
        #expect(BodyAnalyst.weight(s) == nil)
        s.weight = samples([(20, 82), (18, 82), (16, 82), (4, 80), (2, 80), (1, 80)])
        #expect(BodyAnalyst.weight(s)?.title.contains("spada") == true && BodyAnalyst.weight(s)?.priority == .goal)
        #expect(BodyAnalyst.weight(s)?.limitations.contains { $0.contains("glikogen") } == true)
    }

    private func recomposition(waist: Double, lift: Double) -> AgentSnapshot {
        var s = snapshot((0..<8).map { n in session(2 + Double(7 - n) * 4, record("leg-press", 100 + Double(n) * lift, 8), record("barbell-bench-press", 60 + Double(n) * lift, 8)) })
        s.weight = samples([(20, 80), (18, 80), (16, 80), (4, 80), (2, 80), (1, 80)])
        s.waist = samples([(50, 88), (40, 88), (30, 88), (20, 88 + waist), (10, 88 + waist), (1, 88 + waist)])
        return s
    }

    @Test func recompositionLooksAtEverythingTogether() throws {
        let good = try #require(BodyAnalyst.recomposition(recomposition(waist: -2, lift: 2.5)))
        #expect(good.title.contains("zgodny") && good.confidence == .low && good.missing == ["7 pełnych dni diety z ostatnich 14"])
        #expect(good.limitations.contains { $0.contains("mięśnie") })
        #expect(BodyAnalyst.recomposition(recomposition(waist: -2, lift: -2.5))?.title.contains("siła też") == true)
        #expect(BodyAnalyst.recomposition(recomposition(waist: 0, lift: 2.5))?.title.contains("Bez wyraźnego") == true)
        var noWaist = recomposition(waist: -2, lift: 2.5)
        noWaist.waist = []
        let unclear = try #require(BodyAnalyst.recomposition(noWaist))
        #expect(unclear.kind == .bodyUnclear && unclear.missing.count == 1 && unclear.missing[0].contains("talii"))
    }
}

@Suite struct RecoveryAnalystTests {
    @Test func noPercentAndNoGuess() {
        let empty = RecoveryAnalyst.insights(snapshot())
        #expect(empty.map(\.kind) == [.recoveryUnclear] && empty[0].limitations.contains(RecoveryAnalyst.note))
        var s = snapshot()
        s.sleep = samples((0..<3).map { (Double($0), 6) }, .appleHealth)
        #expect(RecoveryAnalyst.insights(s).map(\.kind) == [.recoveryUnclear])
        s.sleep = samples((0..<6).map { (Double($0), 6) }, .appleHealth)
        #expect(RecoveryAnalyst.insights(s).first?.kind == .sleepAverage)
        s.restingHeartRate = samples((0..<30).map { (Double($0), $0 < 7 ? 62 : 55) }, .appleHealth)
        let heart = RecoveryAnalyst.insights(s).first { $0.kind == .restingHeartRate }
        #expect(heart?.confidence == .low && heart?.suggestion != nil)
        #expect(!(RecoveryAnalyst.insights(s) + empty).contains { $0.title.contains("%") || $0.reason.contains("%") })
    }

    @Test func aSuddenlyHeavyWeek() {
        let calm = (1...4).map { session(Double($0) * 7 + 2, record("leg-press", 100, 10, sets: 10)) }
        #expect(RecoveryAnalyst.insights(snapshot(calm + [session(1, record("leg-press", 100, 10, sets: 30))])).first?.kind == .loadSpike)
        #expect(!RecoveryAnalyst.insights(snapshot(calm + [session(1, record("leg-press", 100, 10, sets: 12))])).contains { $0.kind == .loadSpike })
    }
}

@Suite struct CoordinatorTests {
    private func insight(_ id: String, _ priority: InsightPriority, _ confidence: Confidence = .medium, value: Double = 10, suggestion: String? = "Zrób coś.") -> Insight {
        Insight(id: id, module: .training, kind: .effort, title: id, reason: "", evidence: [Evidence("x", value, "", period: "", samples: 1, nature: .calculated, inputs: [.forge])], confidence: confidence, priority: priority, suggestion: suggestion)
    }

    @Test func orderAndLimits() {
        let r = AgentReport(insights: [insight("d", .tentative), insight("c", .confident, .high), insight("b2", .goal), insight("b1", .goal, .high), insight("a", .safety), insight("low", .safety, .low), insight("fact", .safety, .high, suggestion: nil)])
        #expect(r.insights.map(\.id) == ["fact", "a", "low", "b1", "b2", "c", "d"])
        #expect(r.tips.map(\.id) == ["a", "b1", "b2"])
    }

    @Test func conflictsShowBothFacts() throws {
        var s = snapshot(goal: .fatLoss)
        s.weight = samples([(20, 80), (18, 80), (16, 80), (4, 81.5), (2, 81.5), (1, 81.5)])
        s.target = Macros(kcal: 2500, protein: 100)
        s.food = (1..<14).map { .init(date: calendar.startOfDay(for: ago(Double($0))), meals: [Macros(kcal: 1000, protein: 60), Macros(kcal: 900, protein: 60)]) }
        let conflict = try #require(AgentReport(s).conflicts.first)
        #expect(conflict.first.kind == .weightTrend && conflict.second.kind == .dietAverage && conflict.text.contains("Przyczyny nie znam"))
    }

    private func decision(_ i: Insight, _ action: InsightDecision.Action, _ days: Double) -> InsightDecision { InsightDecision(i, action, date: ago(days)) }
    private func tip(_ list: [Insight], _ decisions: [InsightDecision] = [], isOn: Bool = true, running: Bool = false) -> String? {
        TipPolicy.tip(from: list, decisions: decisions, now: now, isOn: isOn, isWorkoutRunning: running, calendar: calendar)?.id
    }

    @Test func oneTipAWeek() {
        let a = insight("a", .goal), b = insight("b", .goal)
        #expect(tip([a, b]) == "a" && tip([a], isOn: false) == nil && tip([a], running: true) == nil && tip([insight("l", .goal, .low)]) == nil)
        // It stays until answered, and nothing new comes in the same week.
        #expect(tip([b, a], [decision(a, .shown, 3)]) == "a")
        #expect(tip([a, b], [decision(a, .shown, 3), decision(a, .accepted, 2)]) == nil)
        #expect(tip([b], [decision(a, .shown, 3)]) == nil)
        #expect(tip([a, b], [decision(a, .shown, 8)]) == "b")
        #expect(TipPolicy.isNew(a, in: [], now: now) && !TipPolicy.isNew(a, in: [decision(a, .shown, 1)], now: now))
    }

    @Test func noRepeatsUnlessTheDataChanged() {
        let a = insight("a", .goal)
        #expect(tip([a], [decision(a, .shown, 13)]) == nil && tip([a], [decision(a, .shown, 14)]) == "a")
        #expect(tip([insight("a", .goal, value: 15)], [decision(a, .shown, 10)]) == "a" && tip([insight("a", .goal, value: 10.5)], [decision(a, .shown, 10)]) == nil)
        // A rejected one is quiet for 30 days, whatever the data says.
        #expect(tip([insight("a", .goal, value: 99)], [decision(a, .shown, 29), decision(a, .rejected, 29)]) == nil)
        #expect(tip([a], [decision(a, .rejected, 30)]) == "a")
    }

    @Test func theSameDataGivesTheSameReport() {
        let s = snapshot((0..<12).map { session(Double($0) * 3 + 1, record("leg-press", 100, 8), record("barbell-row", 50, 8)) })
        #expect(AgentReport(s).insights == AgentReport(s).insights)
    }
}

@Suite struct QuestionTests {
    private let sessions = (0..<12).map { n in session(3 + Double(n) * 3.5, record("barbell-bench-press", 60, 8, sets: 4, rest: 60), record("leg-press", 100 + Double(11 - n) * 5, 8, sets: 4)) }

    @Test func everyQuestionCanBeAnsweredOrDeclined() {
        for question in AgentQuestion.allCases {
            let empty = AgentAnswers.answer(question, snapshot())
            #expect(!empty.isAnswered && !empty.summary.isEmpty && !empty.missing.isEmpty, "\(question.rawValue)")
            let full = AgentAnswers.answer(question, snapshot(sessions))
            #expect(!full.summary.isEmpty && full.title == question.title, "\(question.rawValue)")
        }
    }

    @Test func theNextWorkoutFillsGaps() throws {
        let answer = AgentAnswers.answer(.nextWorkout, snapshot(sessions))
        #expect(answer.isAnswered && (1...6).contains(answer.exercises.count))
        // Known exercises come with the usual next step.
        let press = AgentAnswers.step("leg-press", snapshot(sessions))
        #expect(press?.action == .addReps)
        #expect(answer.exercises.allSatisfy { $0.step == AgentAnswers.step($0.exerciseID, snapshot(sessions)) })
        // Only equipment that the user has.
        var s = snapshot(sessions)
        s.preferences.equipment = [.dumbbell]
        #expect(AgentAnswers.answer(.nextWorkout, s).exercises.allSatisfy { ExerciseCatalog.definition($0.exerciseID)?.equipment == .dumbbell })
        s.preferences = .init(favorites: ["cable-curl"])
        #expect(AgentAnswers.answer(.nextWorkout, s).exercises.contains { $0.exerciseID == "cable-curl" } || !AgentAnswers.answer(.nextWorkout, s).exercises.contains { $0.reason.hasPrefix("Biceps") })
        // Trained yesterday: rested first.
        let tired = snapshot(sessions + [session(1, record("leg-press", 155, 8))])
        #expect(!AgentAnswers.answer(.nextWorkout, tired).exercises.contains { $0.exerciseID == "leg-press" })
    }

    @Test func strengthNamesPossibleReasonsWithoutProof() {
        let answer = AgentAnswers.answer(.strength, exerciseID: "barbell-bench-press", snapshot(sessions))
        #expect(answer.insights.first?.kind == .strengthStalled && answer.insights.contains { $0.id.hasPrefix("shortRest") } && answer.summary.contains("nie da się udowodnić"))
        #expect(AgentAnswers.answer(.strength, exerciseID: "leg-press", snapshot(sessions)).insights.first?.kind == .strengthGrowing)
        #expect(!AgentAnswers.answer(.strength, exerciseID: "deadlift", snapshot(sessions)).isAnswered)
    }

    @Test func typedQuestions() {
        let known = [AgentAnswers.KnownExercise(id: "barbell-bench-press", name: "Wyciskanie sztangi leżąc"), .init(id: "leg-press", name: "Wypychanie nogami na suwnicy")]
        func route(_ text: String) -> AgentAnswers.Route { AgentAnswers.route(text, exercises: known) }
        #expect(route("Co mam robić na następnym treningu?") == .question(.nextWorkout, exerciseID: nil))
        #expect(route("Dlaczego wyciskanie sztangi leżąc stoi w miejscu?") == .question(.strength, exerciseID: "barbell-bench-press"))
        #expect(route("czemu nie rosnie leg press") == .question(.strength, exerciseID: "leg-press"))
        #expect(route("Jakie mięśnie zaniedbuję?") == .question(.neglected, exerciseID: nil))
        #expect(route("Czy robię rekompozycję?") == .question(.recomposition, exerciseID: nil))
        #expect(route("Co się zmieniło przez ostatni miesiąc?") == .question(.lastMonth, exerciseID: nil))
        #expect(route("Czy zmienić plan treningowy?") == .question(.changePlan, exerciseID: nil))
        #expect(route("Jak mogę poprawić wyniki?") == .question(.improve, exerciseID: nil))
        #expect(route("Boli mnie bark") == .medical)
        #expect(route("Jaka będzie jutro pogoda?") == .unsupported && route("") == .unsupported)
        let declined = AgentAnswers.answer(.unsupported, text: "Pogoda?", snapshot(sessions))
        #expect(!declined.isAnswered && !declined.missing.isEmpty)
    }
}
