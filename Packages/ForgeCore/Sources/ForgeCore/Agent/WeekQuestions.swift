import Foundation

/// Questions about the week, today's workout and single parts of the body. The same numbers as on the screens.
extension AgentAnswers {
    private static func review(_ period: ReviewPeriod, _ s: AgentSnapshot) -> MuscleReview {
        MuscleReview(period, sessions: s.sessions, now: s.now, calendar: s.calendar, goals: s.muscleGoals, weighting: s.weighting)
    }
    private static func sets(_ row: MuscleReview.Row) -> String { "\(row.muscle.name.lowercased()) \(NumberText.short(row.estimatedSets)) z \(NumberText.short(row.goal))" }
    private static func evidence(_ rows: [MuscleReview.Row], _ r: MuscleReview) -> [Evidence] {
        rows.map { Evidence($0.muscle.name, $0.estimatedSets, "serii", period: r.period.title.lowercased(), samples: r.workouts, nature: .estimated, inputs: [.forge]) }
    }
    private static func noWorkouts(_ text: String) -> AgentAnswer { AgentAnswer(title: "", summary: text, missing: ["zapisany trening siłowy"], isAnswered: false) }

    static func weekLeast(_ s: AgentSnapshot) -> AgentAnswer {
        let r = review(.week(0, now: s.now, calendar: s.calendar), s)
        guard !r.isEmpty else { return noWorkouts("\(r.gap ?? "") Poprzedni tydzień zobaczysz na mapie mięśni.") }
        let rows = (r.major(.none) + r.major(.little) + r.major(.part)).sorted { ($0.share, $0.muscle.rawValue) < ($1.share, $1.muscle.rawValue) }
        guard !rows.isEmpty else { return AgentAnswer(title: "", summary: "Każda duża partia ma w tym tygodniu co najmniej 80% celu.") }
        let least = Array(rows.prefix(4))
        let insight = Insight(id: "weekLeast", module: .training, kind: .muscles, title: "Najmniej pracy do tej pory", reason: "Serie i cel: \(least.map(sets).joined(separator: ", ")).", evidence: evidence(least, r),
                              confidence: r.isRunning ? .medium : .high, limitations: [MuscleAnalytics.limitation] + (r.isRunning ? [r.gap ?? ""] : []))
        return AgentAnswer(title: "", summary: "Najmniej: \(least.map { $0.muscle.name.lowercased() }.joined(separator: ", ")).\(r.isRunning ? " Tydzień jeszcze trwa (\(r.elapsedDays) z \(r.days) dni), więc to nie jest ocena całego tygodnia." : "")", insights: [insight])
    }

    static func wasEnough(_ s: AgentSnapshot) -> AgentAnswer {
        guard let last = s.sessions.first(where: { $0.exercises.contains { $0.kind != .cardio && !$0.workingSets.isEmpty } }) else { return noWorkouts("Nie mam jeszcze treningu siłowego do oceny.") }
        let work = last.exercises.filter { $0.kind != .cardio }.flatMap(\.workingSets), days = s.daysSince(last.date)
        // The week of that workout, because one workout can't do everything.
        let week = s.calendar.dateInterval(of: .weekOfYear, for: last.date)?.start ?? last.date
        let current = s.calendar.dateInterval(of: .weekOfYear, for: s.now)?.start ?? s.now
        let back = max(0, Int((current.timeIntervalSince(week) / (7 * 86_400)).rounded()))
        let r = review(.week(back, now: s.now, calendar: s.calendar), s), own = MuscleAnalytics.loads([last], weighting: s.weighting)
        let trained = r.rows.filter { $0.muscle.isMajor && (own[$0.muscle]?.effectiveSets ?? 0) >= 2 }.sorted { ($1.share, $0.muscle.rawValue) < ($0.share, $1.muscle.rawValue) }
        let strength = s.sessions.filter { $0.date >= r.period.start && $0.date < r.period.end }.towardGoal.count
        var insights = [Insight(id: "wasEnough", module: .training, kind: .muscles, title: "Serie tego tygodnia po tym treningu", reason: trained.isEmpty ? "Ten trening nie dał żadnej dużej partii co najmniej 2 serii." : "\(trained.prefix(6).map(sets).joined(separator: ", ")).",
                                evidence: evidence(Array(trained.prefix(6)), r), confidence: .medium, limitations: [MuscleAnalytics.limitation, "Ile serii wystarcza, zależy od osoby. Punktem odniesienia jest Twój cel."])]
        var text = "Ostatni trening (\(days == 0 ? "dzisiaj" : days == 1 ? "wczoraj" : "\(days) dni temu")): \(Plural.text(work.count, "seria robocza", "serie robocze", "serii roboczych"))."
        if let plan = s.planned[last.id] {
            let f = PlanFulfillment(last, plan: plan)
            if f.plannedSets > 0 { text += " To \(f.doneSets) z \(f.plannedSets) serii zaplanowanych na ten dzień." }
        }
        let effort = work.compactMap(\.rpe)
        if effort.count * 2 >= work.count, let rpe = AgentMath.average(effort) { text += " Średni wysiłek: RPE \(NumberText.short(rpe))\(rpe < 6.5 ? ", czyli z dużym zapasem" : "")." }
        let behind = r.major(.none) + r.major(.little)
        if strength < s.weeklyWorkoutGoal { text += " W tym tygodniu \(back == 0 ? "masz" : "są") \(Plural.workouts(strength)) z celu \(s.weeklyWorkoutGoal), więc sam nie zamyka tygodnia." }
        else if behind.isEmpty { text += " Razem z resztą tygodnia wystarcza na Twój cel we wszystkich dużych partiach albo jest blisko." }
        else { text += " Liczba treningów się zgadza, ale mało pracy mają: \(behind.prefix(3).map { $0.muscle.name.lowercased() }.joined(separator: ", "))." }
        if let report = TrainingPlanner.fulfillment(s) { insights.append(report) }
        return AgentAnswer(title: "", summary: text, insights: insights, missing: effort.isEmpty ? ["RPE przy seriach, żeby ocenić wysiłek"] : [])
    }

