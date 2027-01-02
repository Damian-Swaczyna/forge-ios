import Foundation

/// One calendar month in short: what grew, what stands still and one thing to improve.
public struct MonthSummary: Hashable, Sendable {
    public struct Lift: Hashable, Sendable, Identifiable {
        public var id: String
        public var name: String
        public var metric: StrengthMetric
        /// Best result of the month before and of this month.
        public var before: Double
        public var after: Double
        public var change: Double { before > 0 ? after / before - 1 : 0 }
    }
    public struct Totals: Hashable, Sendable {
        public var workouts = 0
        public var sets = 0
        public var volumeKg = 0.0
        public var cardioMinutes = 0
    }

    public static let growth = 0.015
    /// Workouts with an exercise that a month needs before its best result says something.
    public static let minimumWorkouts = 2

    public var start: Date
    /// The month is still running, so it can't be compared as a whole.
    public var isRunning: Bool
    public var now: Totals
    public var before: Totals
    /// Best first.
    public var growing: [Lift]
    /// Everything that didn't grow.
    public var standing: [Lift]
    /// Smoothed change of the body weight within the month, in kilograms.
    public var weightChange: Double?
    public var improvement: String

    /// The month before the running one, unless nothing was trained in it.
    public static func suggestedMonth(_ s: AgentSnapshot) -> Date {
        let current = s.calendar.dateInterval(of: .month, for: s.now)?.start ?? s.now
        guard let last = s.calendar.date(byAdding: .month, value: -1, to: current) else { return current }
        return s.sessions.contains { $0.date >= last && $0.date < current } ? last : current
    }

    public init?(_ s: AgentSnapshot, month: Date) {
        guard let interval = s.calendar.dateInterval(of: .month, for: month), let previous = s.calendar.date(byAdding: .month, value: -1, to: interval.start) else { return nil }
        let own = s.sessions(from: interval.start, to: interval.end), old = s.sessions(from: previous, to: interval.start)
        start = interval.start
        isRunning = interval.end > s.now
        now = Self.totals(own)
        before = Self.totals(old)

        struct Key: Hashable { let id: String; let variant: String }
        func performances(_ sessions: [SessionRecord]) -> [Key: [ExerciseRecord]] {
            var out: [Key: [ExerciseRecord]] = [:]
            for session in sessions {
                var seen = Set<Key>()
                for e in session.exercises where !e.workingSets.isEmpty && e.kind != .cardio {
                    if seen.insert(Key(id: e.exerciseID, variant: e.variant)).inserted { out[Key(id: e.exerciseID, variant: e.variant), default: []].append(e) }
                }
            }
            return out
        }
        let new = performances(own), past = performances(old), both = own + old
        let lifts = new.compactMap { key, records -> Lift? in
            guard let first = records.first, records.count >= Self.minimumWorkouts, (past[key]?.count ?? 0) >= Self.minimumWorkouts else { return nil }
            let metric: StrengthMetric = first.kind == .timed ? .longestHold : first.kind == .bodyweight && !records.contains { $0.workingSets.contains { $0.weightKg > 0 } } ? .mostReps : .estimatedOneRepMax
            let points = StrengthAnalytics.progression(metric, exerciseID: key.id, variant: key.variant, sessions: both)
            let a = points.filter { $0.date < interval.start }.map(\.value), b = points.filter { $0.date >= interval.start }.map(\.value)
            guard a.count >= Self.minimumWorkouts, b.count >= Self.minimumWorkouts, let from = a.max(), let to = b.max(), from > 0 else { return nil }
            return Lift(id: "\(key.id)|\(key.variant)", name: key.variant.isEmpty ? first.name : "\(first.name) (\(key.variant))", metric: metric, before: from, after: to)
        }.sorted { ($1.change, $0.name) < ($0.change, $1.name) }
        growing = lifts.filter { $0.change >= Self.growth }
        standing = lifts.filter { $0.change < Self.growth }

        let weight = s.weight.filter { $0.date >= interval.start && $0.date < interval.end }.map { Sample(date: $0.date, value: $0.value) }
        weightChange = weight.count >= 3 ? Trends.change(weight, since: nil) : nil
        improvement = Self.improvement(s, own, from: interval.start, to: min(interval.end, s.now), stuck: standing)
    }

