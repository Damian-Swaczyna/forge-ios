import Foundation

/// How the result of one exercise on one machine changes. Only comparable workouts are put next to each other.
public struct StrengthTrend: Hashable, Sendable {
    public enum Status: String, Sendable { case growing, stalled, falling, unclear }
    /// Workouts needed for an answer: the middle of the last three against the three before.
    public static let minimumSessions = 6
    static let growth = 0.015, loss = -0.03

    public var exerciseID: String
    public var name: String
    public var variant: String
    public var metric: StrengthMetric
    /// The weight that the repetitions belong to. Only with `repsAtWeight`.
    public var weightKg: Double?
    public var status: Status
    /// Comparable workouts since the last long break.
    public var points: [ProgressPoint]
    public var before: Double?
    public var after: Double?
    /// 0.02 is 2% more.
    public var change: Double? { before.flatMap { b in after.flatMap { b > 0 ? $0 / b - 1 : nil } } }
    public var daysSinceLast: Int
    var inputs: Set<DataSource>

    public var fullName: String { variant.isEmpty ? name : "\(name) (\(variant))" }

    /// More repetitions are a better result, but only the estimate speaks about strength itself.
    var growingText: String { metric == .repsAtWeight ? "wynik rośnie" : "siła rośnie" }

    /// Nil when the exercise was never done.
    public init?(_ exerciseID: String, variant: String? = nil, in s: AgentSnapshot) {
        guard let last = s.sessions.lazy.compactMap({ session in session.performance(of: exerciseID, variant: variant).map { (session, $0) } }).first else { return nil }
        let exercise = last.1
        self.exerciseID = exerciseID
        name = exercise.name
        self.variant = exercise.variant
        daysSinceLast = s.daysSince(last.0.date)
        // Only workouts logged in the same way, on the same machine.
        let same = s.sessions.compactMap { session in session.performance(of: exerciseID, kind: exercise.kind, variant: exercise.variant).map { (session, $0) } }.sorted { $0.0.date < $1.0.date }
        let hasAddedWeight = exercise.kind == .bodyweight && exercise.bodyweightFraction > 0 && same.suffix(Self.minimumSessions).allSatisfy { $0.1.workingSets.contains { $0.weightKg > 0 } }
        var metric: StrengthMetric = switch exercise.kind {
        case .weighted, .assisted: .estimatedOneRepMax
        case .bodyweight: hasAddedWeight ? .estimatedOneRepMax : .mostReps
        case .timed, .cardio: .longestHold
        }
        typealias Period = [(point: ProgressPoint, source: DataSource)]
        func collect(_ value: (SessionRecord, ExerciseRecord) -> Double?) -> Period {
            var period: Period = []
            for (session, record) in same {
                guard let value = value(session, record) else { continue }
                // After a long break the body starts from another place, so older results would only mislead.
                if let previous = period.last, AgentMath.days(from: previous.point.date, to: session.date, s.calendar) > Coach.longBreak { period = [] }
                period.append((ProgressPoint(id: session.id, date: session.date, value: value), session.bodyweightSource))
            }
            return period
        }
        /// Enough results, and at least one of them from the last three workouts.
        func isUsable(_ period: Period) -> Bool { period.count >= Self.minimumSessions && same.suffix(3).contains { $0.0.id == period.last?.point.id } }
        var period = collect { StrengthAnalytics.best(metric, $1, bodyweightKg: $0.bodyweightKg) }
        // Sets above 12 repetitions have no estimate. The same weight with more repetitions still is a better result.
        // Only workouts where it was the hardest weight count: after a heavier set there are fewer repetitions left.
        if metric == .estimatedOneRepMax, exercise.kind != .bodyweight, !isUsable(period) {
            func hardest(_ e: ExerciseRecord) -> Double? { exercise.kind == .assisted ? e.workingSets.map(\.weightKg).min() : e.workingSets.map(\.weightKg).max() }
            let weights = Dictionary(same.compactMap { hardest($0.1) }.map { (StrengthAnalytics.weightKey($0), $0) }, uniquingKeysWith: { a, _ in a })
            let best = weights.map { key, kg in
                (kg, collect { _, e in hardest(e).map(StrengthAnalytics.weightKey) == key ? e.workingSets.filter { StrengthAnalytics.weightKey($0.weightKg) == key }.map { Double($0.reps) }.max() : nil })
            }.filter { isUsable($0.1) }.max { ($0.1.count, $0.0) < ($1.1.count, $1.0) }
            if let best { (metric, weightKg, period) = (.repsAtWeight, best.0, best.1) }
        }
        self.metric = metric
        let usesBody = metric == .estimatedOneRepMax && exercise.kind != .weighted
        points = period.map(\.point)
        inputs = usesBody ? Set([.forge] + period.map(\.source)) : [.forge]
        guard points.count >= Self.minimumSessions, daysSinceLast <= Coach.longBreak else {
            status = .unclear
            return
        }
        let after = AgentMath.median(points.suffix(3).map(\.value))
        let before = AgentMath.median(points.dropLast(3).suffix(3).map(\.value))
        let change = before.flatMap { b in after.map { b > 0 ? $0 / b - 1 : 0 } } ?? 0
        status = change >= Self.growth ? .growing : change <= Self.loss ? .falling : .stalled
        self.before = before
        self.after = after
    }
}

