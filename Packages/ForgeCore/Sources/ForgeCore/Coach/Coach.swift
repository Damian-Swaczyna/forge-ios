import Foundation

/// What to use in the next workout for one exercise.
public struct NextStep: Hashable, Sendable {
    public enum Action: String, Sendable { case addWeight, addReps, lessHelp, addTime, keep, lighter }
    public var exerciseID: String
    public var name: String
    public var kind: ExerciseKind
    public var action: Action
    /// Weight on the bar, added weight or assistance.
    public var weightKg: Double
    public var reps: Int
    public var seconds: Int
    public var reason: String
}

/// Steps of the weight in kilograms, set by the user for one exercise on one machine.
public enum WeightSteps {
    public static func key(_ exerciseID: String, _ variant: String) -> String { "\(exerciseID)|\(variant)" }
    /// Common steps in the user's own unit.
    public static let choices: [Double] = [1, 1.25, 2, 2.5, 4, 5, 6, 7, 7.5, 10, 15, 20]
    /// Kilograms for a step typed in the user's unit. Nil when no machine could have it.
    public static func kg(_ value: Double, _ unit: WeightUnit) -> Double? { value.isFinite && value >= 0.1 && value <= 100 ? unit.toKg(value) : nil }
}

/// Fixed rules on the phone. Every rule stays silent when its data is missing: no meals logged is not "no protein eaten".
public enum Coach {
    /// Hours covered by at least one interval. The Watch and the iPhone can both record the same night.
    public static func hours(_ intervals: [DateInterval]) -> Double {
        var total = 0.0
        var end = Date.distantPast
        for interval in intervals.sorted(by: { $0.start < $1.start }) where interval.end > end {
            total += interval.end.timeIntervalSince(max(interval.start, end))
            end = interval.end
        }
        return total / 3600
    }

    /// The night before `day` lasts from 6 p.m. to 2 p.m.
    public static func night(before day: Date, calendar: Calendar = .current) -> DateInterval {
        let midnight = calendar.startOfDay(for: day)
        return DateInterval(start: midnight.addingTimeInterval(-6 * 3600), end: midnight.addingTimeInterval(14 * 3600))
    }
    /// Hours of sleep per night, dated by the morning. Nights without data are left out, because they are unknown, not sleepless.
    public static func nights(_ periods: [DateInterval], days: Int, now: Date, calendar: Calendar = .current) -> [Sample] {
        (0..<days).reversed().compactMap { back in
            guard let day = calendar.date(byAdding: .day, value: -back, to: calendar.startOfDay(for: now)) else { return nil }
            let night = night(before: day, calendar: calendar)
            let own = periods.compactMap { $0.intersection(with: night) }.filter { $0.duration > 0 }
            return own.isEmpty ? nil : Sample(date: day, value: hours(own))
        }
    }

    public struct Context: Sendable {
        public var now: Date
        /// Finished workouts, newest first, including the one that was just saved.
        public var history: [SessionRecord]
        /// Logged today. Nil when nothing was logged.
        public var eaten: Macros?
        /// Some of the food has no protein value, so the total is too low.
        public var isProteinIncomplete = false
        public var target: Macros
        /// Hours asleep in the last night. Nil without data.
        public var sleepHours: Double?
        public var weighting: MuscleWeighting
        public var weeklySetTarget: Double
        /// Goals of single muscles. Nil means `weeklySetTarget` for all.
        public var muscleGoals: MuscleGoals?

        public init(now: Date, history: [SessionRecord], eaten: Macros? = nil, target: Macros = Macros(), sleepHours: Double? = nil,
                    weighting: MuscleWeighting = .init(), weeklySetTarget: Double = 10) {
            self.now = now
            self.history = history
            self.eaten = eaten
            self.target = target
            self.sleepHours = sleepHours
            self.weighting = weighting
            self.weeklySetTarget = weeklySetTarget
        }
    }

    // MARK: Food, sleep, rest and balance

    /// What to do now, after a workout. The rules are the same as before `Insight` existed, only the format is shared.
    public static func advice(_ context: Context, calendar: Calendar = .current) -> [Insight] {
        [sleep(context), protein(context, calendar), calories(context, calendar), rest(context, calendar), muscles(context, calendar)].compactMap { $0 }
    }

