import Foundation

/// A plan to start from. Adding it makes ordinary plan days that can be changed.
public struct ReadyPlan: Hashable, Sendable, Identifiable {
    public struct Day: Hashable, Sendable, Identifiable {
        public var name: String
        public var targets: [PlanTarget]
        public var id: String { name }
    }
    public var id: String
    public var name: String
    public var summary: String
    /// Workouts a week that it fits.
    public var perWeek: ClosedRange<Int>
    public var level: Difficulty
    public var days: [Day]

    public var perWeekText: String { perWeek.lowerBound == perWeek.upperBound ? Plural.text(perWeek.lowerBound, "dzień", "dni", "dni") : "\(perWeek.lowerBound)–\(perWeek.upperBound) dni" }
    public var exerciseIDs: Set<String> { Set(days.flatMap(\.targets).map(\.exerciseID)) }

    /// The plan for one gym: an exercise that can't be done there is swapped for the closest one. `replaced` maps the old id to the new one, `dropped` has none.
    public func fitted(to gym: GymProfile?) -> (plan: ReadyPlan, replaced: [String: String], dropped: [String]) {
        guard let gym else { return (self, [:], []) }
        let options = ExerciseCatalog.all.filter { gym.has($0.id, $0.equipment) }.map { Swap.Option(id: $0.id, kind: $0.kind, muscles: $0.muscles) }
        var plan = self, replaced: [String: String] = [:], dropped: [String] = []
        for d in plan.days.indices {
            var used = Set(plan.days[d].targets.map(\.exerciseID))
            plan.days[d].targets = plan.days[d].targets.compactMap { target in
                guard let old = ExerciseCatalog.definition(target.exerciseID), !gym.has(old.id, old.equipment) else { return target }
                let taken = Swap.Option(id: old.id, kind: old.kind, muscles: old.muscles)
                guard let id = Swap.options(for: taken, in: options, alreadyInWorkout: used, sessions: []).new.first, let new = ExerciseCatalog.definition(id) else {
                    dropped.append(old.id)
                    return nil
                }
                used.insert(id)
                replaced[old.id] = id
                let isTimed = new.kind == .timed
                return PlanTarget(exerciseID: id, name: new.name, kind: new.kind, sets: target.sets, low: isTimed == (old.kind == .timed) ? target.low : isTimed ? 30 : 10, high: isTimed == (old.kind == .timed) ? target.high : isTimed ? 45 : 15)
            }
        }
        plan.days.removeAll { $0.targets.isEmpty }
        return (plan, replaced, dropped)
    }

    // MARK: Plans

    private static func t(_ id: String, _ sets: Int, _ low: Int, _ high: Int) -> PlanTarget {
        let exercise = ExerciseCatalog.definition(id)
        return PlanTarget(exerciseID: id, name: exercise?.name ?? id, kind: exercise?.kind ?? .weighted, sets: sets, low: low, high: high)
    }