/// Rules about training. All numbers come from the analytics that the charts use too.
public enum TrainingAnalyst {
    static let module = AgentModule.training

    /// Exercises of the last two months, the most used first.
    static func recentExercises(_ s: AgentSnapshot) -> [(id: String, variant: String)] {
        struct Key: Hashable { let id: String; let variant: String }
        var counts: [Key: Int] = [:]
        for session in s.sessions where s.daysSince(session.date) <= 60 {
            for key in Set(session.exercises.filter { !$0.workingSets.isEmpty && $0.kind != .cardio }.map({ Key(id: $0.exerciseID, variant: $0.variant) })) { counts[key, default: 0] += 1 }
        }
        return counts.sorted { ($1.value, $0.key.id, $0.key.variant) < ($0.value, $1.key.id, $1.key.variant) }.map { ($0.key.id, $0.key.variant) }
    }
    public static func trends(_ s: AgentSnapshot) -> [StrengthTrend] { recentExercises(s).compactMap { StrengthTrend($0.id, variant: $0.variant, in: s) } }

    public static func insights(_ s: AgentSnapshot) -> [Insight] {
        let known = trends(s).filter { $0.status != .unclear }
        return ([comeback(s), neglected(s), volume(s), balance(s), adherence(s), TrainingPlanner.fulfillment(s), effort(s)] + known.map { insight($0, s) }
            + [known.isEmpty ? unclear(s) : nil]).compactMap { $0 }
    }

    /// Back after three weeks or more. Comes before everything else.
    static func comeback(_ s: AgentSnapshot) -> Insight? {
        guard let last = s.sessions.first, s.daysSince(last.date) >= Coach.longBreak else { return nil }
        let days = s.daysSince(last.date)
        return Insight(id: "comeback", module: module, kind: .comeback, title: "Wróć spokojnie po przerwie",
                       reason: "Ostatni zapisany trening był \(Plural.text(days, "dzień", "dni", "dni")) temu.",
                       evidence: [Evidence("Przerwa od treningu", Double(days), "dni", period: "do dzisiaj", samples: 1, nature: .calculated, inputs: [.forge])],
                       confidence: .high, limitations: ["FORGE nie wie o treningach, których nie zapisano, ani o przyczynie przerwy."], priority: .safety,
                       suggestion: days > Coach.veryLongBreak ? "Zacznij od ciężarów o około 10% mniejszych i dopiero potem wracaj do progresji." : "Powtórz ostatnie ciężary, zanim je zwiększysz.")
    }