    static func nextWeek(_ s: AgentSnapshot) -> AgentAnswer {
        var r = review(.week(0, now: s.now, calendar: s.calendar), s)
        // A week that has just begun says nothing yet.
        if r.isRunning, r.elapsedDays < 5, s.sessions.filter({ $0.date >= r.period.start }).towardGoal.count < s.weeklyWorkoutGoal { r = review(.week(1, now: s.now, calendar: s.calendar), s) }
        let strength = s.sessions.filter { $0.date >= r.period.start && $0.date < r.period.end }.towardGoal.count, name = r.period.title.lowercased()
        guard !r.isEmpty else {
            return AgentAnswer(title: "", summary: "\(r.period.title): bez treningu siłowego. Najwięcej da sam powrót do \(s.weeklyWorkoutGoal) treningów w tygodniu.", missing: ["tydzień z zapisanym treningiem"], isAnswered: false)
        }
        var steps: [String] = [], insights: [Insight] = []
        if strength < s.weeklyWorkoutGoal { steps.append("zrób \(Plural.workouts(s.weeklyWorkoutGoal)) (\(name): \(strength))") }
        let behind = (r.major(.none) + r.major(.little)).sorted { ($0.share, $0.muscle.rawValue) < ($1.share, $1.muscle.rawValue) }.prefix(3)
        if !behind.isEmpty {
            steps.append("dołóż po 2–3 serie na: \(behind.map { $0.muscle.name.lowercased() }.joined(separator: ", "))")
            insights.append(Insight(id: "nextWeek", module: .training, kind: .muscles, title: "Partie najdalej od celu", reason: "\(r.period.title), serie i cel: \(behind.map(sets).joined(separator: ", ")).", evidence: evidence(Array(behind), r),
                                    confidence: .medium, limitations: [MuscleAnalytics.limitation, "Jeden tydzień może być wyjątkiem. Pytanie „Które mięśnie zaniedbuję?” patrzy na 4 tygodnie."]))
        }
        if let stuck = progress(s).first(where: { $0.verdict == .stagnation }) {
            steps.append("w ćwiczeniu „\(stuck.fullName)” zmień jedną rzecz")
            insights.append(insight(stuck))
        }
        guard !steps.isEmpty else { return AgentAnswer(title: "", summary: "\(r.period.title) był zgodny z Twoim celem. Powtórz go i poprawiaj wyniki po jednym powtórzeniu.") }
        return AgentAnswer(title: "", summary: "Najważniejsze, od pierwszego: \(steps.joined(separator: "; ")).", insights: insights)
    }

    /// Exercises of the last two months with what their last workouts say.
    static func progress(_ s: AgentSnapshot, _ matches: (ExerciseRecord) -> Bool = { _ in true }) -> [ExerciseProgress] {
        TrainingAnalyst.recentExercises(s).compactMap { item in
            guard let record = s.sessions.lazy.compactMap({ $0.performance(of: item.id, variant: item.variant) }).first, matches(record) else { return nil }
            return ExerciseProgress(item.id, variant: item.variant, sessions: s.sessions, now: s.now, calendar: s.calendar, unit: s.weightUnit, step: step(item.id, s, variant: item.variant))
        }
    }
    private static func insight(_ p: ExerciseProgress) -> Insight {
        let kind: Insight.Kind = switch p.verdict {
        case .progress: .strengthGrowing
        case .stagnation: .strengthStalled
        case .drop: .strengthFalling
        default: .strengthUnclear
        }
        return Insight(id: "progress.\(p.exerciseID).\(p.variant)", module: .training, kind: kind, title: "\(p.fullName): \(p.verdict.title.lowercased())", reason: p.summary,
                       evidence: [Evidence("Porównywalne treningi", Double(p.points.count), "", period: "od ostatniej dłuższej przerwy", samples: p.points.count, nature: .calculated, inputs: [.forge])],
                       confidence: p.points.count >= 5 ? .high : p.points.count >= 3 ? .medium : .low, limitations: p.notes, suggestion: p.adviceText)
    }