    private static func sleep(_ c: Context) -> Insight? {
        guard let hours = c.sleepHours, hours > 0, hours < 7 else { return nil }
        return Insight(id: "sleep", module: .recovery, kind: .sleep, title: hours < 6 ? "Wyśpij się dzisiaj" : "Połóż się dziś trochę wcześniej",
                       reason: "Ostatniej nocy: \(hoursText(hours)). Dorosłym zaleca się co najmniej 7 godzin, a sen pomaga w regeneracji po treningu.",
                       evidence: [Evidence("Sen", hours, "h", period: "ostatnia noc", samples: 1, nature: .estimated, inputs: [.appleHealth])],
                       confidence: .medium, limitations: ["Zegarek szacuje sen z ruchu i tętna."], suggestion: "Zaplanuj co najmniej 7 godzin snu.")
    }

    /// "5 h 30 min"
    public static func hoursText(_ hours: Double) -> String {
        let minutes = Int((hours * 60).rounded())
        return minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
    }

    /// Share of the day's food one can expect by now, with eating between 7 and 22.
    static func expectedShare(at date: Date, calendar: Calendar) -> Double {
        let time = Double(calendar.component(.hour, from: date)) + Double(calendar.component(.minute, from: date)) / 60
        return min(1, max(0, (time - 7) / 15))
    }

    private static func protein(_ c: Context, _ calendar: Calendar) -> Insight? {
        guard let eaten = c.eaten, eaten.kcal > 0, !c.isProteinIncomplete, c.target.protein > 0 else { return nil }
        let left = c.target.protein - eaten.protein
        // In the morning most of the protein is still ahead, and that is no shortage.
        guard left >= max(10, c.target.protein * 0.1), eaten.protein < c.target.protein * (expectedShare(at: c.now, calendar: calendar) - 0.1) || expectedShare(at: c.now, calendar: calendar) > 0.85 else { return nil }
        return Insight(id: "protein", module: .diet, kind: .protein, title: "Zjedz jeszcze około \(Int((left / 5).rounded() * 5)) g białka",
                       reason: "Zapisane dziś: \(Int(eaten.protein.rounded())) g z \(Int(c.target.protein)) g.",
                       evidence: [Evidence("Białko", eaten.protein, "g", period: "dzisiaj", samples: 1, nature: .calculated, inputs: [.forge, .manual]),
                                  Evidence("Cel białka", c.target.protein, "g", period: "dziennie", samples: 1, nature: .measured, inputs: [.manual])],
                       confidence: .medium, limitations: ["Liczą się tylko zapisane posiłki."], suggestion: "Dodaj do następnego posiłku źródło białka.")
    }

    private static func calories(_ c: Context, _ calendar: Calendar) -> Insight? {
        guard let eaten = c.eaten, eaten.kcal > 0, c.target.kcal > 0 else { return nil }
        let left = c.target.kcal - eaten.kcal
        // Under-eating is only worth a word when most of the day's food is still missing, and the day is not young.
        guard left > c.target.kcal * 0.4, eaten.kcal < c.target.kcal * (expectedShare(at: c.now, calendar: calendar) - 0.25) else { return nil }
        return Insight(id: "calories", module: .diet, kind: .calories, title: "Zaplanuj porządny posiłek po treningu",
                       reason: "Zapisane dziś: \(Int(eaten.kcal.rounded())) kcal z \(Int(c.target.kcal)) kcal.",
                       evidence: [Evidence("Kalorie", eaten.kcal, "kcal", period: "dzisiaj", samples: 1, nature: .calculated, inputs: [.forge, .manual]),
                                  Evidence("Cel kalorii", c.target.kcal, "kcal", period: "dziennie", samples: 1, nature: .measured, inputs: [.manual])],
                       confidence: .medium, limitations: ["Liczą się tylko zapisane posiłki."], suggestion: "Zjedz pełny posiłek w ciągu kilku godzin.")
    }

    /// Days in a row with training, ending today.
    private static func rest(_ c: Context, _ calendar: Calendar) -> Insight? {
        let days = Set(c.history.map { calendar.startOfDay(for: $0.date) })
        var streak = 0
        var day = calendar.startOfDay(for: c.now)
        while days.contains(day), let before = calendar.date(byAdding: .day, value: -1, to: day) {
            streak += 1
            day = before
        }
        guard streak >= 4 else { return nil }
        return Insight(id: "rest", module: .recovery, kind: .restDay, title: "Zrób jutro dzień przerwy", reason: "To \(streak). dzień treningu z rzędu.",
                       evidence: [Evidence("Dni treningu z rzędu", Double(streak), "", period: "do dzisiaj", samples: streak, nature: .calculated, inputs: [.forge])],
                       confidence: .medium, priority: .safety, suggestion: "Zostaw jutro bez treningu siłowego.")
    }