    public static func insight(_ t: StrengthTrend, _ s: AgentSnapshot) -> Insight {
        let id = t.exerciseID + (t.variant.isEmpty ? "" : ".\(t.variant)")
        guard t.status != .unclear, let before = t.before, let after = t.after, let change = t.change else {
            let isBreak = t.daysSinceLast > Coach.longBreak
            return Insight(id: "strengthUnclear.\(id)", module: module, kind: .strengthUnclear, title: "\(t.fullName): za wcześnie na ocenę",
                           reason: isBreak ? "Ostatni raz robisz to ćwiczenie \(Plural.text(t.daysSinceLast, "dzień", "dni", "dni")) temu, więc nie ma świeżych wyników." : "Porównywalnych treningów jest \(t.points.count), a potrzeba \(StrengthTrend.minimumSessions).",
                           evidence: [Evidence("Porównywalne treningi", Double(t.points.count), "", period: "od ostatniej długiej przerwy", samples: t.points.count, nature: .calculated, inputs: t.inputs)],
                           confidence: .low, dataCompleteness: Double(t.points.count) / Double(StrengthTrend.minimumSessions),
                           missing: ["jeszcze \(Plural.workouts(max(1, StrengthTrend.minimumSessions - t.points.count))) z tym ćwiczeniem\(t.metric == .estimatedOneRepMax ? ", z serią do \(StrengthAnalytics.maxRepsForOneRepMax) powtórzeń albo stale tym samym ciężarem" : "")"])
        }
        let days = max(1, AgentMath.days(from: t.points[t.points.count - 6].date, to: t.points[t.points.count - 1].date, s.calendar))
        let isWeight = t.metric.unit == .weight
        let unit = isWeight ? s.weightUnit.rawValue : t.metric.unit == .reps ? "powt." : "s"
        func shown(_ value: Double) -> Double { isWeight ? s.weightUnit.fromKg(value) : value }
        let metric = t.weightKg.map { "Powtórzenia przy \(NumberText.short(s.weightUnit.fromKg($0), decimals: 2)) \(s.weightUnit.rawValue)" } ?? t.metric.title
        let nature: Evidence.Nature = t.metric == .estimatedOneRepMax ? .estimated : .calculated
        let period = "\(Plural.text(days, "dzień", "dni", "dni"))"
        let evidence = [Evidence("\(metric), 3 wcześniejsze treningi", shown(before), unit, period: period, samples: 3, nature: nature, inputs: t.inputs),
                        Evidence("\(metric), 3 ostatnie treningi", shown(after), unit, period: period, samples: 3, nature: nature, inputs: t.inputs)]
        let recent = s.sessions.prefix(20).compactMap { $0.performance(of: t.exerciseID, variant: t.variant) }.prefix(6).flatMap(\.workingSets)
        let hasEffort = recent.count { $0.rpe != nil } * 2 >= max(1, recent.count)
        let kind: Insight.Kind, title: String, suggestion: String?
        switch t.status {
        case .growing: (kind, title, suggestion) = (.strengthGrowing, "\(t.fullName): \(t.growingText)", nil)
        case .falling: (kind, title, suggestion) = (.strengthFalling, "\(t.fullName): wynik spada", "Zostaw ten sam ciężar albo zmniejsz go o krok i wróć do pełnych powtórzeń.")
        default: (kind, title, suggestion) = (.strengthStalled, "\(t.fullName): wynik stoi w miejscu", "Zmień jedną rzecz naraz: dodaj serię, wydłuż przerwy albo zmień zakres powtórzeń, i sprawdź po 3 treningach.")
        }
        var limitations = [String]()
        if t.metric == .estimatedOneRepMax { limitations.append("1RM jest szacowany ze wzoru, a nie zmierzony.") }
        if t.metric == .repsAtWeight { limitations.append("To powtórzenia zrobione tym samym ciężarem, a nie siła maksymalna. 1RM z serii powyżej \(StrengthAnalytics.maxRepsForOneRepMax) powtórzeń byłby niewiarygodny.") }
        limitations.append("Reguła widzi wynik, a nie jego przyczynę.")
        return Insight(id: "\(kind.rawValue).\(id)", module: module, kind: kind, title: title,
                       reason: "Środkowy wynik z 3 ostatnich treningów różni się o \(AgentMath.signed(change * 100))% od 3 wcześniejszych: \(NumberText.short(shown(before))) → \(NumberText.short(shown(after))) \(unit)\(t.weightKg == nil ? "" : " (\(metric.lowercased()))").",
                       evidence: evidence, confidence: t.points.count >= 10 && hasEffort ? .high : .medium, dataCompleteness: hasEffort ? 1 : 0.8,
                       missing: hasEffort ? [] : ["RPE, czyli ocena wysiłku serii"], limitations: limitations,
                       priority: t.status == .growing ? .confident : .goal, suggestion: suggestion)
    }

