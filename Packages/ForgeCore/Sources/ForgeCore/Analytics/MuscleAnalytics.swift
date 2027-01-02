import Foundation

/// How much a set counts towards a muscle, by the muscle's role. User-configurable.
public struct MuscleWeighting: Codable, Hashable, Sendable {
    public var primary: Double
    public var secondary: Double
    public init(primary: Double = 1, secondary: Double = 0.5) {
        self.primary = primary
        self.secondary = secondary
    }
    public func weight(_ involvement: MuscleInvolvement) -> Double {
        (involvement.role == .primary ? primary : secondary) * involvement.contribution
    }
}

public struct MuscleLoad: Hashable, Sendable, Identifiable {
    public var muscle: MuscleGroup
    /// Sets in which the muscle took part, in any role.
    public var rawSets = 0
    /// Sets after the role weights: 3 sets as a secondary muscle count as 1.5 by default.
    public var effectiveSets = 0.0
    public var effectiveVolumeKg = 0.0
    public var strongestRole: MuscleRole = .secondary
    public var sessionIDs: Set<UUID> = []
    public var exerciseNames: [String] = []
    public var id: MuscleGroup { muscle }
    public var frequency: Int { sessionIDs.count }
}

public enum MuscleAnalytics {
    /// Said wherever sets per muscle are shown.
    public static let limitation = "Praca mięśni jest szacowana z ćwiczeń i serii, a nie zmierzona."

    public static func loads(_ sessions: [SessionRecord], weighting: MuscleWeighting = .init()) -> [MuscleGroup: MuscleLoad] {
        var out: [MuscleGroup: MuscleLoad] = [:]
        for session in sessions {
            for exercise in session.exercises {
                let sets = exercise.workingSets
                guard !sets.isEmpty else { continue }
                let volume = StrengthAnalytics.totals(exercise, bodyweightKg: session.bodyweightKg).volumeKg
                for involvement in exercise.muscles {
                    let weight = weighting.weight(involvement)
                    var load = out[involvement.muscle] ?? MuscleLoad(muscle: involvement.muscle)
                    load.rawSets += sets.count
                    load.effectiveSets += Double(sets.count) * weight
                    load.effectiveVolumeKg += volume * weight
                    if involvement.role == .primary { load.strongestRole = .primary }
                    load.sessionIDs.insert(session.id)
                    if !load.exerciseNames.contains(exercise.name) { load.exerciseNames.append(exercise.name) }
                    out[involvement.muscle] = load
                }
            }
        }
        return out
    }

    /// Major muscles that got less than `share` of the weekly target.
    public static func undertrained(_ loads: [MuscleGroup: MuscleLoad], weeklyTarget: Double, share: Double = 0.4) -> [MuscleGroup] {
        undertrained(loads, goals: MuscleGoals(usual: weeklyTarget), share: share)
    }
    public static func undertrained(_ loads: [MuscleGroup: MuscleLoad], goals: MuscleGoals, share: Double = 0.4) -> [MuscleGroup] {
        MuscleGroup.allCases.filter { $0.isMajor && (loads[$0]?.effectiveSets ?? 0) < goals[$0] * share }
    }
}

/// Turns muscle loads into highlight strength (0...1) for the anatomy map.
public struct MuscleHighlighter: Hashable, Sendable {
    public var primaryIntensity: Double
    public var secondaryIntensity: Double
    public init(primaryIntensity: Double = 1, secondaryIntensity: Double = 0.45) {
        self.primaryIntensity = primaryIntensity
        self.secondaryIntensity = secondaryIntensity
    }

    /// One workout: the role alone decides.
    public func byRole(_ loads: [MuscleGroup: MuscleLoad]) -> [MuscleGroup: Double] {
        loads.mapValues { $0.strongestRole == .primary ? primaryIntensity : secondaryIntensity }
    }

    public func byRole(_ involvements: [MuscleInvolvement]) -> [MuscleGroup: Double] {
        involvements.reduce(into: [:]) { out, item in
            out[item.muscle] = max(out[item.muscle] ?? 0, item.role == .primary ? primaryIntensity : secondaryIntensity)
        }
    }

    /// A week: grows with the number of effective sets and is full once the target is reached.
    public func byVolume(_ loads: [MuscleGroup: MuscleLoad], weeklyTarget: Double) -> [MuscleGroup: Double] {
        byVolume(loads, goals: MuscleGoals(usual: weeklyTarget))
    }
    /// `weeks` makes the goals longer, for a period of several weeks.
    public func byVolume(_ loads: [MuscleGroup: MuscleLoad], goals: MuscleGoals, weeks: Double = 1) -> [MuscleGroup: Double] {
        loads.compactMapValues { load in
            let goal = goals[load.muscle] * weeks
            guard load.effectiveSets > 0, goal > 0 else { return nil }
            return primaryIntensity * (0.2 + 0.8 * min(1, load.effectiveSets / goal))
        }
    }

    /// Steps of the "days since training" map: up to that many days, how bright, and what the legend says.
    public static let recency: [(days: Int, intensity: Double, title: String)] = [(1, 1, "0–1 dzień"), (3, 0.7, "2–3 dni"), (6, 0.45, "4–6 dni"), (13, 0.2, "7–13 dni")]

    /// Brighter means trained more recently. After two weeks, or never, the muscle is dark. This is a calendar, not a measurement of recovery.
    public func byRecency(_ days: [MuscleGroup: Int]) -> [MuscleGroup: Double] {
        days.compactMapValues { day in Self.recency.first { day <= $0.days }.map { $0.intensity * primaryIntensity } }
    }
}

/// Sets per muscle in the last four weeks against the four before.
public struct MuscleComparison: Hashable, Sendable, Identifiable {
    public var muscle: MuscleGroup
    /// Effective sets per week.
    public var now: Double
    public var before: Double
    public var id: MuscleGroup { muscle }
    public var change: Double { now - before }

    /// Nil when there is no training in the older period to compare with.
    public static func fourWeeks(_ sessions: [SessionRecord], now: Date, weighting: MuscleWeighting = .init(), calendar: Calendar = .current) -> [MuscleComparison]? {
        let today = calendar.startOfDay(for: now)
        guard let middle = calendar.date(byAdding: .day, value: -27, to: today), let start = calendar.date(byAdding: .day, value: -55, to: today) else { return nil }
        let old = sessions.filter { $0.date >= start && $0.date < middle }
        guard !old.isEmpty else { return nil }
        let a = MuscleAnalytics.loads(sessions.filter { $0.date >= middle && $0.date <= now }, weighting: weighting), b = MuscleAnalytics.loads(old, weighting: weighting)
        return MuscleGroup.allCases.map { MuscleComparison(muscle: $0, now: (a[$0]?.effectiveSets ?? 0) / 4, before: (b[$0]?.effectiveSets ?? 0) / 4) }
            .filter { $0.now > 0 || $0.before > 0 }.sorted { (abs($0.change), $1.muscle.rawValue) > (abs($1.change), $0.muscle.rawValue) }
    }
}