    /// Muscles left behind in the last 7 days. Needs two weeks of history, otherwise everything would look neglected.
    private static func muscles(_ c: Context, _ calendar: Calendar) -> Insight? {
        guard let oldest = c.history.map(\.date).min(), let week = calendar.date(byAdding: .day, value: -7, to: c.now),
              let twoWeeks = calendar.date(byAdding: .day, value: -14, to: c.now), oldest <= twoWeeks else { return nil }
        let recent = c.history.filter { $0.date > week && $0.date <= c.now }
        let loads = MuscleAnalytics.loads(recent, weighting: c.weighting)
        let goals = c.muscleGoals ?? MuscleGoals(usual: c.weeklySetTarget)
        let behind = MuscleAnalytics.undertrained(loads, goals: goals)
            .sorted { (loads[$0]?.effectiveSets ?? 0) < (loads[$1]?.effectiveSets ?? 0) }.prefix(3)
        guard !behind.isEmpty else { return nil }
        let list = behind.map { "\($0.name.lowercased()) \(NumberText.short(loads[$0]?.effectiveSets ?? 0)) z \(NumberText.short(goals[$0]))" }.joined(separator: ", ")
        let names = behind.map { $0.name.lowercased() }.joined(separator: ", ")
        return Insight(id: "muscles", module: .training, kind: .muscles, title: "Następnym razem dołóż: \(names)",
                       reason: "Serie z ostatnich 7 dni: \(list).",
                       evidence: behind.map { Evidence($0.name, loads[$0]?.effectiveSets ?? 0, "serii", period: "ostatnie 7 dni", samples: recent.count, nature: .estimated, inputs: [.forge]) },
                       confidence: .medium, limitations: [MuscleAnalytics.limitation], suggestion: "Dodaj po 2–3 serie na: \(names).")
    }

    // MARK: Next workout

    /// Days without an exercise after which its last result is no longer a starting point for more.
    public static let longBreak = 21, veryLongBreak = 28