    private static func unclear(_ s: AgentSnapshot) -> Insight? {
        guard !s.sessions.isEmpty else { return nil }
        let best = trends(s).map(\.points.count).max() ?? 0
        return Insight(id: "strengthUnclear", module: module, kind: .strengthUnclear, title: "Za wcześnie, żeby ocenić zmianę siły",
                       reason: "Najczęstsze ćwiczenie ma \(Plural.text(best, "porównywalny trening", "porównywalne treningi", "porównywalnych treningów")), a potrzeba \(StrengthTrend.minimumSessions).",
                       evidence: [Evidence("Porównywalne treningi", Double(best), "", period: "ostatnie 60 dni", samples: best, nature: .calculated, inputs: [.forge])],
                       confidence: .low, dataCompleteness: Double(best) / Double(StrengthTrend.minimumSessions), missing: ["\(StrengthTrend.minimumSessions) treningów z tym samym ćwiczeniem bez długiej przerwy"])
    }

    /// Four finished weeks, so that one busy week or the running one doesn't decide.
    static func neglected(_ s: AgentSnapshot) -> Insight? {
        let analysis = VolumeAnalysis(sessions: s.sessions, weeks: 4, now: s.now, weighting: s.weighting, calendar: s.calendar)
        let active = analysis.weeks.count { $0.workouts > 0 }
        guard analysis.weeks.count == 4, active >= 2 else { return nil }
        let behind = MuscleGroup.allCases.filter { $0.isMajor && analysis.average($0) < s.weeklySetTarget * 0.4 }.sorted { analysis.average($0) < analysis.average($1) }.prefix(3)
        guard !behind.isEmpty else { return nil }
        let names = behind.map { $0.name.lowercased() }.joined(separator: ", ")
        return Insight(id: "neglectedMuscles", module: module, kind: .neglectedMuscles, title: "Najmniej pracy mają: \(names)",
                       reason: "Średnio na tydzień: \(behind.map { "\($0.name.lowercased()) \(NumberText.short(analysis.average($0)))" }.joined(separator: ", ")). Twój cel to \(NumberText.short(s.weeklySetTarget)).",
                       evidence: behind.map { Evidence($0.name, analysis.average($0), "serii/tydz.", period: "4 pełne tygodnie", samples: 4, nature: .estimated, inputs: [.forge]) },
                       confidence: active == 4 ? .high : .medium, dataCompleteness: Double(active) / 4, limitations: [MuscleAnalytics.limitation], priority: .goal,
                       suggestion: "Dodaj po 2–3 serie na: \(names).")
    }

    /// The last four weeks against the four before.
    static func volume(_ s: AgentSnapshot) -> Insight? {
        let now = s.sessions(from: s.day(27), to: .distantFuture), old = s.sessions(from: s.day(55), to: s.day(27))
        guard now.count >= 3, old.count >= 3 else { return nil }
        let sets = Double(now.map { StrengthAnalytics.totals($0).sets }.reduce(0, +)), before = Double(old.map { StrengthAnalytics.totals($0).sets }.reduce(0, +))
        guard before > 0 else { return nil }
        let change = sets / before - 1
        let text = abs(change) < 0.1 ? "Objętość treningu jest stała" : change > 0 ? "Robisz więcej serii niż wcześniej" : "Robisz mniej serii niż wcześniej"
        return Insight(id: "volumeChange", module: module, kind: .volumeChange, title: text,
                       reason: "Serie robocze: \(Int(before)) → \(Int(sets)) (\(AgentMath.signed(change * 100, decimals: 0))%). Treningi: \(old.count) → \(now.count).",
                       evidence: [Evidence("Serie robocze", before, "", period: "wcześniejsze 28 dni", samples: old.count, nature: .calculated, inputs: [.forge]),
                                  Evidence("Serie robocze", sets, "", period: "ostatnie 28 dni", samples: now.count, nature: .calculated, inputs: [.forge])],
                       confidence: .high)
    }