    private static func totals(_ sessions: [SessionRecord]) -> Totals {
        let totals = sessions.map(StrengthAnalytics.totals)
        return Totals(workouts: sessions.count, sets: totals.map(\.sets).reduce(0, +), volumeKg: totals.map(\.volumeKg).reduce(0, +), cardioMinutes: totals.map(\.cardioSeconds).reduce(0, +) / 60)
    }

    /// The one thing that matters most: first coming at all, then muscles left out, then a lift that stands still.
    private static func improvement(_ s: AgentSnapshot, _ own: [SessionRecord], from: Date, to: Date, stuck: [Lift]) -> String {
        let weeks = max(1, to.timeIntervalSince(from) / (7 * 86_400)), strength = own.towardGoal.count, goal = Double(s.weeklyWorkoutGoal) * weeks
        guard !own.isEmpty else { return "W tym miesiącu nie ma zapisanego treningu. Zacznij od jednego." }
        if Double(strength) < goal * 0.75 {
            return "Regularność: \(Plural.text(strength, "trening siłowy", "treningi siłowe", "treningów siłowych")), a Twój cel to około \(Int(goal.rounded())). To da więcej niż każda zmiana ćwiczeń."
        }
        let loads = MuscleAnalytics.loads(own, weighting: s.weighting)
        let weakest = MuscleGroup.allCases.filter(\.isMajor).map { ($0, (loads[$0]?.effectiveSets ?? 0) / weeks) }.min { ($0.1 / max(0.1, s.muscleGoals[$0.0]), $0.0.rawValue) < ($1.1 / max(0.1, s.muscleGoals[$1.0]), $1.0.rawValue) }
        if s.weeklySetTarget > 0, let weakest, weakest.1 < s.muscleGoals[weakest.0] * 0.5 {
            return "\(weakest.0.name): średnio \(NumberText.short(weakest.1)) serii tygodniowo z celu \(NumberText.short(s.muscleGoals[weakest.0])). Dodaj jedno ćwiczenie na tę partię."
        }
        if let worst = stuck.last { return "\(worst.name) nie rośnie. Zmień jedną rzecz: dodaj serię, wydłuż przerwy albo zmień zakres powtórzeń." }
        return "Nic pilnego. Rób dalej to samo."
    }
}

/// The sentence above the charts: what changed in the last four weeks. Only what the data can say.
public enum ProgressHeadline {
    public static func text(_ s: AgentSnapshot) -> String {
        let trends = TrainingAnalyst.trends(s).filter { $0.status != .unclear }
        let growing = trends.count { $0.status == .growing }, stuck = trends.count - growing
        var parts: [String] = []
        if growing > 0 { parts.append("siła rośnie w \(growing) z \(trends.count) ćwiczeń") } else if stuck > 0 { parts.append("siła stoi w \(Plural.text(stuck, "ćwiczeniu", "ćwiczeniach", "ćwiczeniach"))") }
        let weight = s.weight.filter { $0.date >= s.day(27) }.map { Sample(date: $0.date, value: $0.value) }
        if weight.count >= 3, let change = Trends.change(weight, since: nil) {
            let shown = s.weightUnit.fromKg(abs(change))
            parts.append(shown < 0.3 ? "masa bez zmian" : "masa \(change < 0 ? "−" : "+")\(NumberText.short(shown)) \(s.weightUnit.rawValue)")
        }
        let now = s.sessions(from: s.day(27), to: .distantFuture).count
        if parts.count < 2, now > 0 { parts.append("\(Plural.workouts(now)) w 4 tygodnie") }
        guard !parts.isEmpty else { return "Zapisz kilka treningów, a pojawi się tu, co się zmienia." }
        let text = parts.joined(separator: ", ")
        return text.prefix(1).uppercased() + text.dropFirst() + "."
    }
}