    static func partProgress(_ part: BodyPart, _ s: AgentSnapshot) -> AgentAnswer {
        let all = progress(s) { $0.muscles.contains { $0.role == .primary && part.muscles.contains($0.muscle) } }
        let judged = all.filter { $0.verdict != .tooLittle && $0.verdict != .paused }, name = part.title.lowercased()
        guard !judged.isEmpty else {
            return AgentAnswer(title: "", summary: all.isEmpty ? "W ostatnich 2 miesiącach nie ma ćwiczenia, w którym \(name) to główna partia." : "Za mało porównywalnych treningów, żeby to ocenić: \(name).", insights: all.prefix(3).map(insight),
                               missing: ["\(ExerciseProgress.needed) treningi z tym samym ćwiczeniem na tej samej maszynie"], isAnswered: false)
        }
        let up = judged.filter { $0.verdict == .progress }, still = judged.filter { $0.verdict == .stagnation }, down = judged.filter { $0.verdict == .drop }
        let main = up.count * 2 > judged.count ? "Tak: wynik rośnie w \(up.count) z \(judged.count) ocenionych ćwiczeń." : up.isEmpty ? "Na razie nie widać postępu w \(Plural.text(judged.count, "ocenionym ćwiczeniu", "ocenionych ćwiczeniach", "ocenionych ćwiczeniach"))." : "Częściowo: wynik rośnie w \(up.count) z \(judged.count) ocenionych ćwiczeń."
        let rest = [still.isEmpty ? nil : "Stoi: \(still.map(\.fullName).joined(separator: ", ")).", down.isEmpty ? nil : "Spadło: \(down.map(\.fullName).joined(separator: ", "))."].compactMap { $0 }
        return AgentAnswer(title: "", summary: ([main] + rest).joined(separator: " ") + " To ocena wyników, a nie rozmiaru mięśni.", insights: (up + still + down + judged.filter { $0.verdict == .steady || $0.verdict == .mixed }).prefix(5).map(insight))
    }

    static func stagnation(_ s: AgentSnapshot) -> AgentAnswer {
        let all = progress(s), judged = all.filter { $0.verdict != .tooLittle && $0.verdict != .paused }
        guard judged.count >= 2 else {
            return AgentAnswer(title: "", summary: "Za mało porównywalnych treningów, żeby mówić o stagnacji. Potrzebne są co najmniej \(ExerciseProgress.standstillWorkouts) treningi w \(ExerciseProgress.standstillDays) dni.", insights: judged.map(insight), missing: ["2 ćwiczenia z co najmniej \(ExerciseProgress.needed) porównywalnymi treningami"], isAnswered: false)
        }
        let stuck = judged.filter { $0.verdict == .stagnation }, down = judged.filter { $0.verdict == .drop }, up = judged.filter { $0.verdict == .progress }
        let text = if stuck.isEmpty, down.isEmpty { "Nie widać stagnacji: wynik rośnie w \(up.count) z \(judged.count) ocenionych ćwiczeń, a żadne nie stoi od 3 tygodni." }
            else if stuck.isEmpty { "To nie stagnacja, ale w \(Plural.text(down.count, "ćwiczeniu", "ćwiczeniach", "ćwiczeniach")) ostatni wynik jest słabszy: \(down.map(\.fullName).joined(separator: ", "))." }
            else if stuck.count * 2 > judged.count { "Tak, w większości ćwiczeń: \(stuck.count) z \(judged.count) stoi od co najmniej 3 tygodni. Rozważ lżejszy tydzień albo zmianę jednej rzeczy naraz." }
            else { "Tylko częściowo: stoi \(stuck.count) z \(judged.count) ocenionych ćwiczeń (\(stuck.map(\.fullName).joined(separator: ", ")))." }
        return AgentAnswer(title: "", summary: text, insights: (stuck + down + (stuck.isEmpty && down.isEmpty ? Array(up.prefix(3)) : [])).prefix(6).map(insight))
    }

