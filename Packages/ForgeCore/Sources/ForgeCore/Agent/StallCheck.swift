import Foundation

/// The most likely reason why a result stands still, out of what FORGE knows. Everything that was looked at is listed, also what is unknown.
public struct StallCheck: Equatable, Sendable {
    public enum Factor: String, CaseIterable, Sendable, Identifiable {
        case rest, sets, gap, protein, sleep
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .rest: "Przerwy"
            case .sets: "Liczba serii"
            case .gap: "Odstęp między treningami"
            case .protein: "Białko"
            case .sleep: "Sen"
            }
        }
    }
    public enum State: Equatable, Sendable { case reason, fine, unknown }
    public struct Item: Equatable, Sendable, Identifiable {
        public var factor: Factor
        public var state: State
        /// What was found, or what is missing.
        public var detail: String
        /// How far it is from fine, 0 to 1. Decides which reason comes first.
        var severity = 0.0
        public var id: Factor { factor }
    }

    public static let minimumTimedWorkouts = 2, minimumFoodDays = 7, minimumNights = 7
    public static let hoursOfSleep = 7.0, longGap = 7.0

    public var items: [Item]
    /// Days that the check looks back.
    public var days: Int
    /// Rest to try, in seconds. Only when rest is the main reason.
    public var suggestedRest: Int?

    /// Nil when nothing that was checked looks wrong.
    public var main: Item? { items.filter { $0.state == .reason }.max { $0.severity < $1.severity } }
    public var title: String {
        switch main?.factor {
        case .rest: "Za krótkie przerwy"
        case .sets: "Za mało serii"
        case .gap: "Za długie odstępy"
        case .protein: "Za mało białka"
        case .sleep: "Za mało snu"
        case nil: "Nie widzę powodu w danych"
        }
    }
    public var advice: String {
        switch main?.factor {
        case .rest: "Wydłuż przerwy między seriami tego ćwiczenia."
        case .sets: "Dodaj jedną serię na tę partię w każdym treningu."
        case .gap: "Zrób to ćwiczenie albo inne na tę samą partię częściej niż raz w tygodniu."
        case .protein: "Dodaj porcję białka do posiłku, w którym jest go najmniej."
        case .sleep: "Połóż się pół godziny wcześniej przez najbliższe tygodnie."
        case nil: items.contains { $0.state == .unknown } ? "Części danych brakuje. Możesz też zmienić zakres powtórzeń." : "Zmień zakres powtórzeń albo ćwiczenie na podobne."
        }
    }

    /// Nil unless the result stands still or falls.
    public init?(_ trend: StrengthTrend, in s: AgentSnapshot) {
        guard trend.status == .stalled || trend.status == .falling, let first = trend.points.suffix(StrengthTrend.minimumSessions).first?.date else { return nil }
        days = max(14, s.daysSince(first))
        let start = s.day(days), window = s.sessions.filter { $0.date >= start }
        let own = window.compactMap { $0.performance(of: trend.exerciseID, variant: trend.variant) }
        let muscles = Set((own.first?.muscles ?? []).filter { $0.role == .primary }.map(\.muscle))
        let rest = Self.rest(own)
        suggestedRest = nil
        items = [rest.item, Self.sets(muscles, s), Self.gap(muscles, window, s), Self.protein(s, days: days), Self.sleep(s, days: days)]
        if main?.factor == .rest { suggestedRest = rest.suggestion }
    }

    private static func rest(_ own: [ExerciseRecord]) -> (item: Item, suggestion: Int?) {
        let runs = own.compactMap(SessionReview.fatigue), timed = runs.filter { $0.restSeconds != nil }
        guard timed.count >= minimumTimedWorkouts, let seconds = AgentMath.median(timed.compactMap { $0.restSeconds.map(Double.init) }), let drop = AgentMath.median(timed.map(\.drop)) else {
            return (Item(factor: .rest, state: .unknown, detail: "za mało zmierzonych przerw"), nil)
        }
        let text = "\(NumberText.duration(Int(seconds))), spadek \(AgentMath.percent(drop))"
        guard drop >= 0.3, seconds < 150 else { return (Item(factor: .rest, state: .fine, detail: text), nil) }
        return (Item(factor: .rest, state: .reason, detail: text, severity: min(1, 0.5 + (drop - 0.3) + (150 - seconds) / 300)), min(180, (Int(seconds) + 45) / 15 * 15))
    }

    private static func sets(_ muscles: Set<MuscleGroup>, _ s: AgentSnapshot) -> Item {
        let analysis = VolumeAnalysis(sessions: s.sessions, weeks: 4, now: s.now, weighting: s.weighting, calendar: s.calendar)
        guard analysis.weeks.count >= 2, s.weeklySetTarget > 0, let muscle = muscles.max(by: { (analysis.average($0), $1.rawValue) < (analysis.average($1), $0.rawValue) }) else {
            return Item(factor: .sets, state: .unknown, detail: "za mało pełnych tygodni")
        }
        let average = analysis.average(muscle), share = average / s.muscleGoals[muscle]
        let text = "\(muscle.name.lowercased()): \(NumberText.short(average)) z celu \(NumberText.short(s.muscleGoals[muscle]))"
        return share < 0.6 ? Item(factor: .sets, state: .reason, detail: text, severity: min(1, 0.5 + (0.6 - share))) : Item(factor: .sets, state: .fine, detail: text)
    }

    /// Any exercise for the same main muscle counts, not only this one.
    private static func gap(_ muscles: Set<MuscleGroup>, _ window: [SessionRecord], _ s: AgentSnapshot) -> Item {
        let dates = window.filter { session in session.exercises.contains { e in !e.workingSets.isEmpty && e.muscles.contains { $0.role == .primary && muscles.contains($0.muscle) } } }.map(\.date).sorted()
        let gaps = zip(dates, dates.dropFirst()).map { Double(AgentMath.days(from: $0, to: $1, s.calendar)) }
        guard gaps.count >= 3, let average = AgentMath.average(gaps) else { return Item(factor: .gap, state: .unknown, detail: "za mało treningów") }
        let text = "średnio \(NumberText.short(average)) dnia"
        return average > longGap ? Item(factor: .gap, state: .reason, detail: text, severity: min(1, 0.5 + (average - longGap) / 14)) : Item(factor: .gap, state: .fine, detail: text)
    }

    private static func protein(_ s: AgentSnapshot, days: Int) -> Item {
        let known = DietAnalyst.period(s, from: days, to: 0).proteinDays
        guard s.target.protein > 0 else { return Item(factor: .protein, state: .unknown, detail: "brak celu białka w profilu") }
        guard known.count >= minimumFoodDays, let average = AgentMath.average(known.map(\.total.protein)) else {
            return Item(factor: .protein, state: .unknown, detail: "pełne dni: \(known.count) z \(minimumFoodDays) potrzebnych")
        }
        let share = average / s.target.protein, text = "średnio \(Int(average.rounded())) g z \(Int(s.target.protein.rounded())) g"
        return share < 0.8 ? Item(factor: .protein, state: .reason, detail: text, severity: min(1, 0.5 + (0.8 - share))) : Item(factor: .protein, state: .fine, detail: text)
    }

    private static func sleep(_ s: AgentSnapshot, days: Int) -> Item {
        let nights = s.sleep.filter { $0.date >= s.day(days) && $0.date <= s.now }
        guard nights.count >= minimumNights, let average = AgentMath.average(nights.map(\.value)) else {
            return Item(factor: .sleep, state: .unknown, detail: nights.isEmpty ? "brak danych z Apple Zdrowia" : "noce: \(nights.count) z \(minimumNights) potrzebnych")
        }
        let text = "średnio \(Coach.hoursText(average))"
        return average < hoursOfSleep ? Item(factor: .sleep, state: .reason, detail: text, severity: min(1, 0.4 + (hoursOfSleep - average) / 4)) : Item(factor: .sleep, state: .fine, detail: text)
    }
}
