import Foundation

/// A day of the plan that fits into less time. Sets and exercises that matter least today go first, wherever they stand in the plan.
public struct ShortWorkout: Sendable {
    public static let choices = [30, 45, 60]

    public struct Context: Sendable {
        public var sessions: [SessionRecord]
        public var now: Date
        public var calendar: Calendar
        public var goals: MuscleGoals
        public var weighting: MuscleWeighting
        public var clock: WorkoutClock
        /// Exercises in which the user wants to reach a weight.
        public var wanted: Set<String>
        /// Muscles of exercises that aren't in the catalog.
        public var ownMuscles: [String: [MuscleInvolvement]]
        public init(sessions: [SessionRecord], now: Date, calendar: Calendar = .current, goals: MuscleGoals = .init(), weighting: MuscleWeighting = .init(),
                    clock: WorkoutClock = .init(), wanted: Set<String> = [], ownMuscles: [String: [MuscleInvolvement]] = [:]) {
            self.sessions = sessions
            self.now = now
            self.calendar = calendar
            self.goals = goals
            self.weighting = weighting
            self.clock = clock
            self.wanted = wanted
            self.ownMuscles = ownMuscles
        }
        public func muscles(_ id: String) -> [MuscleInvolvement] { ownMuscles[id] ?? ExerciseCatalog.definition(id)?.muscles ?? [] }
    }

    public struct Item: Hashable, Sendable, Identifiable {
        public var target: PlanTarget
        /// 0 means that it is left out today.
        public var sets: Int
        /// Why it is shorter or left out. Nil when nothing changed.
        public var reason: String?
        public var id: String { target.exerciseID }
        public var isRemoved: Bool { sets == 0 }
    }

    public var minutes: Int
    public var items: [Item]
    /// Seconds of the whole day as planned.
    public var fullSeconds: Int
    private let context: Context

    /// Also right after the user changed the sets by hand.
    public var seconds: Int { context.clock.seconds(items.map { ($0.target, $0.sets) }, muscles: context.muscles) }
    public var fits: Bool { seconds <= minutes * 60 }
    public var kept: [Item] { items.filter { !$0.isRemoved } }
    /// What today's workout starts with.
    public var targets: [PlanTarget] { kept.map { var t = $0.target; t.sets = $0.sets; return t } }
    /// True when at least half of the remaining exercises have rests that were really measured.
    public var knowsRests: Bool { !kept.isEmpty && kept.count { context.clock.isMeasured($0.id) } * 2 >= kept.count }

    public init(_ targets: [PlanTarget], minutes: Int, context: Context) {
        self.minutes = minutes
        self.context = context
        items = targets.map { Item(target: $0, sets: $0.sets) }
        fullSeconds = context.clock.seconds(targets.map { ($0, $0.sets) }, muscles: context.muscles)
        guard fullSeconds > minutes * 60 else { return }
        let judge = Judge(targets, context)
        var sets = targets.map(\.sets)
        func time(_ sets: [Int]) -> Int { context.clock.seconds(Array(zip(targets, sets)).map { ($0, $1) }, muscles: context.muscles) }

        // Always the cut that loses the least for the time it saves.
        while time(sets) > minutes * 60 {
            let now = time(sets), value = judge.value(sets)
            var best: (sets: [Int], cost: Double)?
            for n in sets.indices where sets[n] > 0 {
                // Below two sets an exercise isn't worth the way to it, so it goes as a whole.
                let less = targets[n].kind != .cardio && sets[n] > 2 ? sets[n] - 1 : 0
                var next = sets
                next[n] = less
                guard next.contains(where: { $0 > 0 }) else { continue }
                let cost = (value - judge.value(next)) / Double(max(1, now - time(next)))
                if best == nil || cost < best!.cost - 1e-12 || abs(cost - best!.cost) <= 1e-12 { best = (next, cost) }
            }
            guard let best else { break }
            sets = best.sets
        }
        // A whole exercise may have freed more time than was needed.
        while true {
            let value = judge.value(sets)
            var best: (sets: [Int], gain: Double)?
            for n in sets.indices where sets[n] < targets[n].sets && targets[n].kind != .cardio {
                var next = sets
                next[n] = sets[n] == 0 ? min(2, targets[n].sets) : sets[n] + 1
                let gain = judge.value(next) - value
                if time(next) <= minutes * 60, gain > best?.gain ?? 0 { best = (next, gain) }
            }
            guard let best else { break }
            sets = best.sets
        }
        for n in items.indices {
            items[n].sets = sets[n]
            if sets[n] < targets[n].sets { items[n].reason = judge.reason(n, sets) }
        }
    }

