import Foundation

/// How one workout differs from its plan, and why. The plan itself never changes.
public struct WorkoutAdjustment: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable { case removed, fewerSets, moreSets, swapped }
    public struct Change: Codable, Hashable, Sendable, Identifiable {
        public var kind: Kind
        public var exerciseID: String
        public var name: String
        /// What came in its place. Only for a swap.
        public var newID: String?
        public var newName: String?
        public var setsBefore: Int
        public var setsAfter: Int
        public var reason: String
        public var id: String { exerciseID }

        public var text: String {
            switch kind {
            case .removed: "\(name): pominięte"
            case .fewerSets, .moreSets: "\(name): \(setsBefore) → \(Plural.text(setsAfter, "seria", "serie", "serii"))"
            case .swapped: "\(name) → \(newName ?? "")"
            }
        }
    }

    /// The time that was chosen. Nil when time wasn't the reason.
    public var minutes: Int?
    /// Raw values of the muscles to avoid.
    public var avoided: [String] = []
    /// The user's own words. They stay on the phone and in the backup.
    public var note = ""
    public var changes: [Change]

    public init(minutes: Int? = nil, avoided: [MuscleGroup] = [], note: String = "", changes: [Change]) {
        self.minutes = minutes
        self.avoided = avoided.map(\.rawValue)
        self.note = note
        self.changes = changes
    }

    public var avoidedMuscles: [MuscleGroup] { avoided.compactMap(MuscleGroup.init) }
    public var title: String {
        if let minutes { return "Krótszy trening, \(minutes) min" }
        let names = avoidedMuscles.map { $0.name.lowercased() }.joined(separator: ", ")
        return names.isEmpty ? "Zmieniony trening" : "Oszczędzane: \(names)"
    }
}

/// How long exercises take. Rests measured in earlier workouts win over the ones from the settings.
public struct WorkoutClock: Sendable {
    /// Getting ready, walking to the next place and setting it up.
    public static let start = 180, change = 75
    /// Two or three light sets before the first hard lift of the upper and of the lower body.
    public static let warmUp = 150
    private static let needed = 3

    var defaultRest: Int
    var restByExercise: [String: Int]
    /// From one finished set to the next one, as it was measured.
    var measured: [String: Int] = [:]

    public init(sessions: [SessionRecord] = [], defaultRest: Int = 90, restByExercise: [String: Int] = [:]) {
        self.defaultRest = defaultRest
        self.restByExercise = restByExercise
        var all: [String: [Double]] = [:]
        for exercise in sessions.sorted(by: { $0.date > $1.date }).prefix(30).flatMap(\.exercises) {
            // The first one is the way from the exercise before.
            all[exercise.exerciseID, default: []] += exercise.workingSets.dropFirst().compactMap(\.restedSeconds).filter { (20...900).contains($0) }.map(Double.init)
        }
        measured = all.compactMapValues { $0.count >= Self.needed ? AgentMath.median($0).map { Int($0) } : nil }
    }

    public func isMeasured(_ id: String) -> Bool { measured[id] != nil }

    /// One set without the rest.
    static func work(_ t: PlanTarget) -> Int {
        t.kind.usesReps ? 10 + Int(Double(t.low + t.high) / 2 * 3.5) : t.kind == .cardio ? t.high : 10 + t.high
    }
    /// Seconds for `sets` sets with the rests between them, without the way there.
    func seconds(_ t: PlanTarget, sets: Int) -> Int {
        guard sets > 0 else { return 0 }
        let work = Self.work(t)
        if t.kind == .cardio { return work * sets }
        let cycle = measured[t.exerciseID] ?? work + (restByExercise[t.exerciseID] ?? defaultRest)
        return work + (sets - 1) * max(cycle, work)
    }

    /// The whole workout: preparation, warm-ups, sets, rests and the ways between the exercises. Targets without sets don't count.
    public func seconds(_ parts: [(target: PlanTarget, sets: Int)], muscles: (String) -> [MuscleInvolvement]) -> Int {
        let parts = parts.filter { $0.sets > 0 }
        guard !parts.isEmpty else { return 0 }
        var warm = Set<Bool>(), total = Self.start + (parts.count - 1) * Self.change
        for part in parts {
            total += seconds(part.target, sets: part.sets)
            let list = muscles(part.target.exerciseID)
            if part.target.kind != .cardio, list.isCompound, let pattern = MovementPattern(list), warm.insert(pattern.isLower).inserted { total += Self.warmUp }
        }
        return total
    }
}
