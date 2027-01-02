import Foundation

/// What the agent can be asked. Each question is answered from the findings, without the internet.
public enum AgentQuestion: String, Codable, CaseIterable, Sendable, Identifiable {
    case nextWorkout, strength, neglected, recomposition, lastMonth, changePlan, improve
    case weekLeast, wasEnough, nextWeek, partProgress, shorten, modifyToday, stagnation
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .nextWorkout: "Jaki powinien być mój następny trening?"
        case .strength: "Dlaczego nie rośnie siła w wybranym ćwiczeniu?"
        case .neglected: "Które mięśnie zaniedbuję?"
        case .recomposition: "Czy idę w stronę rekompozycji?"
        case .lastMonth: "Co zmieniło się w ostatnim miesiącu?"
        case .changePlan: "Czy powinienem zmienić plan?"
        case .improve: "Jak mogę poprawić wyniki?"
        case .weekLeast: "Które mięśnie trenuję najmniej w tym tygodniu?"
        case .wasEnough: "Czy mój ostatni trening był wystarczający?"
        case .nextWeek: "Co poprawić w następnym tygodniu?"
        case .partProgress: "Czy robię postępy w wybranej partii?"
        case .shorten: "Co mogę skrócić, gdy mam mało czasu?"
        case .modifyToday: "Jak zmodyfikować dzisiejszy trening?"
        case .stagnation: "Czy moje wyniki wskazują na stagnację?"
        }
    }
}

/// One exercise proposed for the next workout.
public struct PlannedExercise: Hashable, Sendable, Identifiable {
    public var exerciseID: String
    public var name: String
    /// Why it is here, such as "klatka piersiowa: 2 serie z 10".
    public var reason: String
    /// Nil when there is no earlier result to build on.
    public var step: NextStep?
    public var id: String { exerciseID }
}

public struct AgentAnswer: Sendable {
    public var title: String
    public var summary: String
    public var insights: [Insight] = []
    public var conflicts: [InsightConflict] = []
    public var exercises: [PlannedExercise] = []
    /// What to add so that the answer gets better. Always concrete.
    public var missing: [String] = []
    /// False when FORGE can't answer. The summary then says why.
    public var isAnswered = true

    public var confidence: Confidence? { insights.filter { !$0.kind.isGap }.map(\.confidence).min() }
    public var dependsOnAppleHealth: Bool { insights.contains(where: \.dependsOnAppleHealth) }
}

public enum AgentAnswers {
    /// `exerciseID` only matters for the question about strength, and holds the raw value of a `BodyPart` for the one about a part of the body.
    public static func answer(_ question: AgentQuestion, exerciseID: String? = nil, _ s: AgentSnapshot) -> AgentAnswer {
        let report = AgentReport(s)
        var answer = switch question {
        case .nextWorkout: nextWorkout(s)
        case .strength: strength(exerciseID, s)
        case .neglected: neglected(s, report)
        case .recomposition: recomposition(s, report)
        case .lastMonth: lastMonth(s, report)
        case .changePlan: changePlan(s, report)
        case .improve: improve(report)
        case .weekLeast: weekLeast(s)
        case .wasEnough: wasEnough(s)
        case .nextWeek: nextWeek(s)
        case .partProgress: partProgress(exerciseID.flatMap(BodyPart.init) ?? .chest, s)
        case .shorten: shorten(s)
        case .modifyToday: modifyToday(s)
        case .stagnation: stagnation(s)
        }
        answer.title = question.title
        if question == .partProgress, let part = exerciseID.flatMap(BodyPart.init) { answer.title = "Czy robię postępy: \(part.title.lowercased())?" }
        var seen = Set<String>()
        answer.missing = (answer.missing + answer.insights.flatMap(\.missing)).filter { seen.insert($0).inserted }
        return answer
    }

    // MARK: Next workout