    static func balance(_ s: AgentSnapshot) -> Insight? {
        let analysis = VolumeAnalysis(sessions: s.sessions, weeks: 4, now: s.now, weighting: s.weighting, calendar: s.calendar)
        guard analysis.weeks.count == 4, let item = analysis.balances.first, let share = item.share, (item.firstSets + item.secondSets) * 4 >= 20, !(0.35...0.65).contains(share) else { return nil }
        let less = share > 0.5 ? "ciągnięcia" : "pchania"
        return Insight(id: "patternBalance", module: module, kind: .patternBalance, title: "Mało \(less) wobec reszty góry ciała",
                       reason: "Na tydzień: pchanie \(NumberText.short(item.firstSets)), ciągnięcie \(NumberText.short(item.secondSets)) serii.",
                       evidence: [Evidence("Pchanie", item.firstSets, "serii/tydz.", period: "4 pełne tygodnie", samples: 4, nature: .calculated, inputs: [.forge]),
                                  Evidence("Ciągnięcie", item.secondSets, "serii/tydz.", period: "4 pełne tygodnie", samples: 4, nature: .calculated, inputs: [.forge])],
                       confidence: .medium, limitations: ["Równy podział to wygodny punkt odniesienia, a nie norma."], suggestion: "Dodaj jedno ćwiczenie \(less) w tygodniu.")
    }

    /// Workouts against the weekly goal in the profile.
    static func adherence(_ s: AgentSnapshot) -> Insight? {
        let weeks = VolumeAnalysis(sessions: s.sessions.towardGoal, weeks: 4, now: s.now, calendar: s.calendar).weeks
        guard s.weeklyWorkoutGoal > 0, weeks.count == 4 else { return nil }
        let done = weeks.map { min($0.workouts, s.weeklyWorkoutGoal) }.reduce(0, +), planned = 4 * s.weeklyWorkoutGoal
        let share = Double(done) / Double(planned), all = weeks.map(\.workouts).reduce(0, +)
        return Insight(id: "planAdherence", module: module, kind: .planAdherence, title: share >= 0.9 ? "Trzymasz się planu treningów" : "Treningów jest mniej niż w planie",
                       reason: "W 4 pełnych tygodniach: \(Plural.workouts(all)). Cel to \(s.weeklyWorkoutGoal) na tydzień.",
                       evidence: [Evidence("Treningi", Double(all), "", period: "4 pełne tygodnie", samples: 4, nature: .calculated, inputs: [.forge]),
                                  Evidence("Cel", Double(s.weeklyWorkoutGoal), "na tydzień", period: "profil", samples: 1, nature: .measured, inputs: [.manual])],
                       confidence: .high, limitations: ["Liczą się tylko treningi zapisane w FORGE."], priority: share < 0.7 ? .goal : .confident,
                       suggestion: share < 0.7 ? "Zmniejsz cel w profilu do liczby, którą realnie utrzymasz, albo wpisz stałe dni treningu." : nil)
    }

    /// Too many sets at the limit.
    static func effort(_ s: AgentSnapshot) -> Insight? {
        let sets = s.sessions(from: s.day(27), to: .distantFuture).flatMap(\.exercises).flatMap(\.workingSets), rated = sets.compactMap(\.rpe)
        guard rated.count >= 20, let average = AgentMath.average(rated) else { return nil }
        let limit = Double(rated.count { $0 >= 9.5 }) / Double(rated.count)
        guard limit >= 0.4 else { return nil }
        return Insight(id: "effort", module: module, kind: .effort, title: "Dużo serii robisz na granicy sił",
                       reason: "RPE 9,5 lub więcej ma \(AgentMath.percent(limit)) ocenionych serii. Średnie RPE: \(NumberText.short(average)).",
                       evidence: [Evidence("Serie z RPE od 9,5", limit * 100, "%", period: "ostatnie 28 dni", samples: rated.count, nature: .calculated, inputs: [.forge])],
                       confidence: rated.count * 2 >= sets.count ? .medium : .low, dataCompleteness: Double(rated.count) / Double(max(1, sets.count)),
                       limitations: ["RPE to Twoja własna ocena."], suggestion: "W większości serii zostaw 1–3 powtórzenia w zapasie.")
    }

