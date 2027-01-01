import Foundation

/// What can be trained today. The next day of the plan comes first, but it is only the first choice, not the only one.
public struct WorkoutChoice: Hashable, Sendable, Identifiable {
    public enum Source: Hashable, Sendable {
        case plan(UUID)
        /// Exercises for the muscles with the least work in the last seven days.
        case gaps
    }
    public var source: Source
    public var name: String
    public var targets: [PlanTarget]
    public var isNext: Bool
    public init(source: Source, name: String, targets: [PlanTarget], isNext: Bool) {
        self.source = source
        self.name = name
        self.targets = targets
        self.isNext = isNext
    }
    public var id: String {
        switch source {
        case .plan(let id): id.uuidString
        case .gaps: "gaps"
        }
    }

    /// The days of the plan from the next one on, each once, and then a workout for the gaps of this week.
    public static func all(_ days: [PlanDayRecord], sessions: [SessionRecord], planned: [UUID: PlannedSession], gaps: AgentAnswer?) -> [WorkoutChoice] {
        var choices: [WorkoutChoice] = []
        if let next = TrainingPlanner.nextDay(days, sessions: sessions, planned: planned), let index = days.firstIndex(where: { $0.id == next.id }) {
            choices = (days[index...] + days[..<index]).filter { !$0.targets.isEmpty }.map { WorkoutChoice(source: .plan($0.id), name: $0.name, targets: $0.targets, isNext: $0.id == next.id) }
        }
        let targets = (gaps?.exercises ?? []).map { item in
            let definition = ExerciseCatalog.definition(item.exerciseID)
            let isTimed = (item.step?.kind ?? definition?.kind) == .timed
            return PlanTarget(exerciseID: item.exerciseID, name: item.name, kind: item.step?.kind ?? definition?.kind ?? .weighted, sets: 3, low: isTimed ? 30 : 8, high: isTimed ? 45 : 12)
        }
        if !targets.isEmpty { choices.append(WorkoutChoice(source: .gaps, name: "Zaległe mięśnie", targets: targets, isNext: choices.isEmpty)) }
        return choices
    }
}

/// A planned week with the same weights and half the sets, after many weeks in which the results stopped growing.
/// The weights stay, so the advice on progression and the charts of strength are not misled by it.
public enum LighterWeek {
    public static let days = 7, weeksNeeded = 6, pause = 42

    public struct Proposal: Hashable, Sendable {
        /// Exercises that stand still or fall.
        public var stuck: [String]
        public var judged: Int
        /// Weeks with training, out of the last eight.
        public var weeks: Int
        public var reason: String {
            "Wynik nie rośnie w \(stuck.count) z \(judged) ocenionych ćwiczeń, a trenujesz już \(Plural.text(weeks, "tydzień", "tygodnie", "tygodni")) bez lżejszego."
        }
    }

    public static func isActive(start: Date?, now: Date) -> Bool {
        start.map { now >= $0 && now < $0.addingTimeInterval(Double(days) * 86_400) } ?? false
    }
    /// Half the sets, rounded up, and never none.
    public static func sets(_ count: Int) -> Int { max(1, (count + 1) / 2) }

    /// Nil when there is no reason for it in the data. `last` is the start of the last lighter week.
    public static func proposal(_ s: AgentSnapshot, last: Date?) -> Proposal? {
        if let last, s.daysSince(last) < pause { return nil }
        // Someone who comes back after a week and a half off has just rested.
        guard let latest = s.sessions.first, s.daysSince(latest.date) <= 10 else { return nil }
        let weeks = (0..<8).count { back in s.sessions.contains { let days = s.daysSince($0.date); return days >= back * 7 && days < (back + 1) * 7 } }
        guard weeks >= weeksNeeded else { return nil }
        let judged = TrainingAnalyst.trends(s).filter { $0.status != .unclear }, stuck = judged.filter { $0.status != .growing }
        guard stuck.count >= 2, stuck.count * 2 >= judged.count else { return nil }
        return Proposal(stuck: stuck.map(\.fullName), judged: judged.count, weeks: weeks)
    }
}
