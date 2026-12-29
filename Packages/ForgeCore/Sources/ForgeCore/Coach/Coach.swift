import Foundation

/// One recommendation after a workout, together with the data it comes from.
public struct Advice: Identifiable, Hashable, Sendable {
    public enum Topic: String, Sendable { case protein, calories, sleep, progression, muscles, rest }
    public var id: String
    public var topic: Topic
    /// What to do, in a few words.
    public var title: String
    /// Why: the numbers behind it.
    public var reason: String
}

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

    public static func advice(_ context: Context, calendar: Calendar = .current) -> [Advice] {
        [sleep(context), protein(context), calories(context), rest(context, calendar), muscles(context, calendar)].compactMap { $0 }
    }

    private static func sleep(_ c: Context) -> Advice? {
        guard let hours = c.sleepHours, hours > 0, hours < 7 else { return nil }
        let minutes = Int((hours * 60).rounded())
        let slept = minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
        return Advice(id: "sleep", topic: .sleep, title: hours < 6 ? "Wyśpij się dzisiaj" : "Połóż się dziś trochę wcześniej",
                      reason: "Ostatniej nocy: \(slept). Dorosłym zaleca się co najmniej 7 godzin, a sen pomaga w regeneracji po treningu.")
    }

    private static func protein(_ c: Context) -> Advice? {
        guard let eaten = c.eaten, eaten.kcal > 0, !c.isProteinIncomplete, c.target.protein > 0 else { return nil }
        let left = c.target.protein - eaten.protein
        guard left >= max(10, c.target.protein * 0.1) else { return nil }
        return Advice(id: "protein", topic: .protein, title: "Zjedz jeszcze około \(Int((left / 5).rounded() * 5)) g białka",
                      reason: "Zapisane dziś: \(Int(eaten.protein.rounded())) g z \(Int(c.target.protein)) g.")
    }

    private static func calories(_ c: Context) -> Advice? {
        guard let eaten = c.eaten, eaten.kcal > 0, c.target.kcal > 0 else { return nil }
        let left = c.target.kcal - eaten.kcal
        // Under-eating is only worth a word when most of the day's food is still missing.
        guard left > c.target.kcal * 0.4 else { return nil }
        return Advice(id: "calories", topic: .calories, title: "Zaplanuj porządny posiłek po treningu",
                      reason: "Zapisane dziś: \(Int(eaten.kcal.rounded())) kcal z \(Int(c.target.kcal)) kcal.")
    }

    /// Days in a row with training, ending today.
    private static func rest(_ c: Context, _ calendar: Calendar) -> Advice? {
        let days = Set(c.history.map { calendar.startOfDay(for: $0.date) })
        var streak = 0
        var day = calendar.startOfDay(for: c.now)
        while days.contains(day), let before = calendar.date(byAdding: .day, value: -1, to: day) {
            streak += 1
            day = before
        }
        guard streak >= 4 else { return nil }
        return Advice(id: "rest", topic: .rest, title: "Zrób jutro dzień przerwy", reason: "To \(streak). dzień treningu z rzędu.")
    }

    /// Muscles left behind in the last 7 days. Needs two weeks of history, otherwise everything would look neglected.
    private static func muscles(_ c: Context, _ calendar: Calendar) -> Advice? {
        guard let oldest = c.history.map(\.date).min(), let week = calendar.date(byAdding: .day, value: -7, to: c.now),
              let twoWeeks = calendar.date(byAdding: .day, value: -14, to: c.now), oldest <= twoWeeks else { return nil }
        let loads = MuscleAnalytics.loads(c.history.filter { $0.date > week && $0.date <= c.now }, weighting: c.weighting)
        let behind = MuscleAnalytics.undertrained(loads, weeklyTarget: c.weeklySetTarget)
            .sorted { (loads[$0]?.effectiveSets ?? 0) < (loads[$1]?.effectiveSets ?? 0) }.prefix(3)
        guard !behind.isEmpty else { return nil }
        let list = behind.map { "\($0.name.lowercased()) \(NumberText.short(loads[$0]?.effectiveSets ?? 0))" }.joined(separator: ", ")
        return Advice(id: "muscles", topic: .muscles, title: "Następnym razem dołóż: \(behind.map { $0.name.lowercased() }.joined(separator: ", "))",
                      reason: "Serie z ostatnich 7 dni: \(list). Twój cel to \(NumberText.short(c.weeklySetTarget)) na partię.")
    }

    // MARK: Next workout

    /// Double progression: first more repetitions with the same weight, then more weight.
    public static func nextStep(for exercise: ExerciseRecord, previous: ExerciseRecord?, unit: WeightUnit = .kg) -> NextStep? {
        let sets = exercise.workingSets
        guard !sets.isEmpty else { return nil }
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
            return exercise.kind == .weighted && top > 0 ? step(exercise, .lighter, weight: rounded(top * 0.9, exercise, unit), reps: old, reason)
                : step(exercise, .keep, weight: top, reps: old, reason)
        }
        if hard { return step(exercise, .keep, weight: top, reps: high, limit) }

        let goal = high <= 6 ? 6 : 12
        guard low >= goal else { return step(exercise, .addReps, weight: top, reps: min(low + 1, goal), "Najsłabsza seria miała \(low) powt. Dojdź do \(goal) w każdej, a potem zwiększ trudność.") }
        let done = "Każda najcięższa seria miała co najmniej \(goal) powt."
        switch exercise.kind {
        case .weighted: return step(exercise, .addWeight, weight: top + increment(exercise, unit), reps: goal == 6 ? 4 : 8, done)
        case .assisted: return top > 0 ? step(exercise, .lessHelp, weight: max(0, top - (unit == .kg ? 5 : unit.toKg(10))), reps: 8, done) : step(exercise, .addReps, weight: 0, reps: low + 1, done)
        // Crunches and similar have no useful added weight, so they simply grow in repetitions.
        case .bodyweight: return exercise.bodyweightFraction > 0 ? step(exercise, .addWeight, weight: top + (unit == .kg ? 2.5 : unit.toKg(5)), reps: 8, done) : step(exercise, .addReps, weight: top, reps: high + 1, done)
        case .timed: return nil
        }
    }

    private static func step(_ e: ExerciseRecord, _ action: NextStep.Action, weight: Double = 0, reps: Int = 0, seconds: Int = 0, _ reason: String) -> NextStep {
        NextStep(exerciseID: e.exerciseID, name: e.name, kind: e.kind, action: action, weightKg: weight, reps: reps, seconds: seconds, reason: reason)
    }

    /// Smallest common step: dumbbells 2 kg a hand, leg exercises 5 kg, the rest 2.5 kg. In pounds 5, 10 and 5.
    static func increment(_ e: ExerciseRecord, _ unit: WeightUnit) -> Double {
        let legs: Set<MuscleGroup> = [.quads, .glutes, .hamstrings, .calves]
        let isLegs = e.muscles.contains { $0.role == .primary && legs.contains($0.muscle) }
        guard unit == .kg else { return unit.toKg(isLegs && !e.isPerSide ? 10 : 5) }
        return e.isPerSide ? 2 : isLegs ? 5 : 2.5
    }

    private static func rounded(_ kg: Double, _ e: ExerciseRecord, _ unit: WeightUnit) -> Double {
        let size = unit == .kg ? (e.isPerSide ? 2 : 2.5) : unit.toKg(5)
        return max(size, (kg / size + 0.0001).rounded(.down) * size)
    }
}