    /// The next day of the user's own plan, with weights from the last results.
    static func planned(_ day: PlanDayRecord, _ s: AgentSnapshot) -> AgentAnswer {
        let exercises = day.targets.map { PlannedExercise(exerciseID: $0.exerciseID, name: $0.name, reason: "plan: \($0.text)", step: step($0.exerciseID, s, range: $0.kind.usesReps ? $0.range : nil)) }
        let insights = [TrainingAnalyst.comeback(s), RecoveryAnalyst.insights(s).first { $0.kind == .loadSpike }, TrainingPlanner.fulfillment(s)].compactMap { $0 }
        return AgentAnswer(title: "", summary: "Według Twojego planu teraz kolej na „\(day.name)”. Ciężary wynikają z ostatnich wyników.", insights: insights, exercises: exercises)
    }

    static func nextWorkout(_ s: AgentSnapshot) -> AgentAnswer {
        if let day = TrainingPlanner.nextDay(s.plan, sessions: s.sessions, planned: s.planned) { return planned(day, s) }
        return missingWork(s)
    }

    /// Exercises for the muscles with the least work in the last seven days, whatever the plan says.
    public static func missingWork(_ s: AgentSnapshot) -> AgentAnswer {
        guard let last = s.sessions.first else {
            return AgentAnswer(title: "", summary: "Nie mam jeszcze żadnego treningu, więc nie ma z czego zaplanować następnego.", missing: ["pierwszy zapisany trening"], isAnswered: false)
        }
        let week = MuscleAnalytics.loads(s.sessions(from: s.day(6), to: .distantFuture), weighting: s.weighting)
        let since = TrainingAnalyst.daysSinceTrained(s.sessions, now: s.now, calendar: s.calendar)
        // Muscles trained yesterday or today get a break. The rest is ordered by what is missing this week.
        let open = MuscleGroup.allCases.filter { $0.isMajor && (since[$0] ?? 99) >= 2 }.map { muscle in
            (muscle, max(0, s.muscleGoals[muscle] - (week[muscle]?.effectiveSets ?? 0)), since[muscle] ?? 99)
        }.filter { $0.1 > 0 }.sorted { ($0.1, $0.2, $1.0.rawValue) > ($1.1, $1.2, $0.0.rawValue) }

        var usage: [String: (count: Int, record: ExerciseRecord)] = [:]
        for exercise in s.sessions.prefix(40).flatMap(\.exercises) where !exercise.workingSets.isEmpty && exercise.kind != .cardio { usage[exercise.exerciseID, default: (0, exercise)].count += 1 }
        func equipment(_ id: String) -> Equipment? { ExerciseCatalog.definition(id)?.equipment ?? s.ownEquipment[id] }
        var planned: [PlannedExercise] = [], covered = Set<MuscleGroup>()
        for (muscle, _, days) in open where planned.count < 6 && !covered.contains(muscle) {
            let own = usage.values.filter { use in use.record.muscles.contains { $0.muscle == muscle && $0.role == .primary } && s.preferences.allows(equipment(use.record.exerciseID)) && !planned.contains { $0.exerciseID == use.record.exerciseID } }
                .max { (s.preferences.favorites.contains($0.record.exerciseID) ? 1 : 0, $0.count, $1.record.exerciseID) < (s.preferences.favorites.contains($1.record.exerciseID) ? 1 : 0, $1.count, $0.record.exerciseID) }
            let done = NumberText.short(week[muscle]?.effectiveSets ?? 0)
            let reason = "\(muscle.name): \(done) z \(NumberText.short(s.muscleGoals[muscle])) serii w 7 dni\(days < 99 ? ", ostatnio \(Plural.text(days, "dzień", "dni", "dni")) temu" : "")"
            if let own {
                planned.append(PlannedExercise(exerciseID: own.record.exerciseID, name: own.record.name, reason: reason, step: step(own.record.exerciseID, s)))
                covered.formUnion(own.record.muscles.filter { $0.role == .primary }.map(\.muscle))
            } else if let new = ExerciseCatalog.all.filter({ e in e.kind != .cardio && e.muscles.contains { $0.muscle == muscle && $0.role == .primary } && s.preferences.allows(e.equipment) && usage[e.id] == nil })
                .min(by: { (s.preferences.favorites.contains($0.id) ? 0 : 1, $0.difficulty == .beginner ? 0 : 1, $0.id) < (s.preferences.favorites.contains($1.id) ? 0 : 1, $1.difficulty == .beginner ? 0 : 1, $1.id) }) {
                planned.append(PlannedExercise(exerciseID: new.id, name: new.name, reason: reason, step: nil))
                covered.formUnion(new.muscles.filter { $0.role == .primary }.map(\.muscle))
            }
        }
        let insights = [TrainingAnalyst.comeback(s), RecoveryAnalyst.insights(s).first { $0.kind == .loadSpike }].compactMap { $0 }
        guard !planned.isEmpty else {
            return AgentAnswer(title: "", summary: "Cel serii na ten tydzień jest już osiągnięty albo mięśnie pracowały wczoraj lub dzisiaj. Odpocznij albo zrób lekki trening.", insights: insights)
        }
        let evidence = [Evidence("Dni od ostatniego treningu", Double(s.daysSince(last.date)), "", period: "do dzisiaj", samples: 1, nature: .calculated, inputs: [.forge])]
        let main = Insight(id: "nextWorkout", module: .training, kind: .nextStep, title: "Zacznij od mięśni, którym brakuje najwięcej serii", reason: "Kolejność wynika z serii z ostatnich 7 dni, a ciężary z Twoich ostatnich wyników.",
                           evidence: evidence, confidence: s.sessions.count >= 6 ? .medium : .low, limitations: [MuscleAnalytics.limitation, "FORGE nie zna bólu ani zmęczenia. Zmień plan, jeśli coś dokucza."], suggestion: "Po 3 serie każdego ćwiczenia.")
        return AgentAnswer(title: "", summary: "Proponuję \(Plural.text(planned.count, "ćwiczenie", "ćwiczenia", "ćwiczeń")) na mięśnie, które mają w tym tygodniu najmniej pracy.", insights: insights + [main], exercises: planned)
    }