    public static let all: [ReadyPlan] = [
        ReadyPlan(id: "machines-ab", name: "Całe ciało A/B, maszyny", summary: "Same maszyny i wyciągi, po 6 ćwiczeń. Dobry na start i przy małej ilości czasu.", perWeek: 2...3, level: .beginner, days: [
            Day(name: "Maszyny A", targets: [t("leg-press", 3, 10, 15), t("machine-chest-press", 3, 8, 12), t("seated-row-machine", 3, 8, 12), t("shoulder-press-machine", 2, 10, 15), t("leg-curl", 2, 10, 15), t("ab-crunch-machine", 2, 12, 15)]),
            Day(name: "Maszyny B", targets: [t("lat-pulldown", 3, 8, 12), t("pec-fly-machine", 3, 10, 15), t("leg-extension", 3, 10, 15), t("machine-biceps-curl", 2, 10, 15), t("triceps-pushdown", 2, 10, 15), t("standing-calf-raise", 3, 10, 15)]),
        ]),
        ReadyPlan(id: "free-weights-ab", name: "Całe ciało A/B, wolne ciężary", summary: "Przysiad, wyciskanie, wiosłowanie i martwy ciąg. Wymaga opanowanej techniki.", perWeek: 2...3, level: .intermediate, days: [
            Day(name: "Ciężary A", targets: [t("back-squat", 3, 5, 8), t("barbell-bench-press", 3, 5, 8), t("barbell-row", 3, 6, 10), t("lateral-raise", 2, 12, 15), t("plank", 3, 30, 60)]),
            Day(name: "Ciężary B", targets: [t("romanian-deadlift", 3, 6, 10), t("overhead-press", 3, 5, 8), t("pull-up", 3, 5, 10), t("walking-lunge", 2, 10, 12), t("standing-calf-raise", 3, 10, 15)]),
        ]),
        ReadyPlan(id: "short-one", name: "Jeden krótki trening", summary: "Pięć ćwiczeń na całe ciało, zawsze te same. Na tygodnie, w których brakuje czasu.", perWeek: 1...2, level: .beginner, days: [
            Day(name: "Krótki trening", targets: [t("leg-press", 3, 8, 12), t("machine-chest-press", 3, 8, 12), t("lat-pulldown", 3, 8, 12), t("leg-curl", 2, 10, 15), t("lateral-raise-machine", 2, 12, 15)]),
        ]),
        ReadyPlan(id: "full-body-3", name: "Całe ciało, 3 treningi", summary: "Trzy różne treningi. Każda partia pracuje kilka razy w tygodniu, za każdym razem trochę inaczej.", perWeek: 3...3, level: .intermediate, days: [
            Day(name: "Całe ciało 1", targets: [t("back-squat", 3, 6, 10), t("barbell-bench-press", 3, 6, 10), t("seated-cable-row", 3, 8, 12), t("triceps-pushdown", 2, 10, 15), t("cable-crunch", 2, 12, 15)]),
            Day(name: "Całe ciało 2", targets: [t("romanian-deadlift", 3, 8, 12), t("dumbbell-shoulder-press", 3, 8, 12), t("lat-pulldown", 3, 8, 12), t("dumbbell-curl", 2, 10, 15), t("standing-calf-raise", 3, 10, 15)]),
            Day(name: "Całe ciało 3", targets: [t("leg-press", 3, 10, 15), t("incline-dumbbell-press", 3, 8, 12), t("dumbbell-row", 3, 8, 12), t("lateral-raise", 3, 12, 15), t("leg-curl", 2, 10, 15)]),
        ]),
        ReadyPlan(id: "upper-lower", name: "Góra i dół", summary: "Dwa treningi góry i dwa dołu. Każda partia pracuje dwa razy w tygodniu.", perWeek: 4...4, level: .intermediate, days: [
            Day(name: "Góra A", targets: [t("barbell-bench-press", 3, 6, 10), t("seated-cable-row", 3, 8, 12), t("dumbbell-shoulder-press", 3, 8, 12), t("lat-pulldown", 3, 8, 12), t("dumbbell-curl", 2, 10, 15), t("triceps-pushdown", 2, 10, 15)]),
            Day(name: "Dół A", targets: [t("back-squat", 3, 6, 10), t("romanian-deadlift", 3, 8, 12), t("leg-extension", 2, 12, 15), t("standing-calf-raise", 3, 10, 15), t("cable-crunch", 3, 12, 15)]),
            Day(name: "Góra B", targets: [t("incline-dumbbell-press", 3, 8, 12), t("pull-up", 3, 5, 10), t("pec-fly-machine", 2, 12, 15), t("rear-delt-machine", 3, 12, 15), t("lateral-raise", 3, 12, 15), t("hammer-curl", 2, 10, 15)]),
            Day(name: "Dół B", targets: [t("leg-press", 3, 10, 15), t("hip-thrust", 3, 8, 12), t("leg-curl", 3, 10, 15), t("seated-calf-raise", 3, 12, 15), t("hanging-leg-raise", 3, 8, 15)]),
        ]),
        ReadyPlan(id: "push-pull-legs", name: "Pchanie, ciąganie, nogi", summary: "Więcej serii na partię w jednym treningu. Najlepiej działa, gdy trenujesz co najmniej 3 razy w tygodniu.", perWeek: 3...6, level: .intermediate, days: [
            Day(name: "Pchanie", targets: [t("barbell-bench-press", 4, 6, 10), t("dumbbell-shoulder-press", 3, 8, 12), t("pec-fly-machine", 3, 10, 15), t("lateral-raise", 3, 12, 15), t("triceps-pushdown", 3, 10, 15)]),
            Day(name: "Ciąganie", targets: [t("lat-pulldown", 4, 8, 12), t("seated-cable-row", 3, 8, 12), t("face-pull", 3, 12, 15), t("dumbbell-curl", 3, 8, 12), t("hammer-curl", 2, 10, 15)]),
            Day(name: "Nogi", targets: [t("back-squat", 4, 6, 10), t("romanian-deadlift", 3, 8, 12), t("leg-extension", 3, 12, 15), t("leg-curl", 3, 10, 15), t("standing-calf-raise", 4, 10, 15)]),
        ]),
        ReadyPlan(id: "dumbbells-home", name: "Dom, same hantle", summary: "Hantle i własne ciało, bez maszyn. Dwa treningi na zmianę.", perWeek: 2...4, level: .beginner, days: [
            Day(name: "Dom A", targets: [t("goblet-squat", 3, 10, 15), t("push-up", 3, 8, 15), t("dumbbell-row", 3, 8, 12), t("dumbbell-shoulder-press", 3, 8, 12), t("plank", 3, 30, 60)]),
            Day(name: "Dom B", targets: [t("dumbbell-romanian-deadlift", 3, 10, 15), t("dumbbell-bench-press", 3, 8, 12), t("walking-lunge", 3, 10, 12), t("dumbbell-curl", 2, 10, 15), t("dumbbell-triceps-extension", 2, 10, 15), t("lying-leg-raise", 3, 10, 15)]),
        ]),
    ]
}