    /// The day of the plan that comes next, cut to a time.
    static func short(_ day: PlanDayRecord, minutes: Int, _ s: AgentSnapshot) -> ShortWorkout {
        ShortWorkout(day.targets, minutes: minutes, context: .init(sessions: s.sessions, now: s.now, calendar: s.calendar, goals: s.muscleGoals, weighting: s.weighting,
                                                                  clock: WorkoutClock(sessions: s.sessions, defaultRest: s.defaultRest, restByExercise: s.restByExercise), wanted: Set(s.liftGoals.keys.compactMap { $0.split(separator: "|").first.map(String.init) }), ownMuscles: s.ownMuscles))
    }

    static func shorten(_ s: AgentSnapshot) -> AgentAnswer {
        guard let day = TrainingPlanner.nextDay(s.plan, sessions: s.sessions, planned: s.planned) else {
            return AgentAnswer(title: "", summary: "Bez planu nie wiem, co miałoby zostać. Na krótki trening wybierz po jednym dużym ćwiczeniu na klatkę, plecy i nogi, a ćwiczenia na jedną partię zostaw na inny dzień.", missing: ["plan w zakładce Trening"], isAnswered: false)
        }
        let full = short(day, minutes: 600, s).fullSeconds / 60, minutes = full > 48 ? 45 : 30, cut = short(day, minutes: minutes, s)
        guard full > minutes else { return AgentAnswer(title: "", summary: "„\(day.name)” zajmie około \(full) min, więc mieści się już w \(minutes) minutach.") }
        let changed = cut.items.filter { $0.reason != nil }
        let insights = changed.map { item in
            Insight(id: "short.\(item.id)", module: .training, kind: .nextStep, title: item.isRemoved ? "\(item.target.name): pomiń" : "\(item.target.name): \(item.target.sets) → \(item.sets) serie", reason: item.reason ?? "",
                    evidence: [Evidence("Serie dzisiaj", Double(item.sets), "", period: day.name, samples: max(1, s.sessions.count), nature: .estimated, inputs: [.forge])], confidence: cut.knowsRests ? .medium : .low, limitations: cut.knowsRests ? [] : ["Czas liczony z ustawionych przerw, bo zmierzonych jest za mało."])
        }
        return AgentAnswer(title: "", summary: "„\(day.name)” zajmie około \(full) min. Żeby zmieścić się w \(minutes) min, \(changed.contains(where: \.isRemoved) ? "pomiń: \(changed.filter(\.isRemoved).map(\.target.name).joined(separator: ", "))" : "skróć liczbę serii"). Trening ułoży przycisk „Mam mało czasu” w zakładce Trening, a plan się nie zmieni.", insights: insights)
    }

    static func modifyToday(_ s: AgentSnapshot) -> AgentAnswer {
        guard let day = TrainingPlanner.nextDay(s.plan, sessions: s.sessions, planned: s.planned) else {
            var answer = missingWork(s)
            if answer.isAnswered { answer.summary = "Nie masz planu, więc punktem wyjścia są braki z ostatnich 7 dni. " + answer.summary }
            return answer
        }
        let since = TrainingAnalyst.daysSinceTrained(s.sessions, now: s.now, calendar: s.calendar), week = MuscleAnalytics.loads(s.sessions(from: s.day(6), to: .distantFuture), weighting: s.weighting)
        func muscles(_ id: String) -> [MuscleInvolvement] { s.ownMuscles[id] ?? ExerciseCatalog.definition(id)?.muscles ?? [] }
        let fresh = day.targets.filter { t in muscles(t.exerciseID).contains { $0.role == .primary && $0.muscle.isMajor && (since[$0.muscle] ?? 99) <= 1 } }
        let covered = Set(day.targets.flatMap { muscles($0.exerciseID) }.filter { $0.role == .primary }.map(\.muscle))
        let open = MuscleGroup.allCases.filter { $0.isMajor && !covered.contains($0) && (week[$0]?.effectiveSets ?? 0) < s.muscleGoals[$0] * 0.4 && (since[$0] ?? 99) >= 2 }
        var tips: [String] = []
        if !fresh.isEmpty { tips.append("zmniejsz serie tam, gdzie mięśnie pracowały dzisiaj lub wczoraj: \(fresh.map(\.name).joined(separator: ", "))") }
        if !open.isEmpty { tips.append("jeśli starczy czasu, dodaj 2–3 serie na: \(open.prefix(2).map { $0.name.lowercased() }.joined(separator: ", "))") }
        var answer = planned(day, s)
        answer.summary = (tips.isEmpty ? "„\(day.name)” pasuje do ostatnich dni, więc nic nie trzeba zmieniać." : "Kolej na „\(day.name)”. \(tips.joined(separator: "; ").capitalizedFirst).")
            + " Krócej zrobisz go przez „Mam mało czasu”, a wybrany mięsień ominiesz przez „Coś mnie boli”, oba w zakładce Trening."
        return answer
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
