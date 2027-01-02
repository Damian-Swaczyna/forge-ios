import Foundation

/// What the last workouts with one exercise on one machine say, and what to do next. Needs three of them: one good or bad day decides nothing.
public struct ExerciseProgress: Hashable, Sendable {
    public enum Verdict: String, Sendable {
        /// Clearly better, or the same result with less effort.
        case progress
        /// The same result, for too short to call it a standstill.
        case steady
        /// Nothing better in at least four workouts over three weeks.
        case stagnation
        case drop
        /// More weight with clearly fewer repetitions, or the other way round.
        case mixed
        case tooLittle
        case paused

        public var title: String {
            switch self {
            case .progress: "Jest postęp"
            case .steady: "Wynik się utrzymuje"
            case .stagnation: "Wynik stoi"
            case .drop: "Wynik spadł"
            case .mixed: "Wynik niejednoznaczny"
            case .tooLittle: "Za mało treningów"
            case .paused: "Po przerwie"
            }
        }
    }
    public enum Advice: String, Sendable {
        case raise, stay, moreReps, easier, change, wait
        public var title: String {
            switch self {
            case .raise: "Zwiększ trudność"
            case .stay: "Zostań przy ciężarze"
            case .moreReps: "Dodaj powtórzenia"
            case .easier: "Zejdź o krok"
            case .change: "Zmień jedną rzecz"
            case .wait: "Zbieraj wyniki"
            }
        }
    }
    /// One workout: the hardest weight and the best set with it.
    public struct Point: Hashable, Sendable {
        public var date: Date
        public var weightKg: Double
        public var reps: Int
        public var seconds: Int
        public var sets: Int
        /// Average of the sets with the hardest weight. Nil when none has it.
        public var rpe: Double?
    }

    public static let needed = 3, standstillWorkouts = 4, standstillDays = 21

    public var exerciseID: String
    public var name: String
    public var variant: String
    public var kind: ExerciseKind
    /// Up to six workouts since the last long break, oldest first.
    public var points: [Point]
    public var verdict: Verdict
    /// What got better in the last three workouts, such as "powtórzenia z 12 do 14 przy tym samym ciężarze".
    public var gains: [String]
    /// True when the result didn't fall back on the way. Nil when there is no progress to judge.
    public var isStable: Bool?
    public var summary: String
    public var advice: Advice
    public var adviceText: String
    /// Things that limit or explain the result: gaps, missing effort, other machines.
    public var notes: [String]

    public var fullName: String { variant.isEmpty ? name : "\(name) (\(variant))" }