    /// The same double progression as everywhere else, with the break taken into account.
    public static func step(_ exerciseID: String, _ s: AgentSnapshot, range: ClosedRange<Int>? = nil, variant: String? = nil) -> NextStep? {
        let past = s.sessions.lazy.compactMap { session in session.performance(of: exerciseID, variant: variant).map { (session.date, $0) } }
        guard let last = past.first else { return nil }
        let earlier = past.dropFirst().prefix(20).filter { $0.1.kind == last.1.kind && $0.1.variant == last.1.variant }.map(\.1)
        return Coach.nextStep(for: last.1, previous: earlier.first, unit: s.weightUnit, daysSince: s.daysSince(last.0), range: range, history: Array(earlier),
                              machineStep: s.weightSteps[WeightSteps.key(exerciseID, last.1.variant)])
    }

    // MARK: Strength

    static func strength(_ exerciseID: String?, _ s: AgentSnapshot) -> AgentAnswer {
        let trends = TrainingAnalyst.trends(s)
        guard let trend = exerciseID.flatMap({ StrengthTrend($0, in: s) }) ?? (exerciseID == nil ? trends.first { $0.status == .stalled || $0.status == .falling } ?? trends.first : nil) else {
            return AgentAnswer(title: "", summary: exerciseID == nil ? "Nie mam jeszcze treningów do oceny." : "Nie mam żadnej zapisanej serii tego ćwiczenia.", missing: ["\(StrengthTrend.minimumSessions) treningów z tym ćwiczeniem"], isAnswered: false)
        }
        let main = TrainingAnalyst.insight(trend, s)
        switch trend.status {
        case .unclear: return AgentAnswer(title: "", summary: "\(trend.fullName): nie da się jeszcze powiedzieć, czy siła rośnie. \(main.reason)", insights: [main], isAnswered: false)
        case .growing: return AgentAnswer(title: "", summary: "\(trend.fullName): \(trend.growingText). \(main.reason)", insights: [main])
        case .stalled, .falling:
            let report = AgentReport(s)
            let general = [report.first(.sleepAverage), report.first(.dietAverage), report.first(.comeback)].compactMap { $0 }.filter { $0.suggestion != nil }
            let near = TrainingAnalyst.companions(of: trend, s) + general
            let text = near.isEmpty ? "W zapisanych danych nie widać niczego, co mogłoby to tłumaczyć." : "Obok widać \(Plural.text(near.count, "rzecz, która może mieć znaczenie", "rzeczy, które mogą mieć znaczenie", "rzeczy, które mogą mieć znaczenie")). Przyczyny nie da się udowodnić z samych zapisów."
            return AgentAnswer(title: "", summary: "\(main.title). \(text)", insights: [main] + near, missing: report.first(.sleepAverage) == nil ? ["sen z Apple Zdrowia"] : [])
        }
    }