    /// Double progression: first more repetitions with the same weight, then more weight.
    /// `history` holds the earlier results of the same exercise on the same machine, newest first. It shows how the weights go up there.
    /// `range` is the one from the plan. Without it, 6 or 12 repetitions are the aim, depending on what was done.
    /// After a long break the weight is never raised: first the old one is repeated, or a lighter one after more than four weeks.
    /// `machineStep` is the step the user set for this machine. It wins over the one read from the history and over the common one.
    public static func nextStep(for exercise: ExerciseRecord, previous: ExerciseRecord?, unit: WeightUnit = .kg, daysSince: Int? = nil, range: ClosedRange<Int>? = nil,
                                history: [ExerciseRecord] = [], machineStep: Double? = nil) -> NextStep? {
        let sets = exercise.workingSets
        // How far or how long to go is not a matter of double progression.
        guard !sets.isEmpty, exercise.kind != .cardio else { return nil }
        let chosen = machineStep.flatMap { $0 > 0 ? $0 : nil }, own = chosen ?? ownIncrement([exercise] + history, unit)
        if let days = daysSince, days >= longBreak { return stepAfterBreak(exercise, sets, days: days, unit, own, chosen) }
        if exercise.kind == .weighted, let usual = history.prefix(3).first(where: { heaviest($0) > heaviest(exercise) && sets.count * 2 <= $0.workingSets.count }) {
            let reps = usual.workingSets.filter { $0.weightKg == heaviest(usual) }.map(\.reps).min() ?? 0
            return step(exercise, .keep, weight: heaviest(usual), reps: reps, "Ostatnio było lżej i krócej niż zwykle, więc wróć do ciężaru z wcześniejszego treningu.")
        }
        let limit = "Ostatnio było na granicy sił (RPE 9,5 lub więcej)."
        let hard = sets.compactMap(\.rpe).max().map { $0 >= 9.5 } ?? false

        if exercise.kind == .timed {
            let best = sets.map(\.seconds).max() ?? 0
            return step(exercise, hard ? .keep : .addTime, seconds: hard ? best : best + 5, hard ? limit : "Najdłuższa seria trwała \(NumberText.duration(best)).")
        }
        // Sets with the most demanding weight. For assisted lifts that is the least help.
        let top = exercise.kind == .assisted ? sets.map(\.weightKg).min() ?? 0 : sets.map(\.weightKg).max() ?? 0
        let heavy = sets.filter { $0.weightKg == top }
        let low = heavy.map(\.reps).min() ?? 0, high = heavy.map(\.reps).max() ?? 0

        // Clearly fewer repetitions than last time with the same weight.
        if let old = previous?.workingSets.filter({ $0.weightKg == top }).map(\.reps).max(), old >= 5, Double(high) <= Double(old) * 0.7 {
            let reason = "Powtórzeń było wyraźnie mniej niż poprzednio: \(high) zamiast \(old)."
            return exercise.kind == .weighted && top > 0 ? step(exercise, .lighter, weight: lighter(top, exercise, unit, own), reps: old, reason)
                : step(exercise, .keep, weight: top, reps: old, reason)
        }
        if hard { return step(exercise, .keep, weight: top, reps: high, limit) }

        let goal = range?.upperBound ?? (high <= 6 ? 6 : 12), fresh = range?.lowerBound ?? (goal == 6 ? 4 : 8)
        guard low >= goal else { return step(exercise, .addReps, weight: top, reps: min(low + 1, goal), "Najsłabsza seria miała \(low) powt. Dojdź do \(goal) w każdej, a potem zwiększ trudność.") }
        // One heavy set followed by lighter ones is not enough for the next step. Sets that build up to the heaviest one are a different thing.
        if exercise.kind == .weighted, heavy.count * 2 < sets.count, let first = sets.firstIndex(where: { $0.weightKg == top }), sets[(first + 1)...].contains(where: { $0.weightKg < top }) {
            return step(exercise, .keep, weight: top, reps: fresh, "Najcięższych serii: \(heavy.count) z \(sets.count). Zrób tym ciężarem wszystkie, a dopiero potem go zwiększ.")
        }
        let done = "Każda najcięższa seria miała co najmniej \(goal) powt."
        switch exercise.kind {
        case .weighted:
            // 48.4 kg is not a multiple of the common step, so the next plate of this machine is anyone's guess.
            let isGuess = own == nil && abs(rounded(top, exercise, unit) - top) > 0.01
            return step(exercise, .addWeight, weight: tidy(top + (own ?? increment(exercise, unit))), reps: fresh, done + (isGuess ? " Weź najbliższy większy ciężar, jaki ma maszyna, albo ustaw jej skok w menu ćwiczenia." : ""))
        case .assisted: return top > 0 ? step(exercise, .lessHelp, weight: max(0, tidy(top - (chosen ?? (unit == .kg ? 5 : unit.toKg(10))))), reps: fresh, done) : step(exercise, .addReps, weight: 0, reps: low + 1, done)
        // Crunches and similar have no useful added weight, so they simply grow in repetitions.
        case .bodyweight: return exercise.bodyweightFraction > 0 ? step(exercise, .addWeight, weight: tidy(top + (chosen ?? (unit == .kg ? 2.5 : unit.toKg(5)))), reps: fresh, done) : step(exercise, .addReps, weight: top, reps: high + 1, done)
        case .timed, .cardio: return nil
        }
    }

    /// The last result once more, for a lighter week.
    public static func repeating(_ exercise: ExerciseRecord) -> NextStep? {
        let sets = exercise.workingSets, reason = "Lżejszy tydzień: ten sam ciężar, połowa serii."
        guard !sets.isEmpty, exercise.kind != .cardio else { return nil }
        if exercise.kind == .timed { return step(exercise, .keep, seconds: sets.map(\.seconds).max() ?? 0, reason) }
        let top = exercise.kind == .assisted ? sets.map(\.weightKg).min() ?? 0 : sets.map(\.weightKg).max() ?? 0
        return step(exercise, .keep, weight: top, reps: sets.filter { $0.weightKg == top }.map(\.reps).max() ?? 0, reason)
    }

