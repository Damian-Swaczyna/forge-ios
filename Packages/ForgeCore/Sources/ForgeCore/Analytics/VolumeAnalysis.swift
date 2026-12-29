import Foundation

/// Training volume over several weeks. Weeks without training count as zero, because the plan was missed, not unknown.
public struct VolumeAnalysis: Sendable {
    public struct Week: Hashable, Sendable {
        public var start: Date
        public var sets: [MuscleGroup: Double]
    }
    public struct Balance: Hashable, Sendable {
        public var name: String
        public var first: String
        public var second: String
        public var firstSets: Double
        public var secondSets: Double
        /// Share of the first side. Nil when neither was trained.
        public var share: Double? { firstSets + secondSets > 0 ? firstSets / (firstSets + secondSets) : nil }
    }

    /// Oldest first. The running week is left out, because it isn't finished.
    public let weeks: [Week]

    public init(sessions: [SessionRecord], weeks count: Int, now: Date, weighting: MuscleWeighting = .init(), calendar: Calendar = .current) {
        guard let current = calendar.dateInterval(of: .weekOfYear, for: now)?.start, let oldest = sessions.map(\.date).min(),
              let firstWeek = calendar.dateInterval(of: .weekOfYear, for: oldest)?.start else {
            weeks = []
            return
        }
        // Weeks before the first workout ever are not missed weeks.
        weeks = stride(from: count, through: 1, by: -1).compactMap { back in
            guard let start = calendar.date(byAdding: .weekOfYear, value: -back, to: current), start >= firstWeek,
                  let end = calendar.date(byAdding: .weekOfYear, value: 1, to: start) else { return nil }
            return Week(start: start, sets: MuscleAnalytics.loads(sessions.filter { $0.date >= start && $0.date < end }, weighting: weighting).mapValues(\.effectiveSets))
        }
    }

    /// Effective sets of a muscle per week.
    public func average(_ muscle: MuscleGroup) -> Double {
        weeks.isEmpty ? 0 : weeks.map { $0.sets[muscle] ?? 0 }.reduce(0, +) / Double(weeks.count)
    }
    public func trend(_ muscle: MuscleGroup) -> [Sample] { weeks.map { Sample(date: $0.start, value: $0.sets[muscle] ?? 0) } }

    public var balances: [Balance] {
        func sum(_ muscles: [MuscleGroup]) -> Double { muscles.map(average).reduce(0, +) }
        return [
            Balance(name: "Góra ciała", first: "Pchanie", second: "Ciągnięcie",
                    firstSets: sum([.chest, .frontDelts, .triceps]), secondSets: sum([.lats, .rhomboids, .rearDelts, .biceps])),
            Balance(name: "Uda", first: "Przód", second: "Tył", firstSets: sum([.quads]), secondSets: sum([.hamstrings])),
            Balance(name: "Całe ciało", first: "Góra", second: "Nogi",
                    firstSets: sum([.chest, .frontDelts, .sideDelts, .rearDelts, .biceps, .triceps, .lats, .rhomboids, .traps]), secondSets: sum([.quads, .glutes, .hamstrings, .calves, .adductors])),
        ]
    }
}
