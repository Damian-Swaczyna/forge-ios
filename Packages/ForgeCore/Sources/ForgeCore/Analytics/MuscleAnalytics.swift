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
        MuscleGroup.allCases.filter { $0.isMajor && (loads[$0]?.effectiveSets ?? 0) < weeklyTarget * share }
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
        loads.compactMapValues { load in
            guard load.effectiveSets > 0, weeklyTarget > 0 else { return nil }
            return primaryIntensity * (0.2 + 0.8 * min(1, load.effectiveSets / weeklyTarget))
        }
    }
}