    /// The differences from the plan, to be saved with the workout.
    public var adjustment: WorkoutAdjustment {
        WorkoutAdjustment(minutes: minutes, changes: items.filter { $0.sets != $0.target.sets }.map { item in
            .init(kind: item.isRemoved ? .removed : item.sets < item.target.sets ? .fewerSets : .moreSets, exerciseID: item.id, name: item.target.name,
                  setsBefore: item.target.sets, setsAfter: item.sets, reason: item.reason ?? "Twoja zmiana")
        })
    }
    /// A change by hand. Whatever the user decides is right.
    public mutating func set(_ sets: Int, for id: String) {
        guard let n = items.firstIndex(where: { $0.id == id }) else { return }
        items[n].sets = min(max(0, sets), 10)
        items[n].reason = items[n].sets == items[n].target.sets ? nil : "Twoja zmiana"
    }

    /// What sets are worth today.
    private struct Judge {
        let targets: [PlanTarget], context: Context
        var muscles: [[MuscleInvolvement]], week: [MuscleGroup: MuscleLoad], since: [MuscleGroup: Int], weights: [Double]

        init(_ targets: [PlanTarget], _ c: Context) {
            (self.targets, context) = (targets, c)
            muscles = targets.map { c.muscles($0.exerciseID) }
            let start = c.calendar.date(byAdding: .day, value: -6, to: c.calendar.startOfDay(for: c.now)) ?? c.now
            week = MuscleAnalytics.loads(c.sessions.filter { $0.date >= start && $0.date <= c.now }, weighting: c.weighting)
            since = TrainingAnalyst.daysSinceTrained(c.sessions, now: c.now, calendar: c.calendar)
            weights = []
            weights = targets.indices.map { n in
                if targets[n].kind == .cardio { return 0.15 }
                // The plan has its own order, and the user's goal for a weight speaks for itself.
                let order = 0.25 * (1 - Double(n) / Double(max(1, targets.count)))
                return (muscles[n].isCompound ? 1 : 0.45) + order + (c.wanted.contains(targets[n].exerciseID) ? 0.4 : 0)
            }
        }

        func missing(_ m: MuscleGroup) -> Double {
            let goal = context.goals[m]
            return goal > 0 ? max(0, 1 - (week[m]?.effectiveSets ?? 0) / goal) : 0
        }
        /// Each further set of an exercise, and of a muscle, adds less than the one before.
        func value(_ sets: [Int]) -> Double {
            var total = 0.0, work: [MuscleGroup: Double] = [:]
            for n in sets.indices where sets[n] > 0 {
                total += weights[n] * (1 - pow(0.65, Double(sets[n]))) / 0.35
                guard targets[n].kind != .cardio else { continue }
                for part in muscles[n] { work[part.muscle, default: 0] += Double(sets[n]) * context.weighting.weight(part) }
            }
            for (muscle, done) in work {
                let need = (0.25 + 0.75 * missing(muscle)) * (muscle.isMajor ? 1 : 0.3) * ((since[muscle] ?? 99) <= 1 ? 0.35 : 1)
                total += 1.6 * need * (1 - pow(0.7, done))
            }
            return total
        }

        func reason(_ n: Int, _ sets: [Int]) -> String {
            if targets[n].kind == .cardio { return "Cardio zrobisz w innym terminie, a serie siłowe są dziś ważniejsze." }
            let main = muscles[n].filter { $0.role == .primary }.map(\.muscle).sorted { missing($0) < missing($1) }
            if sets[n] > 0 { return "Ostatnie serie dają najmniej, a ćwiczenie zostaje." }
            if let m = main.first(where: { (since[$0] ?? 99) <= 1 }) { return "\(m.name): praca \(since[m] == 0 ? "dzisiaj" : "wczoraj"), może poczekać." }
            if let m = main.first, missing(m) <= 0.2 {
                return "\(m.name): w 7 dni zrobione \(NumberText.short(week[m]?.effectiveSets ?? 0)) z \(NumberText.short(context.goals[m])) serii."
            }
            let others = sets.indices.filter { $0 != n && sets[$0] > 0 }
            if let other = others.first(where: { o in muscles[o].contains { p in p.role == .primary && main.contains(p.muscle) } }) { return "Te same mięśnie pracują już w: \(targets[other].name)." }
            if let other = others.first(where: { o in muscles[o].contains { main.contains($0.muscle) } }) { return "Ćwiczenie dodatkowe. Te mięśnie pomagają już w: \(targets[other].name)." }
            return muscles[n].isCompound ? "Nie mieści się w czasie. Zostały ćwiczenia ważniejsze dla tego tygodnia." : "Ćwiczenie na jedną partię, więc jego pominięcie kosztuje najmniej."
        }
    }
}