    private static func stepAfterBreak(_ e: ExerciseRecord, _ sets: [SetRecord], days: Int, _ unit: WeightUnit, _ own: Double?, _ chosen: Double?) -> NextStep {
        let isLong = days > veryLongBreak
        let reason = "Ostatni raz \(Plural.text(days, "dzień", "dni", "dni")) temu. " + (isLong ? "Zacznij lżej i sprawdź, jak idzie, zanim znów zwiększysz trudność." : "Najpierw powtórz ostatni wynik, a dopiero potem go popraw.")
        if e.kind == .timed {
            let best = sets.map(\.seconds).max() ?? 0
            return step(e, isLong ? .lighter : .keep, seconds: isLong ? max(5, Int(Double(best) * 0.8 / 5) * 5) : best, reason)
        }
        let top = e.kind == .assisted ? sets.map(\.weightKg).min() ?? 0 : sets.map(\.weightKg).max() ?? 0
        let reps = sets.filter { $0.weightKg == top }.map(\.reps).max() ?? 0
        guard isLong else { return step(e, .keep, weight: top, reps: reps, reason) }
        switch e.kind {
        case .weighted where top > 0: return step(e, .lighter, weight: min(top, lighter(top, e, unit, own)), reps: reps, reason)
        // Lighter means more help from the machine.
        case .assisted: return step(e, .lighter, weight: tidy(top + (chosen ?? (unit == .kg ? 5 : unit.toKg(10)))), reps: reps, reason)
        case .bodyweight where top > 0 && chosen != nil: return step(e, .lighter, weight: lighter(top, e, unit, chosen), reps: reps, reason)
        case .bodyweight where top > 0: return step(e, .lighter, weight: (top * 0.9 / 1.25).rounded(.down) * 1.25, reps: reps, reason)
        default: return step(e, .lighter, weight: top, reps: max(1, Int(Double(reps) * 0.8)), reason)
        }
    }

    private static func step(_ e: ExerciseRecord, _ action: NextStep.Action, weight: Double = 0, reps: Int = 0, seconds: Int = 0, _ reason: String) -> NextStep {
        NextStep(exerciseID: e.exerciseID, name: e.name, kind: e.kind, action: action, weightKg: weight, reps: reps, seconds: seconds, reason: reason)
    }

    /// Smallest common step: dumbbells 2 kg a hand, leg exercises 5 kg, the rest 2.5 kg. In pounds 5, 10 and 5.
    public static func increment(_ e: ExerciseRecord, _ unit: WeightUnit) -> Double {
        let legs: Set<MuscleGroup> = [.quads, .glutes, .hamstrings, .calves]
        let isLegs = e.muscles.contains { $0.role == .primary && legs.contains($0.muscle) }
        guard unit == .kg else { return unit.toKg(isLegs && !e.isPerSide ? 10 : 5) }
        return e.isPerSide ? 2 : isLegs ? 5 : 2.5
    }

    private static func heaviest(_ e: ExerciseRecord) -> Double { e.workingSets.map(\.weightKg).max() ?? 0 }

    /// The step a stack of plates really has, taken from the weights used so far: 102, 108 and 114 kg say 6 kg.
    /// Nil with fewer than three weights, or when the usual gap is so wide that it says more about the person than about the machine.
    static func ownIncrement(_ records: [ExerciseRecord], _ unit: WeightUnit) -> Double? {
        guard let first = records.first, first.kind == .weighted else { return nil }
        let weights = Set(records.flatMap(\.workingSets).map { ($0.weightKg * 100).rounded() / 100 }).filter { $0 > 0 }.sorted()
        guard weights.count >= 3 else { return nil }
        var gaps: [Double: Int] = [:]
        for (a, b) in zip(weights, weights.dropFirst()) { gaps[((b - a) * 10).rounded() / 10, default: 0] += 1 }
        guard let best = gaps.max(by: { ($0.value, $1.key) < ($1.value, $0.key) })?.key, best >= 0.5, best <= 2 * increment(first, unit) + 0.1 else { return nil }
        // Pounds are stored as kilograms, so the gap goes back to whole pounds.
        return unit == .kg ? best : unit.toKg(unit.fromKg(best).rounded())
    }

    /// About a tenth less, in steps that the machine has.
    private static func lighter(_ kg: Double, _ e: ExerciseRecord, _ unit: WeightUnit, _ own: Double?) -> Double {
        guard let own else { return rounded(kg * 0.9, e, unit) }
        // Counted down from a weight that was really used. When nothing lighter is left, the weight stays.
        let less = kg - (kg * 0.1 / own - 0.0001).rounded(.up) * own
        return less > 0.001 ? tidy(less) : kg
    }

    /// Removes the noise of adding fractions, so that 0.1 + 0.2 stays 0.3.
    private static func tidy(_ kg: Double) -> Double { (kg * 1_000_000).rounded() / 1_000_000 }

    private static func rounded(_ kg: Double, _ e: ExerciseRecord, _ unit: WeightUnit) -> Double {
        let size = unit == .kg ? (e.isPerSide ? 2 : 2.5) : unit.toKg(5)
        return max(size, (kg / size + 0.0001).rounded(.down) * size)
    }
}