    // MARK: Others

    static func neglected(_ s: AgentSnapshot, _ report: AgentReport) -> AgentAnswer {
        let weeks = VolumeAnalysis(sessions: s.sessions, weeks: 4, now: s.now, calendar: s.calendar).weeks
        let found = [report.first(.neglectedMuscles), report.first(.patternBalance)].compactMap { $0 }
        if !found.isEmpty { return AgentAnswer(title: "", summary: "\(found[0].title). \(found[0].reason)", insights: found) }
        if weeks.count < 4 || weeks.count(where: { $0.workouts > 0 }) < 2 {
            return AgentAnswer(title: "", summary: "Za krótka historia, żeby mówić o zaniedbanych mięśniach. Jeden lub dwa tygodnie mogą być przypadkiem.", missing: ["4 pełne tygodnie, w tym co najmniej 2 z treningiem"], isAnswered: false)
        }
        return AgentAnswer(title: "", summary: "Żadna duża partia nie odstaje wyraźnie od Twojego celu w ostatnich 4 tygodniach.")
    }

    static func recomposition(_ s: AgentSnapshot, _ report: AgentReport) -> AgentAnswer {
        let body = report.insights(of: .body)
        guard let main = body.first(where: { $0.kind == .recomposition }) else {
            let gap = body.first { $0.kind == .bodyUnclear } ?? BodyAnalyst.recomposition(s)
            return AgentAnswer(title: "", summary: "Nie mogę tego uczciwie ocenić. Potrzebne są razem: masa, talia i siła.", insights: ([gap] + body.filter { $0.kind != .bodyUnclear }).compactMap { $0 },
                               missing: gap == nil ? ["po 3 pomiary masy w 2 kolejnych okresach po 14 dni", "po 3 pomiary talii w 2 okresach po 4–6 tygodni"] : [], isAnswered: false)
        }
        return AgentAnswer(title: "", summary: "\(main.title). \(main.reason)", insights: [main] + body.filter { $0.id != main.id }, conflicts: report.conflicts)
    }

    static func lastMonth(_ s: AgentSnapshot, _ report: AgentReport) -> AgentAnswer {
        let kinds: Set<Insight.Kind> = [.volumeChange, .strengthGrowing, .strengthStalled, .strengthFalling, .weightTrend, .waistTrend, .bodyFatTrend, .dietAverage, .dietRegularity, .planAdherence, .planFulfillment, .sleepAverage]
        let found = report.insights.filter { kinds.contains($0.kind) }
        guard found.contains(where: { $0.kind != .dietRegularity }) else {
            return AgentAnswer(title: "", summary: "Za mało danych z dwóch kolejnych miesięcy, żeby je porównać.", missing: ["po 3 treningi w każdym z 2 ostatnich okresów po 28 dni"], isAnswered: false)
        }
        let growing = found.count { $0.kind == .strengthGrowing }, falling = found.count { $0.kind == .strengthFalling }
        var parts = [found.first { $0.kind == .volumeChange }.map { "\($0.title)." }, growing + falling > 0 ? "Siła rośnie w \(growing), a spada w \(falling) ocenionych ćwiczeniach." : nil, found.first { $0.kind == .weightTrend }.map { "\($0.title)." }].compactMap { $0 }
        if parts.isEmpty { parts = [found[0].title + "."] }
        return AgentAnswer(title: "", summary: parts.joined(separator: " "), insights: found, conflicts: report.conflicts)
    }