    /// Nil when the exercise was never done, and for cardio. `step` is what FORGE proposes for the next workout, so that both say the same.
    public init?(_ exerciseID: String, variant: String? = nil, sessions: [SessionRecord], now: Date, calendar: Calendar = .current, unit: WeightUnit = .kg, step: NextStep? = nil) {
        let sorted = sessions.filter { $0.date <= now }.sorted { $0.date < $1.date }
        guard let last = sorted.last(where: { $0.performance(of: exerciseID, variant: variant) != nil })?.performance(of: exerciseID, variant: variant), last.kind != .cardio else { return nil }
        let kind = last.kind
        (self.exerciseID, name, self.variant, self.kind) = (exerciseID, last.name, last.variant, kind)
        let same = sorted.compactMap { s in s.performance(of: exerciseID, kind: kind, variant: last.variant).map { (date: s.date, record: $0) } }
        var run: [(date: Date, record: ExerciseRecord)] = []
        for item in same {
            // After a long break the body starts from another place.
            if let previous = run.last, AgentMath.days(from: previous.date, to: item.date, calendar) > Coach.longBreak { run = [] }
            run.append(item)
        }
        let window = Array(run.suffix(6)), days = AgentMath.days(from: same[same.count - 1].date, to: now, calendar)
        points = window.map { item in
            let sets = item.record.workingSets
            let top = kind == .assisted ? sets.map(\.weightKg).min() ?? 0 : sets.map(\.weightKg).max() ?? 0
            let heavy = kind.usesReps ? sets.filter { StrengthAnalytics.weightKey($0.weightKg) == StrengthAnalytics.weightKey(top) } : sets
            return Point(date: item.date, weightKg: top, reps: heavy.map(\.reps).max() ?? 0, seconds: heavy.map(\.seconds).max() ?? 0, sets: sets.count, rpe: AgentMath.average(heavy.compactMap(\.rpe)))
        }

        func kg(_ value: Double) -> String { "\(NumberText.short(unit.fromKg(value), decimals: 2)) \(unit.rawValue)" }
        func result(_ p: Point) -> String {
            switch kind {
            case .timed: NumberText.duration(p.seconds)
            case .bodyweight where p.weightKg == 0: "\(p.reps) powt."
            case .assisted: "\(kg(p.weightKg)) pomocy × \(p.reps)"
            default: "\(kg(p.weightKg)) × \(p.reps)"
            }
        }

        // Facts that matter whatever the verdict is.
        var notes: [String] = []
        let others = Set(sorted.flatMap(\.exercises).filter { $0.exerciseID == exerciseID && !$0.workingSets.isEmpty && ($0.variant != last.variant || $0.kind != kind) }.map(\.variant)).count
        if others > 0 { notes.append("Wyniki z innych maszyn lub wersji nie są tu doliczane.") }
        let gaps = zip(window, window.dropFirst()).map { Double(AgentMath.days(from: $0.date, to: $1.date, calendar)) }
        if let gap = AgentMath.average(gaps), gaps.count >= 2, gap > 9 { notes.append("Między treningami mija średnio \(NumberText.short(gap, decimals: 0)) dni. Częstsza praca ułatwiłaby postęp.") }
        else if same.count > run.count { notes.append("Liczą się wyniki od ostatniej dłuższej przerwy.") }
        let hasEffort = points.suffix(3).allSatisfy { $0.rpe != nil }
        if !hasEffort { notes.append("Bez RPE w każdym treningu nie wiadomo, ile zapasu zostało.") }

        (gains, isStable) = ([], nil)
        guard days < Coach.longBreak else {
            (verdict, advice) = (.paused, step?.action == .lighter ? .easier : .stay)
            summary = "Ostatni trening z tym ćwiczeniem był \(Plural.text(days, "dzień", "dni", "dni")) temu: \(points.last.map(result) ?? "")."
            adviceText = step?.reason ?? "Najpierw powtórz ostatni wynik."
            self.notes = notes
            return
        }
        guard points.count >= Self.needed, let b = points.last else {
            (verdict, advice) = (.tooLittle, .wait)
            let left = Self.needed - points.count
            summary = "\(points.count == 1 ? "Jest jeden porównywalny trening" : "Są \(points.count) porównywalne treningi"). Ocena pojawi się po \(Self.needed), bo jeden trening może być przypadkiem."
            adviceText = "Zapisz jeszcze \(Plural.workouts(left)) na tej samej maszynie."
            self.notes = notes.filter { !$0.hasPrefix("Bez RPE") }
            return
        }
        let a = points[points.count - 3], records = window.map(\.record), n = records.count
        let pairs = zip(records, records.dropFirst()).map { StrengthAnalytics.compare($0, $1)?.result ?? .unclear }
        let overall = StrengthAnalytics.compare(records[n - 3], records[n - 1])?.result ?? .unclear

        // What changed from the first to the last of the three.
        var gains: [String] = []
        let sameWeight = StrengthAnalytics.weightKey(a.weightKg) == StrengthAnalytics.weightKey(b.weightKg)
        let isHeavier = !sameWeight && (kind == .assisted ? b.weightKg < a.weightKg : b.weightKg > a.weightKg)
        if kind == .timed { if b.seconds > a.seconds { gains.append("czas z \(NumberText.duration(a.seconds)) do \(NumberText.duration(b.seconds))") } }
        else if sameWeight { if b.reps > a.reps { gains.append("powtórzenia z \(a.reps) do \(b.reps)\(b.weightKg > 0 ? " przy tym samym ciężarze (\(kg(b.weightKg)))" : "")") } }
        else if isHeavier, b.reps >= a.reps { gains.append("\(kind == .assisted ? "pomoc maszyny" : "ciężar") z \(kg(a.weightKg)) do \(kg(b.weightKg))\(b.reps > a.reps ? ", a powtórzenia z \(a.reps) do \(b.reps)" : " przy \(b.reps) powt.")") }
        let easier = zip([a.rpe], [b.rpe]).contains { x, y in x.flatMap { x in y.map { x - $0 >= 1 } } ?? false }
        if overall == .same || overall == .better, easier, let x = a.rpe, let y = b.rpe { gains.append("wysiłek z RPE \(NumberText.short(x)) do \(NumberText.short(y)) przy tym samym lub lepszym wyniku") }
        if b.sets > a.sets, overall != .worse { gains.append("serie robocze z \(a.sets) do \(b.sets)") }

        // More weight for fewer repetitions needs the estimate, and only short sets have one.
        var estimate: Double?
        if overall == .unclear, kind == .weighted, max(a.reps, b.reps) <= StrengthAnalytics.maxRepsForOneRepMax,
           let x = StrengthAnalytics.estimatedOneRepMax(loadKg: a.weightKg, reps: a.reps), let y = StrengthAnalytics.estimatedOneRepMax(loadKg: b.weightKg, reps: b.reps), x > 0 { estimate = y / x - 1 }

        let fellBack = pairs.suffix(2).contains(.worse)
        let span = AgentMath.days(from: points[0].date, to: b.date, calendar)
        let neverBetter = n >= Self.standstillWorkouts && span >= Self.standstillDays && records.dropFirst().allSatisfy { StrengthAnalytics.compare(records[0], $0).map { $0.result == .same || $0.result == .worse } ?? false }
        switch overall {
        case .better: verdict = .progress
        case .same where easier: verdict = .progress
        case .unclear where (estimate ?? 0) >= StrengthTrend.growth: verdict = .progress
        case .unclear: verdict = .mixed
        case .worse: verdict = neverBetter && points.suffix(3).map(\.reps).max() == points[0].reps ? .stagnation : .drop
        case .same: verdict = neverBetter ? .stagnation : .steady
        }
        if verdict == .progress { isStable = !fellBack }

        let trail = points.suffix(3).map(result).joined(separator: ", ")
        switch verdict {
        case .progress where overall == .unclear:
            gains = ["ciężar z \(kg(a.weightKg)) do \(kg(b.weightKg))"] + gains
            summary = "Ostatnie trzy treningi: \(trail). Powtórzeń jest mniej, ale szacowana siła jest wyższa o \(AgentMath.percent(estimate ?? 0))."
        case .progress: summary = "W ostatnich trzech treningach lepsze: \(gains.joined(separator: "; ")).\(fellBack ? " Po drodze był słabszy dzień, więc postęp nie jest jeszcze stabilny." : " To stabilny postęp.")"
        case .mixed: summary = "Ostatnie trzy treningi: \(trail). \(isHeavier ? "Ciężar jest większy, ale powtórzeń jest mniej (z \(a.reps) do \(b.reps)). To nie musi być lepszy wynik." : "Ciężar jest mniejszy, a powtórzeń więcej. Tych wyników nie da się uczciwie porównać.")"
        case .stagnation: summary = "Od \(Plural.workouts(n)) i \(Plural.text(span, "dnia", "dni", "dni")) nie ma lepszego wyniku niż \(result(points[0]))."
        case .drop: summary = "Ostatnie trzy treningi: \(trail). Wynik jest słabszy. Jeden gorszy okres jeszcze o niczym nie przesądza."
        default: summary = "Ostatnie trzy treningi: \(trail). Wynik jest taki sam\(gains.isEmpty ? "" : ", a lepsze są: \(gains.joined(separator: "; "))"). Za wcześnie, żeby mówić o stagnacji."
        }
        // "powt." at the end of a sentence already has its dot.
        summary = summary.replacing("powt..", with: "powt.")
        self.gains = gains

        // The number comes from the same double progression as the next workout.
        let effort = b.rpe.map { $0 >= 9 ? " Ostatnio było ciężko (RPE \(NumberText.short($0))), więc wybierz najmniejszy krok." : " Ostatnie serie zostawiły zapas (RPE \(NumberText.short($0)))." }
            ?? " Zrób to, jeśli ostatnia seria nie była bliska upadku."
        switch (verdict, step?.action) {
        case (.drop, .addWeight), (.drop, .lessHelp), (.mixed, .addWeight), (.mixed, .lessHelp):
            (advice, adviceText) = (.stay, "Powtórz \(result(b)) i zwiększ trudność dopiero po równym treningu.")
        case (.stagnation, .keep), (.stagnation, .addReps), (.stagnation, .addTime):
            (advice, adviceText) = (.change, "Zmień jedną rzecz naraz: dodaj serię, wydłuż przerwy albo zmień zakres powtórzeń. Sprawdź po 3 treningach.")
        case (_, .addWeight): (advice, adviceText) = (.raise, "Możesz rozważyć \(kg(step!.weightKg)) × \(step!.reps).\(effort)")
        case (_, .lessHelp): (advice, adviceText) = (.raise, "Możesz rozważyć mniejszą pomoc: \(kg(step!.weightKg)).\(effort)")
        case (_, .addReps): (advice, adviceText) = (.moreReps, "Zostań przy \(step!.weightKg > 0 ? kg(step!.weightKg) : "tym samym ćwiczeniu") i celuj w \(step!.reps) powt. w każdej serii.")
        case (_, .addTime): (advice, adviceText) = (.moreReps, "Celuj w \(NumberText.duration(step!.seconds)).")
        case (_, .lighter): (advice, adviceText) = (.easier, step!.reason)
        case (_, .keep): (advice, adviceText) = (.stay, step!.reason)
        case (_, nil): (advice, adviceText) = (.stay, "Powtórz \(result(b)).")
        }
        self.notes = notes
    }
}
