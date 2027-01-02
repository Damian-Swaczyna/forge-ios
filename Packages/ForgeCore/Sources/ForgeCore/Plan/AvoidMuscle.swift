import Foundation

/// Today's workout around a muscle that should rest. It knows which muscles an exercise trains, and nothing about the cause of pain.
public struct AvoidMuscle: Sendable {
    public enum Level: String, Codable, CaseIterable, Sendable, Identifiable {
        case skip, limit
        public var id: String { rawValue }
        public var title: String { self == .skip ? "Pomiń całkowicie" : "Ogranicz" }
    }
    /// How much an exercise asks of the avoided muscles.
    public enum Load: Int, Comparable, Sendable {
        case none, slight, clear, main
        public static func < (a: Load, b: Load) -> Bool { a.rawValue < b.rawValue }
        public var text: String {
            switch self {
            case .none: "nie pracuje"
            case .slight: "pomaga trochę"
            case .clear: "wyraźnie pomaga"
            case .main: "główny mięsień"
            }
        }
    }
    public enum Choice: Hashable, Sendable {
        case keep, skip
        case fewer(Int)
        /// The id of the exercise that comes in.
        case swap(String)
    }
    public struct Item: Hashable, Sendable, Identifiable {
        public var target: PlanTarget
        /// Nil when FORGE doesn't know the muscles of this exercise.
        public var load: Load?
        public var choice: Choice
        public var reason: String
        /// Exercises for the remaining main muscles that ask less of the avoided ones, the best first.
        public var alternatives: [String]
        public var id: String { target.exerciseID }
        public var isTouched: Bool { load != Load.none }
    }

    public static let advice = "FORGE nie ocenia przyczyny bólu. Przy ostrym albo rosnącym bólu przerwij trening i skonsultuj się z lekarzem lub fizjoterapeutą."
    /// The catalog lists the muscles that an exercise trains, not everything that holds the body.
    public static let limitation = "Baza zna mięśnie, które ćwiczenie trenuje. Mięśnie, które tylko stabilizują ciało, mogą pracować mimo to. Jeśli zamiennik też boli, przerwij go."

    public var muscles: [MuscleGroup]
    public var level: Level
    public var items: [Item]

    public static func load(_ list: [MuscleInvolvement], on avoided: [MuscleGroup]) -> Load {
        avoided.map { muscle -> Load in
            guard let part = list.involvement(of: muscle), part.contribution > 0 else { return .none }
            return part.role == .primary ? .main : part.contribution >= 0.7 ? .clear : .slight
        }.max() ?? .none
    }

