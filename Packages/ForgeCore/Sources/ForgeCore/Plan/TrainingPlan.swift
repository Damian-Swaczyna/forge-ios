import Foundation

/// One exercise of a plan day: how many working sets and in which range of repetitions, or seconds for a timed exercise and cardio.
public struct PlanTarget: Codable, Hashable, Sendable {
    public var exerciseID: String
    public var name: String
    public var kind: ExerciseKind
    public var sets: Int
    public var low: Int
    public var high: Int

    public init(exerciseID: String, name: String, kind: ExerciseKind = .weighted, sets: Int = 3, low: Int = 8, high: Int = 12) {
        self.exerciseID = exerciseID
        self.name = name
        self.kind = kind
        self.sets = max(1, sets)
        self.low = max(1, min(low, high))
        self.high = max(1, low, high)
    }

    public var range: ClosedRange<Int> { max(1, min(low, high))...max(1, low, high) }
    /// Such as "3 × 8–12" or "3 × 30–45 s".
    public var text: String {
        // Cardio is planned in minutes, once unless the user wants more.
        let (from, to) = kind == .cardio ? (low / 60, high / 60) : (low, high)
        let range = "\(from == to ? "\(from)" : "\(from)–\(to)")\(kind == .cardio ? " min" : kind == .timed ? " s" : "")"
        return kind == .cardio && sets == 1 ? range : "\(sets) × \(range)"
    }

    /// A target taken from what was really done, in the usual range that the best set falls into.
    public init?(from record: ExerciseRecord) {
        let sets = record.workingSets
        guard !sets.isEmpty else { return nil }
        let best = sets.map { record.kind.usesReps ? $0.reps : $0.seconds }.max() ?? 0
        let minutes = max(60, best / 60 * 60)
        let range = record.kind == .cardio ? (minutes, minutes) : record.kind == .timed ? (max(5, best), max(5, best) + 15) : best <= 6 ? (4, 6) : best <= 12 ? (8, 12) : (12, 15)
        self.init(exerciseID: record.exerciseID, name: record.name, kind: record.kind, sets: sets.count, low: range.0, high: range.1)
    }
}

/// One of the workouts that take turns, such as A and B.
public struct PlanDayRecord: Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var targets: [PlanTarget]
    public init(id: UUID = UUID(), name: String, targets: [PlanTarget]) {
        self.id = id
        self.name = name
        self.targets = targets
    }
}

/// What a workout was meant to be when it started. Later changes of the plan don't rewrite it.
public struct PlannedSession: Hashable, Sendable {
    public var dayID: UUID
    public var dayName: String
    public var targets: [PlanTarget]
    public init(dayID: UUID, dayName: String, targets: [PlanTarget]) {
        self.dayID = dayID
        self.dayName = dayName
        self.targets = targets
    }
}

/// A workout next to its plan.
public struct PlanFulfillment: Hashable, Sendable {
    public struct Item: Hashable, Sendable, Identifiable {
        public var target: PlanTarget
        public var doneSets: Int
        /// Sets that reached the lower end of the range.
        public var hitSets: Int
        public var id: String { target.exerciseID }
    }
    public var items: [Item]
    public var plannedSets: Int { items.map(\.target.sets).reduce(0, +) }
    /// Extra sets of one exercise don't make up for missing ones of another.
    public var doneSets: Int { items.map { min($0.doneSets, $0.target.sets) }.reduce(0, +) }
    public var skipped: [PlanTarget] { items.filter { $0.doneSets == 0 }.map(\.target) }
    public var share: Double { plannedSets == 0 ? 0 : Double(doneSets) / Double(plannedSets) }

    public init(_ session: SessionRecord, plan: PlannedSession) {
        items = plan.targets.map { target in
            // Any machine and any way of loading counts: the exercise was done.
            let sets = session.exercises.filter { $0.exerciseID == target.exerciseID }.flatMap { e in e.workingSets.map { e.kind.usesReps ? $0.reps : $0.seconds } }
            return Item(target: target, doneSets: sets.count, hitSets: sets.count { $0 >= target.low })
        }
    }
}

public enum TrainingPlanner {
    /// The day after the one done last. Days take turns, so a missed week never skips one.
    public static func nextDay(_ days: [PlanDayRecord], sessions: [SessionRecord], planned: [UUID: PlannedSession]) -> PlanDayRecord? {
        let usable = days.filter { !$0.targets.isEmpty }
        let last = sessions.sorted { $0.date > $1.date }.lazy.compactMap { planned[$0.id]?.dayID }.first { id in days.contains { $0.id == id } }
        guard let last, let index = days.firstIndex(where: { $0.id == last }) else { return usable.first }
        return (days[(index + 1)...] + days[...index]).first { !$0.targets.isEmpty }
    }

    /// How the workouts started from the plan went in the last four weeks. Needs three of them.
    static func fulfillment(_ s: AgentSnapshot) -> Insight? {
        let done = s.sessions(from: s.day(27), to: .distantFuture).compactMap { session in s.planned[session.id].map { PlanFulfillment(session, plan: $0) } }.filter { $0.plannedSets > 0 }
        guard done.count >= 3 else { return nil }
        let planned = done.map(\.plannedSets).reduce(0, +), sets = done.map(\.doneSets).reduce(0, +), share = Double(sets) / Double(planned)
        var misses: [String: (name: String, count: Int)] = [:]
        for target in done.flatMap(\.skipped) { misses[target.exerciseID, default: (target.name, 0)].count += 1 }
        let often = misses.sorted { ($0.value.count, $1.key) > ($1.value.count, $0.key) }.first { $0.value.count >= 2 }?.value
        return Insight(id: "planFulfillment", module: .training, kind: .planFulfillment, title: share >= 0.9 ? "Robisz to, co zaplanowane" : "Część zaplanowanych serii wypada",
                       reason: "Wykonane serie z planu: \(sets) z \(planned) (\(AgentMath.percent(share))).\(often.map { " Najczęściej wypada: \($0.name), \(Plural.text($0.count, "raz", "razy", "razy"))." } ?? "")",
                       evidence: [Evidence("Zaplanowane serie", Double(planned), "", period: "ostatnie 28 dni", samples: done.count, nature: .calculated, inputs: [.forge]),
                                  Evidence("Wykonane serie", Double(sets), "", period: "ostatnie 28 dni", samples: done.count, nature: .calculated, inputs: [.forge])],
                       confidence: done.count >= 6 ? .high : .medium, limitations: ["Liczą się tylko treningi rozpoczęte z planu."], priority: share < 0.7 ? .goal : .confident,
                       suggestion: share >= 0.8 ? nil : often.map { "Zastąp „\($0.name)” ćwiczeniem, które łatwiej zrobić, albo usuń je z planu." } ?? "Skróć dni planu o jedno ćwiczenie albo o jedną serię.")
    }
}