    static func changePlan(_ s: AgentSnapshot, _ report: AgentReport) -> AgentAnswer {
        let trends = TrainingAnalyst.trends(s).filter { $0.status != .unclear }
        guard trends.count >= 2 else {
            return AgentAnswer(title: "", summary: "Za wcześnie na decyzję o zmianie planu. Najpierw potrzebne są porównywalne treningi.", insights: report.insights.filter { $0.kind == .strengthUnclear || $0.kind == .comeback },
                               missing: ["2 ćwiczenia z co najmniej \(StrengthTrend.minimumSessions) porównywalnymi treningami"], isAnswered: false)
        }
        let stuck = trends.filter { $0.status == .stalled || $0.status == .falling }
        let own = stuck.map { TrainingAnalyst.insight($0, s) }
        if let adherence = [report.first(.planAdherence), report.first(.planFulfillment)].compactMap({ $0 }).first(where: { $0.suggestion != nil }) {
            return AgentAnswer(title: "", summary: "Najpierw regularność. \(adherence.reason) Zmiana ćwiczeń niewiele da, dopóki plan nie jest wykonywany.", insights: [adherence] + own)
        }
        let structure = [report.first(.neglectedMuscles), report.first(.patternBalance)].compactMap { $0 }
        if stuck.count * 2 < trends.count {
            return AgentAnswer(title: "", summary: "Nie, cały plan działa: wynik nie rośnie tylko w \(stuck.count) z \(trends.count) ocenionych ćwiczeń.\(structure.isEmpty ? "" : " Warto za to uzupełnić braki.")", insights: structure + own)
        }
        return AgentAnswer(title: "", summary: "Warto coś zmienić: wynik nie rośnie w \(stuck.count) z \(trends.count) ocenionych ćwiczeń. Zmieniaj jedną rzecz naraz i sprawdź po 3 treningach.", insights: own + structure, conflicts: report.conflicts)
    }

    static func improve(_ report: AgentReport) -> AgentAnswer {
        let tips = report.tips, gaps = report.insights.filter(\.kind.isGap)
        guard !tips.isEmpty else {
            return AgentAnswer(title: "", summary: gaps.isEmpty ? "Nie widzę niczego, co trzeba teraz poprawiać. Trzymaj się planu." : "Z obecnych danych nie wynika pewna rada. Najwięcej da uzupełnienie braków poniżej.", insights: gaps, isAnswered: gaps.isEmpty)
        }
        return AgentAnswer(title: "", summary: "\(tips.count == 1 ? "Najważniejsza jest jedna rzecz" : "Najważniejsze rzeczy, od pierwszej"): \(tips.map { $0.title }.joined(separator: "; ")).", insights: tips, conflicts: report.conflicts, missing: gaps.flatMap(\.missing))
    }

    // MARK: Typed questions

    public struct KnownExercise: Hashable, Sendable {
        public var id: String
        public var name: String
        public init(id: String, name: String) {
            self.id = id
            self.name = name
        }
    }
    public enum Route: Hashable, Sendable {
        case question(AgentQuestion, exerciseID: String?)
        /// Pain, illness and medicine.
        case medical
        case unsupported
    }