    /// `available` are the exercises that the gym and the user's equipment allow.
    public init(_ targets: [PlanTarget], avoiding muscles: [MuscleGroup], level: Level, available: [Swap.Option], sessions: [SessionRecord], own: [String: [MuscleInvolvement]] = [:]) {
        self.muscles = muscles
        self.level = level
        func involved(_ id: String) -> [MuscleInvolvement] { own[id] ?? ExerciseCatalog.definition(id)?.muscles ?? [] }
        let done = Set(sessions.flatMap(\.exercises).filter { !$0.workingSets.isEmpty }.map(\.exerciseID))
        // What stays in the workout in any case. Two exercises never turn into the same one.
        var used = Set(targets.map(\.exerciseID)), result: [Item] = []
        for target in targets {
            let list = involved(target.exerciseID)
            guard !list.isEmpty else {
                result.append(Item(target: target, load: nil, choice: .keep, reason: "FORGE nie zna mięśni tego ćwiczenia. Zdecyduj, czy je zrobić.", alternatives: []))
                continue
            }
            let load = Self.load(list, on: muscles)
            guard load != .none else {
                result.append(Item(target: target, load: load, choice: .keep, reason: "", alternatives: []))
                continue
            }
            let main = Set(list.filter { $0.role == .primary }.map(\.muscle)).subtracting(muscles)
            let allowed: Load = level == .skip ? .none : .slight
            // Only when something is left to train, and always with less for the avoided muscle than before.
            let fits = main.isEmpty || target.kind == .cardio ? [] : available.compactMap { option -> (id: String, rank: Double)? in
                guard !used.contains(option.id), option.kind != .cardio, !option.muscles.isEmpty else { return nil }
                let other = Self.load(option.muscles, on: muscles)
                let shared = Set(option.muscles.filter { $0.role == .primary }.map(\.muscle)).intersection(main)
                guard other <= allowed, other < load, !shared.isEmpty else { return nil }
                return (option.id, Double(shared.count) / Double(main.count) + Swap.similarity(list.filter { !muscles.contains($0.muscle) }, option.muscles) + (done.contains(option.id) ? 0.5 : 0))
            }.sorted { ($1.rank, $0.id) < ($0.rank, $1.id) }.prefix(4).map(\.id)

            let worst = muscles.max { Self.load(list, on: [$0]) < Self.load(list, on: [$1]) } ?? muscles[0]
            let why = "\(worst.name): \(load.text)."
            let choice: Choice, text: String
            switch (level, load) {
            case (.limit, .slight): (choice, text) = (.keep, "\(why) Zostaje, ale przerwij je, jeśli zaboli.")
            case (.limit, .clear) where target.sets > 1 && target.kind != .cardio:
                let fewer = LighterWeek.sets(target.sets)
                (choice, text) = (.fewer(fewer), "\(why) Połowa serii zmniejsza jego pracę.")
            case _ where !fits.isEmpty: (choice, text) = (.swap(fits[0]), why)
            default: (choice, text) = (.skip, "\(why) \(main.isEmpty ? "Zamiennik obciążałby to samo miejsce." : "Nie ma zamiennika, który by go oszczędzał.")")
            }
            if case .swap(let id) = choice { used.insert(id) }
            result.append(Item(target: target, load: load, choice: choice, reason: text, alternatives: fits))
        }
        items = result
    }

    public var touched: [Item] { items.filter(\.isTouched) }

    /// Another decision of the user for one exercise.
    public mutating func choose(_ choice: Choice, for id: String) {
        guard let n = items.firstIndex(where: { $0.id == id }) else { return }
        items[n].choice = choice
    }

    /// What today's workout starts with. `option` and `name` describe the exercise that comes in.
    public func targets(name: (String) -> String, kind: (String) -> ExerciseKind) -> [PlanTarget] {
        var seen = Set<String>()
        return items.compactMap { item in
            var target = item.target
            switch item.choice {
            case .keep: break
            case .skip: return nil
            case .fewer(let sets): target.sets = max(1, sets)
            case .swap(let id):
                let new = kind(id)
                target = new.usesReps == target.kind.usesReps
                    ? PlanTarget(exerciseID: id, name: name(id), kind: new, sets: target.sets, low: target.low, high: target.high)
                    : PlanTarget(exerciseID: id, name: name(id), kind: new, sets: target.sets, low: new == .timed ? 30 : 8, high: new == .timed ? 45 : 12)
            }
            return seen.insert(target.exerciseID).inserted ? target : nil
        }
    }

    public func adjustment(note: String, name: (String) -> String) -> WorkoutAdjustment {
        WorkoutAdjustment(avoided: muscles, note: note.trimmingCharacters(in: .whitespacesAndNewlines), changes: items.compactMap { item in
            let t = item.target
            switch item.choice {
            case .keep: return nil
            case .skip: return .init(kind: .removed, exerciseID: t.exerciseID, name: t.name, setsBefore: t.sets, setsAfter: 0, reason: item.reason)
            case .fewer(let sets): return sets == t.sets ? nil : .init(kind: .fewerSets, exerciseID: t.exerciseID, name: t.name, setsBefore: t.sets, setsAfter: sets, reason: item.reason)
            case .swap(let id): return .init(kind: .swapped, exerciseID: t.exerciseID, name: t.name, newID: id, newName: name(id), setsBefore: t.sets, setsAfter: t.sets, reason: item.reason)
            }
        })
    }
}