    /// Finds the sharpest facts that can go with a result that doesn't grow. They are not proven causes.
    static func companions(of t: StrengthTrend, _ s: AgentSnapshot) -> [Insight] {
        let history = s.sessions.prefix(30).compactMap { session in session.performance(of: t.exerciseID, variant: t.variant).map { (session.date, $0) } }.prefix(6)
        var out: [Insight] = []
        let rests = history.flatMap { $0.1.workingSets }.compactMap(\.restedSeconds).filter { $0 > 0 }.map(Double.init)
        if rests.count >= 6, let rest = AgentMath.median(rests), rest < 90 {
            out.append(Insight(id: "shortRest.\(t.exerciseID)", module: module, kind: .effort, title: "Przerwy w tym ćwiczeniu są krótkie", reason: "Środkowa przerwa trwa \(NumberText.duration(Int(rest))).",
                               evidence: [Evidence("Przerwa między seriami", rest, "min:s", period: "ostatnie treningi", samples: rests.count, nature: .measured, inputs: [.forge])],
                               confidence: .medium, limitations: ["To zbieżność, a nie dowód przyczyny."], suggestion: "Przy ciężkich seriach odpocznij 2–3 minuty."))
        }
        let rpe = history.flatMap { $0.1.workingSets }.compactMap(\.rpe)
        if rpe.count >= 6, let average = AgentMath.average(rpe), average >= 9.3 || average <= 6.5 {
            out.append(Insight(id: "exerciseEffort.\(t.exerciseID)", module: module, kind: .effort, title: average > 8 ? "Prawie każda seria jest na granicy sił" : "Serie są dość lekkie",
                               reason: "Średnie RPE wynosi \(NumberText.short(average)).",
                               evidence: [Evidence("Średnie RPE", average, "", period: "ostatnie treningi", samples: rpe.count, nature: .calculated, inputs: [.forge])],
                               confidence: .medium, limitations: ["To zbieżność, a nie dowód przyczyny."], suggestion: average > 8 ? "Zostaw 1–2 powtórzenia w zapasie." : "Podejdź bliżej granicy: zostaw 1–3 powtórzenia w zapasie."))
        }
        if history.count >= 4, let first = history.last?.0, let last = history.first?.0 {
            let gap = Double(AgentMath.days(from: first, to: last, s.calendar)) / Double(history.count - 1)
            if gap > 8 {
                out.append(Insight(id: "rare.\(t.exerciseID)", module: module, kind: .planAdherence, title: "Robisz to ćwiczenie rzadko", reason: "Średnio co \(NumberText.short(gap, decimals: 0)) dni.",
                                   evidence: [Evidence("Odstęp między treningami", gap, "dni", period: "ostatnie treningi", samples: history.count, nature: .calculated, inputs: [.forge])],
                                   confidence: .medium, limitations: ["To zbieżność, a nie dowód przyczyny."], suggestion: "Rób je co najmniej raz w tygodniu."))
            }
        }
        return out
    }

    /// Main muscles only: days since the last working set. A muscle that never was a main one is missing.
    public static func daysSinceTrained(_ sessions: [SessionRecord], now: Date, calendar: Calendar = .current) -> [MuscleGroup: Int] {
        var out: [MuscleGroup: Int] = [:]
        for session in sessions where session.date <= now {
            let days = AgentMath.days(from: session.date, to: now, calendar)
            for exercise in session.exercises where !exercise.workingSets.isEmpty {
                for part in exercise.muscles where part.role == .primary { out[part.muscle] = min(out[part.muscle] ?? .max, days) }
            }
        }
        return out
    }
}