    /// Finds the supported question by its words. The text stays on the phone and isn't stored.
    public static func route(_ text: String, exercises: [KnownExercise]) -> Route {
        let words = tokens(text)
        func has(_ stems: String...) -> Bool { words.contains { word in stems.contains { word.hasPrefix($0) } } }
        if has("bol", "kontuz", "uraz", "chorob", "lekarz", "lek", "zapalen", "diagnoz", "steryd") && !has("lekk") { return .medical }
        let exercise = mentioned(words, exercises)
        if exercise != nil, has("czemu", "dlacz", "siln", "sila", "sile", "rosn", "stoi", "stagn", "postep", "progres", "spad", "jak", "idzie", "wynik") { return .question(.strength, exerciseID: exercise) }
        if has("skroc", "krotsz") || (has("malo", "krotk") && has("czas")) { return .question(.shorten, exerciseID: nil) }
        if has("zmodyfik", "dostosow", "przerob") && has("trening", "dzis") { return .question(.modifyToday, exerciseID: nil) }
        if has("wystarcz") { return .question(.wasEnough, exerciseID: nil) }
        if has("nastepn", "przyszl", "kolejn") && has("tydzien", "tygodn") { return .question(.nextWeek, exerciseID: nil) }
        if has("najmniej", "najslab") && has("tydzien", "tygodn") { return .question(.weekLeast, exerciseID: nil) }
        if has("postep", "progres", "rosn", "rozwij"), let part = part(words) { return .question(.partProgress, exerciseID: part.rawValue) }
        if has("stagn") { return .question(.stagnation, exerciseID: nil) }
        if has("rekomp", "sylwet", "tluszcz", "schudl", "chudn") { return .question(.recomposition, exerciseID: nil) }
        if has("miesiac", "miesiec", "porown") || (has("ostatni") && has("zmienil")) { return .question(.lastMonth, exerciseID: nil) }
        if has("zaniedb", "slab", "brakuj", "pomij", "najmniej") && has("mies", "miesn", "parti", "cwicz", "zaniedb") { return .question(.neglected, exerciseID: nil) }
        if has("zmieni", "zmian", "nowy") && has("plan", "program", "trening") { return .question(.changePlan, exerciseID: nil) }
        if has("nastepn", "dzisia", "dzis", "jutro", "kolejn", "zaplan") && has("trening", "cwicz", "robic", "zrobic") { return .question(.nextWorkout, exerciseID: nil) }
        if has("sila", "sile", "siln", "stagn", "stoi", "progres") { return .question(.strength, exerciseID: nil) }
        if has("popraw", "lepiej", "lepsz", "ulepsz", "wynik", "rad", "porad") { return .question(.improve, exerciseID: nil) }
        return .unsupported
    }

    /// The answer when a typed question can't be answered, with what would help.
    public static func answer(_ route: Route, text: String, _ s: AgentSnapshot) -> AgentAnswer {
        switch route {
        case .question(let question, let id): return answer(question, exerciseID: id, s)
        case .medical:
            return AgentAnswer(title: text, summary: "FORGE nie ocenia bólu, chorób ani leków. Przerwij ćwiczenie, które boli, i zapytaj lekarza lub fizjoterapeutę. Przycisk „Coś mnie boli” w zakładce Trening pomija lub zamienia ćwiczenia na wybrany mięsień, tylko w dzisiejszym treningu.", isAnswered: false)
        case .unsupported:
            return AgentAnswer(title: text, summary: "Na to nie umiem odpowiedzieć z Twoich danych. Umiem mówić o treningach, tygodniu, postępach w ćwiczeniu i partii, mięśniach, rekompozycji, ostatnim miesiącu i planie.",
                               missing: ["nazwa ćwiczenia, mięsień, okres albo cel, o który pytasz"], isAnswered: false)
        }
    }

    private static func part(_ words: [String]) -> BodyPart? {
        let stems: [(BodyPart, [String])] = [(.chest, ["klat", "piers"]), (.back, ["plec", "grzbiet"]), (.shoulders, ["bark", "ramion", "naramien"]), (.biceps, ["bicep"]), (.triceps, ["tricep"]),
                                             (.core, ["brzuch"]), (.calves, ["lydk", "lydek"]), (.legs, ["nog", "ud", "poslad"])]
        return stems.first { _, list in words.contains { word in list.contains { word.hasPrefix($0) } } }?.0
    }
    static func tokens(_ text: String) -> [String] {
        text.lowercased().replacingOccurrences(of: "ł", with: "l").folding(options: .diacriticInsensitive, locale: Locale(identifier: "pl_PL")).split { !$0.isLetter }.map(String.init)
    }
    /// The exercise whose name shares the most with the question. Endings change in Polish, so only the beginnings of words are compared.
    private static func mentioned(_ words: [String], _ exercises: [KnownExercise]) -> String? {
        func score(_ e: KnownExercise) -> Double {
            let names = [e.name, ExerciseFinder.englishNames[e.id] ?? ""].map { tokens($0).filter { $0.count > 3 } }.filter { !$0.isEmpty }
            return names.map { name in Double(name.count { part in words.contains { $0.hasPrefix(part.prefix(max(4, part.count - 3))) } }) / Double(name.count) }.max() ?? 0
        }
        let best = exercises.map { ($0.id, score($0)) }.max { ($0.1, $1.0) < ($1.1, $0.0) }
        return best.flatMap { $0.1 >= 0.6 ? $0.0 : nil }
    }
}
