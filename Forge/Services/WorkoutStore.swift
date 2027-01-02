import Foundation
import Observation
import SwiftData
import ForgeCore

/// Owns the running workout and everything that changes training history. Views never write workouts themselves.
@MainActor @Observable
final class WorkoutStore {
    struct Rest: Equatable {
        var startedAt: Date
        var endsAt: Date
    }

    private(set) var active: Workout?
    /// Finished workouts as plain values, newest first. All analytics read from here.
    private(set) var sessions: [SessionRecord] = []
    private(set) var rest: Rest?
    /// Workouts that were started from the plan, by their id.
    private(set) var planned: [UUID: PlannedSession] = [:]
    /// The set that was deleted last, for as long as it can be brought back.
    private(set) var deletedSet: DeletedSet?
    /// Goes up with every saved change. The workout screen reads it, so it redraws even if SwiftData's own notice came late or not at all.
    private(set) var changes = 0
    /// A failed save, shown to the user by the root view.
    var errorMessage: String?

    let context: ModelContext
    let settings: AppSettings
    private let notifications: NotificationService

    init(context: ModelContext, settings: AppSettings, notifications: NotificationService) {
        self.context = context
        self.settings = settings
        self.notifications = notifications
        reload()
        resumeRest()
    }

    /// The countdown goes on after iOS closed the app during a break.
    private func resumeRest() {
        guard settings.values.autoRest, let active,
              let last = active.orderedItems.flatMap(\.orderedSets).filter({ $0.isCompleted && $0.completedAt != nil }).max(by: { $0.completedAt! < $1.completedAt! }),
              let start = last.completedAt, let seconds = last.item?.restSeconds, seconds > 0 else { return }
        let end = start.addingTimeInterval(Double(seconds))
        if end > .now { rest = Rest(startedAt: start, endsAt: end) }
    }

    /// Picks up an unfinished workout after the app was closed and refreshes the snapshots.
    func reload() {
        do {
            let running = FetchDescriptor<Workout>(predicate: #Predicate { $0.endedAt == nil }, sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
            active = try context.fetch(running).first
            planned = Dictionary(try context.fetch(FetchDescriptor<PlanSession>()).map { ($0.workoutID, $0.record) }, uniquingKeysWith: { a, _ in a })
            let done = FetchDescriptor<Workout>(predicate: #Predicate { $0.endedAt != nil }, sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
            let weights = try weightHistory()
            sessions = try context.fetch(done).map { workout in
                var record = workout.record
                if let stored = record.bodyweightKg {
                    record.bodyweightSource = Self.source(ofStored: stored, in: weights)
                } else if let row = Self.measurement(on: workout.startedAt, in: weights) {
                    record.bodyweightKg = row.value
                    record.bodyweightSource = row.healthUUID == nil ? .manual : .appleHealth
                }
                return record
            }
        } catch { errorMessage = "Nie udało się odczytać treningów. \(error.localizedDescription)" }
    }

    private func weightHistory() throws -> [BodyMeasurement] {
        let raw = MeasurementKind.weight.rawValue
        return try context.fetch(FetchDescriptor<BodyMeasurement>(predicate: #Predicate { $0.kindRaw == raw }, sortBy: [SortDescriptor(\.date)]))
    }

    /// Last weight on or before the day, otherwise the first one after it.
    static func weight(on date: Date, in history: [BodyMeasurement]) -> Double? { measurement(on: date, in: history)?.value }
    private static func measurement(on date: Date, in history: [BodyMeasurement]) -> BodyMeasurement? { history.last { $0.date <= date } ?? history.first }

    /// A workout keeps its body weight, but not where it came from. Only a value the user typed is surely theirs; anything else counts as Apple Health.
    static func source(ofStored value: Double, in history: [BodyMeasurement]) -> DataSource {
        history.contains { $0.healthUUID == nil && $0.value == value } ? .manual : .appleHealth
    }

    // MARK: Running a workout

    @discardableResult
    func start(name: String? = nil, exercises: [Exercise] = []) -> Workout {
        if let active { return active }
        let workout = Workout(name: name ?? Self.defaultName(for: .now))
        context.insert(workout)
        active = workout
        add(exercises, to: workout)
        return workout
    }

    /// Starts a new workout with the exercises and sets of an old one, nothing ticked.
    @discardableResult
    func repeatWorkout(_ old: Workout) -> Workout {
        if let active { return active }
        let workout = Workout(name: old.name)
        context.insert(workout)
        active = workout
        for (index, item) in old.orderedItems.enumerated() {
            guard let exercise = item.exercise else { continue }
            let copy = WorkoutExercise(exercise: exercise, order: index, restSeconds: item.restSeconds)
            copy.variant = item.variant
            context.insert(copy)
            workout.items = (workout.items ?? []) + [copy]
            let done = item.orderedSets.filter(\.isCompleted), warmUps = done.filter(\.isWarmup), working = done.filter { !$0.isWarmup }
            let kept = settings.isLighterWeek() && copy.kind != .cardio ? warmUps + working.prefix(LighterWeek.sets(working.count)) : done
            for (n, set) in kept.enumerated() {
                insert(WorkoutSet(order: n, weightKg: set.weightKg, reps: set.reps, seconds: set.seconds, isWarmup: set.isWarmup, distanceMeters: set.distanceMeters), into: copy)
            }
        }
        save()
        return workout
    }

    /// Starts the workout of a plan day, with its sets and the weights from last time.
    @discardableResult
    func start(_ day: PlanDay) -> Workout {
        if let active { return active }
        let library = Dictionary(((try? context.fetch(FetchDescriptor<Exercise>())) ?? []).map { ($0.slug, $0) }, uniquingKeysWith: { a, _ in a })
        // An exercise that is gone from the library can't be done, so it doesn't count as skipped either.
        var targets = day.orderedItems.map(\.target).filter { library[$0.exerciseID] != nil }
        if settings.isLighterWeek() { for index in targets.indices where targets[index].kind != .cardio { targets[index].sets = LighterWeek.sets(targets[index].sets) } }
        let workout = start(name: day.name, exercises: targets.compactMap { library[$0.exerciseID] })
        for (item, target) in zip(workout.orderedItems, targets) {
            while item.orderedSets.count < target.sets { addSet(to: item) }
            while item.orderedSets.count > target.sets, let last = item.orderedSets.last { delete(last) }
        }
        let record = PlannedSession(dayID: day.id, dayName: day.name, targets: targets)
        context.insert(PlanSession(workoutID: workout.id, record))
        planned[workout.id] = record
        save()
        return workout
    }

    /// Starts one of the offered workouts that isn't a day of the plan.
    @discardableResult
    func start(_ choice: WorkoutChoice) -> Workout {
        if let active { return active }
        let library = Dictionary(((try? context.fetch(FetchDescriptor<Exercise>())) ?? []).map { ($0.slug, $0) }, uniquingKeysWith: { a, _ in a })
        let workout = start(name: choice.name, exercises: choice.targets.compactMap { library[$0.exerciseID] })
        for item in workout.orderedItems where item.kind != .cardio {
            let wanted = settings.isLighterWeek() ? LighterWeek.sets(3) : 3
            while item.orderedSets.count < wanted { addSet(to: item) }
            while item.orderedSets.count > wanted, let last = item.orderedSets.last { delete(last) }
        }
        save()
        return workout
    }

    /// Starts an offered workout in the form that the user agreed to. What is different stays with this one workout, the plan isn't touched.
    @discardableResult
    func start(_ choice: WorkoutChoice, targets wanted: [PlanTarget], adjustment: WorkoutAdjustment) -> Workout {
        if let active { return active }
        let library = Dictionary(((try? context.fetch(FetchDescriptor<Exercise>())) ?? []).map { ($0.slug, $0) }, uniquingKeysWith: { a, _ in a })
        let targets = wanted.filter { library[$0.exerciseID] != nil }
        let workout = start(name: choice.name, exercises: targets.compactMap { library[$0.exerciseID] })
        for (item, target) in zip(workout.orderedItems, targets) {
            while item.orderedSets.count < target.sets { addSet(to: item) }
            while item.orderedSets.count > target.sets, let last = item.orderedSets.last { delete(last) }
        }
        // A workout for the gaps belongs to no day, so the plan still comes to its next one.
        if case .plan(let day) = choice.source {
            let record = PlannedSession(dayID: day, dayName: choice.name, targets: targets)
            context.insert(PlanSession(workoutID: workout.id, record))
            planned[workout.id] = record
        }
        if !adjustment.changes.isEmpty || !adjustment.note.isEmpty { settings.update { $0.adjustments[workout.id.uuidString] = adjustment } }
        save()
        return workout
    }

    /// Muscles of the exercises that the user made.
    func ownMuscles() -> [String: [MuscleInvolvement]] {
        Dictionary(((try? context.fetch(FetchDescriptor<Exercise>())) ?? []).filter { $0.isCustom || ExerciseCatalog.definition($0.slug) == nil }.map { ($0.slug, $0.involvements) }, uniquingKeysWith: { a, _ in a })
    }
    func muscles(of exercise: Exercise) -> [MuscleInvolvement] { ExerciseCatalog.definition(exercise.slug)?.muscles ?? exercise.involvements }

    /// What a shorter workout is made from.
    func shortContext(now: Date = .now) -> ShortWorkout.Context {
        ShortWorkout.Context(sessions: sessions, now: now, goals: settings.muscleGoals, weighting: settings.values.weighting,
                             clock: WorkoutClock(sessions: sessions, defaultRest: settings.values.defaultRest, restByExercise: settings.values.restByExercise),
                             wanted: Set(settings.values.liftGoals.keys.compactMap { $0.split(separator: "|").first.map(String.init) }), ownMuscles: ownMuscles())
    }

    /// What the last workouts with an exercise say, with the same next step as after a workout.
    func progress(of slug: String, variant: String, now: Date = .now) -> ExerciseProgress? {
        let last = sessions.first { $0.performance(of: slug, variant: variant) != nil }
        return ExerciseProgress(slug, variant: variant, sessions: sessions, now: now, unit: settings.values.weightUnit, step: last.flatMap { nextStep(for: slug, variant: variant, after: $0) })
    }

    /// Adds what was done in a workout to the plan as a new day.
    @discardableResult
    func addToPlan(_ workout: Workout) -> PlanDay? {
        var seen = Set<String>()
        let record = record(for: workout)
        let targets = record.exercises.filter { seen.insert($0.exerciseID).inserted }.compactMap { record.performance(of: $0.exerciseID).flatMap { PlanTarget(from: $0) } }
        guard !targets.isEmpty else { return nil }
        let order = ((try? context.fetch(FetchDescriptor<PlanDay>())) ?? []).map(\.order).max() ?? -1
        let day = PlanDay(name: workout.name, order: order + 1)
        context.insert(day)
        for (n, target) in targets.enumerated() {
            let item = PlanItem(target, order: n)
            context.insert(item)
            day.items = (day.items ?? []) + [item]
        }
        save()
        return day
    }

    /// Adds the days of a ready plan after the present ones, or in their place. Workouts that were done stay.
    func add(_ plan: ReadyPlan, replacing: Bool = false) {
        let old = (try? context.fetch(FetchDescriptor<PlanDay>())) ?? []
        if replacing { for day in old { context.delete(day) } }
        var order = replacing ? -1 : old.map(\.order).max() ?? -1
        for new in plan.days {
            order += 1
            let day = PlanDay(name: new.name, order: order)
            context.insert(day)
            for (n, target) in new.targets.enumerated() {
                let item = PlanItem(target, order: n)
                context.insert(item)
                day.items = (day.items ?? []) + [item]
            }
        }
        save()
    }

    private func forgetPlan(of workout: Workout) {
        let id = workout.id
        for row in (try? context.fetch(FetchDescriptor<PlanSession>(predicate: #Predicate { $0.workoutID == id }))) ?? [] { context.delete(row) }
        planned[id] = nil
        if settings.values.adjustments[id.uuidString] != nil { settings.update { $0.adjustments[id.uuidString] = nil } }
    }

    func target(for slug: String, in workout: Workout) -> PlanTarget? { planned[workout.id]?.targets.first { $0.exerciseID == slug } }

    // Rows go into the array of the parent, because that is what the screens read. Setting the other side (`item.workout = workout`)
    // was heard at once too in the simulator, so it doesn't explain the late exercises seen on a phone with 0.4.2. See `changes`.

    func add(_ exercises: [Exercise], to workout: Workout) {
        var order = (workout.items ?? []).map(\.order).max() ?? -1
        for exercise in exercises {
            order += 1
            append(exercise, order: order, to: workout)
        }
        save()
    }

    @discardableResult
    private func append(_ exercise: Exercise, order: Int, to workout: Workout, sets wanted: Int? = nil) -> WorkoutExercise {
        let item = WorkoutExercise(exercise: exercise, order: order, restSeconds: settings.values.restByExercise[exercise.slug] ?? (exercise.kind == .cardio ? 0 : settings.values.defaultRest))
        context.insert(item)
        let last = previousPerformance(of: exercise.slug, kind: exercise.kind, before: workout)
        item.variant = last?.variant ?? ""
        let previous = last?.sets ?? []
        let count = wanted ?? (previous.isEmpty ? (exercise.kind == .cardio ? 1 : 3) : previous.count)
        for n in 0..<count {
            // Weight is prefilled from last time. Reps are left to the user, with last time shown as a hint.
            insert(WorkoutSet(order: n, weightKg: previous.indices.contains(n) ? previous[n].weightKg : previous.last?.weightKg ?? 0), into: item)
        }
        // Last, so that the screen gets the exercise together with its sets.
        workout.items = (workout.items ?? []) + [item]
        return item
    }

    /// Sets without a result. A warm-up set that FORGE filled in and nobody ticked or changed is only a suggestion, so it counts as empty.
    func openSets(of item: WorkoutExercise) -> [WorkoutSet] {
        let sets = item.orderedSets
        let plan = sets.first { !$0.isWarmup }.map { WarmUp.sets(workingKg: $0.weightKg, stepKg: weightStep(for: item) ?? Coach.increment(item.record, settings.values.weightUnit)) } ?? []
        return sets.filter { set in
            guard !set.isCompleted, set.seconds == 0 else { return false }
            return set.reps == 0 || set.isWarmup && plan.contains { $0.reps == set.reps && abs($0.weightKg - set.weightKg) < 0.01 }
        }
    }

    /// Goes on with another exercise because the machine is taken. Whatever has a result stays with the old one, only the empty sets move.
    @discardableResult
    func swap(_ item: WorkoutExercise, for exercise: Exercise) -> WorkoutExercise? {
        guard let workout = item.workout, exercise.slug != item.exerciseSlug else { return nil }
        // A stopwatch of this exercise first writes down its time.
        if let timed = cardioTimerSet, timed.item?.id == item.id { parkTimer() }
        let empty = openSets(of: item)
        let working = empty.count { !$0.isWarmup }
        let isUntouched = empty.count == item.orderedSets.count
        // With part of the sets done, only the rest is left to do. Otherwise it starts like any added exercise.
        let new = append(exercise, order: 0, to: workout, sets: isUntouched ? nil : max(1, working))
        var items = workout.orderedItems.filter { $0.id != new.id }
        let place = items.firstIndex { $0.id == item.id } ?? items.count
        if deletedSet?.itemID == item.id { deletedSet = nil }
        if isUntouched {
            items.removeAll { $0.id == item.id }
            items.insert(new, at: min(place, items.count))
            workout.items?.removeAll { $0.id == item.id }
            context.delete(item)
        } else {
            items.insert(new, at: min(place + 1, items.count))
            let gone = Set(empty.map(\.id))
            item.sets?.removeAll { gone.contains($0.id) }
            for set in empty { context.delete(set) }
            for (n, set) in item.orderedSets.enumerated() { set.order = n }
        }
        for (n, other) in items.enumerated() { other.order = n }
        save()
        return new
    }

    /// Warm-up sets that would fit this exercise now. Empty once it has begun, has a warm-up or its weight isn't known.
    func warmUp(for item: WorkoutExercise) -> [(weightKg: Double, reps: Int)] {
        let sets = item.orderedSets
        guard item.kind == .weighted, item.workout?.endedAt == nil, !sets.contains(where: { $0.isWarmup || $0.isCompleted }), let first = sets.first else { return [] }
        return WarmUp.sets(workingKg: first.weightKg, stepKg: weightStep(for: item) ?? Coach.increment(item.record, settings.values.weightUnit))
    }
    func addWarmUp(to item: WorkoutExercise) {
        let plan = warmUp(for: item)
        guard !plan.isEmpty else { return }
        for set in item.orderedSets { set.order += plan.count }
        for (n, part) in plan.enumerated() { insert(WorkoutSet(order: n, weightKg: part.weightKg, reps: part.reps, isWarmup: true), into: item) }
        save()
    }

    /// The goal of an exercise on the machine that was used last.
    func liftGoal(for slug: String, kind: ExerciseKind) -> LiftGoal? {
        guard LiftGoal.fits(kind) else { return nil }
        let variant = previousPerformance(of: slug, kind: kind)?.variant ?? ""
        guard let kg = settings.values.liftGoals[WeightSteps.key(slug, variant)] else { return nil }
        return LiftGoal(goalKg: kg, points: StrengthAnalytics.progression(.heaviestSet, exerciseID: slug, variant: variant, sessions: sessions), now: .now)
    }
    func setLiftGoal(_ kg: Double?, for slug: String, kind: ExerciseKind) {
        let variant = previousPerformance(of: slug, kind: kind)?.variant ?? ""
        settings.update { $0.liftGoals[WeightSteps.key(slug, variant)] = kg }
    }

    private func insert(_ set: WorkoutSet, into item: WorkoutExercise) {
        context.insert(set)
        item.sets = (item.sets ?? []) + [set]
    }

    func addSet(to item: WorkoutExercise) {
        let last = item.orderedSets.last
        insert(WorkoutSet(order: (last?.order ?? -1) + 1, weightKg: last?.weightKg ?? 0, seconds: 0), into: item)
        save()
    }

    /// Changes the weight of a set and of the open ones after it that had the same weight.
    func nudge(_ set: WorkoutSet, by kg: Double) {
        guard let item = set.item else { return }
        let old = set.weightKg, new = max(0, ((old + kg) * 1000).rounded() / 1000)
        for other in item.orderedSets where !other.isCompleted && other.order >= set.order && other.isWarmup == set.isWarmup && other.weightKg == old { other.weightKg = new }
        set.weightKg = new
        save()
    }

    /// The rest is remembered for the next time this exercise is added.
    func setRest(_ seconds: Int, for item: WorkoutExercise) {
        item.restSeconds = seconds
        settings.update { $0.restByExercise[item.exerciseSlug] = seconds }
        save()
    }

    /// The same from outside a workout. A running one takes it over too.
    func setRest(_ seconds: Int, slug: String) {
        settings.update { $0.restByExercise[slug] = seconds }
        guard let active else { return }
        for item in active.orderedItems where item.exerciseSlug == slug { item.restSeconds = seconds }
        save()
    }
    /// Working sets that aren't done yet.
    func setOpenSets(of item: WorkoutExercise, to kg: Double) {
        for set in item.orderedSets where !set.isCompleted && !set.isWarmup { set.weightKg = kg }
        save()
    }

    /// The step of the weight that the user set for this exercise on this machine. Nil without one.
    func weightStep(for item: WorkoutExercise) -> Double? { settings.values.weightSteps[WeightSteps.key(item.exerciseSlug, item.variant)] }
    /// Changes suggestions only. Weights that were already lifted stay as they are.
    func setWeightStep(_ kg: Double?, for item: WorkoutExercise) {
        settings.update { $0.weightSteps[WeightSteps.key(item.exerciseSlug, item.variant)] = kg }
    }

    /// Named machines of an exercise, latest first.
    func machines(of slug: String) -> [String] {
        var seen = Set<String>()
        return sessions.flatMap(\.exercises).filter { $0.exerciseID == slug && !$0.variant.isEmpty && seen.insert($0.variant).inserted }.map(\.variant)
    }

    func setVariant(_ name: String, for item: WorkoutExercise) {
        item.variant = name.trimmingCharacters(in: .whitespacesAndNewlines)
        save()
    }

    func delete(_ set: WorkoutSet) {
        let siblings = (set.item?.orderedSets ?? []).filter { $0.id != set.id }
        set.item?.sets?.removeAll { $0.id == set.id }
        context.delete(set)
        for (n, s) in siblings.enumerated() { s.order = n }
        save()
    }

    /// A deleted set, complete enough to bring it back unchanged.
    struct DeletedSet: Equatable {
        let id: UUID, itemID: UUID, order: Int
        let weightKg: Double, reps: Int, seconds: Int, rpe: Double?, isWarmup: Bool, isCompleted: Bool, completedAt: Date?, restedSeconds: Int?, distanceMeters: Double?
    }
    static let undoTime = Duration.seconds(15)

    /// Deletes a set on the user's request and keeps it for a while. Only the last one, there is no bin.
    func deleteWithUndo(_ set: WorkoutSet) {
        guard let item = set.item else { return delete(set) }
        let deleted = DeletedSet(id: set.id, itemID: item.id, order: item.orderedSets.firstIndex { $0.id == set.id } ?? set.order, weightKg: set.weightKg, reps: set.reps, seconds: set.seconds,
                                 rpe: set.rpe, isWarmup: set.isWarmup, isCompleted: set.isCompleted, completedAt: set.completedAt, restedSeconds: set.restedSeconds, distanceMeters: set.distanceMeters)
        delete(set)
        deletedSet = deleted
        Task { [weak self] in
            try? await Task.sleep(for: Self.undoTime)
            self?.forget(deleted)
        }
    }
    func forget(_ deleted: DeletedSet) { if deletedSet == deleted { deletedSet = nil } }

    /// Puts the deleted set back at its place. Does nothing the second time, or when its exercise is gone.
    @discardableResult
    func undoDelete() -> Bool {
        guard let old = deletedSet else { return false }
        deletedSet = nil
        let (id, itemID) = (old.id, old.itemID)
        guard let item = try? context.fetch(FetchDescriptor<WorkoutExercise>(predicate: #Predicate { $0.id == itemID })).first,
              (try? context.fetchCount(FetchDescriptor<WorkoutSet>(predicate: #Predicate { $0.id == id }))) == 0 else { return false }
        var siblings = item.orderedSets
        let set = WorkoutSet(order: old.order, weightKg: old.weightKg, reps: old.reps, seconds: old.seconds, isWarmup: old.isWarmup, distanceMeters: old.distanceMeters)
        (set.id, set.rpe, set.isCompleted, set.completedAt, set.restedSeconds) = (old.id, old.rpe, old.isCompleted, old.completedAt, old.restedSeconds)
        insert(set, into: item)
        siblings.insert(set, at: min(old.order, siblings.count))
        for (n, s) in siblings.enumerated() { s.order = n }
        save()
        return true
    }

    func remove(_ item: WorkoutExercise) {
        if deletedSet?.itemID == item.id { deletedSet = nil }
        let siblings = (item.workout?.orderedItems ?? []).filter { $0.id != item.id }
        item.workout?.items?.removeAll { $0.id == item.id }
        context.delete(item)
        for (n, i) in siblings.enumerated() { i.order = n }
        save()
    }

    func reorder(_ items: [WorkoutExercise]) {
        for (n, item) in items.enumerated() { item.order = n }
        save()
    }

    /// False when the set has nothing to complete yet.
    @discardableResult
    func toggle(_ set: WorkoutSet) -> Bool {
        guard let item = set.item else { return false }
        if set.isCompleted {
            set.isCompleted = false
            set.completedAt = nil
            save()
            return true
        }
        guard item.kind.usesReps ? set.reps > 0 : set.seconds > 0 else { return false }
        set.isCompleted = true
        let isLive = item.workout?.endedAt == nil
        if isLive {
            set.completedAt = .now
            if let rest { set.restedSeconds = Int(Date.now.timeIntervalSince(rest.startedAt)) }
            if settings.values.autoRest, item.restSeconds > 0 { startRest(item.restSeconds) }
        }
        save()
        return true
    }

    func startRest(_ seconds: Int) {
        rest = Rest(startedAt: .now, endsAt: .now.addingTimeInterval(Double(seconds)))
        scheduleRestAlert()
    }

    func extendRest(by seconds: Int) {
        guard var current = rest else { return }
        current.endsAt = max(.now, current.endsAt.addingTimeInterval(Double(seconds)))
        rest = current
        scheduleRestAlert()
    }

    func stopRest() {
        rest = nil
        notifications.cancelRest()
    }

    private func scheduleRestAlert() {
        guard settings.values.restAlerts, let rest else { return }
        notifications.scheduleRest(at: rest.endsAt)
    }

    /// After this long without a set, a workout counts as forgotten and ends at its last set.
    static let forgottenAfter: TimeInterval = 3 * 3600

    /// Ends the running workout. Unticked sets and exercises without a completed set are dropped,
    /// so the user is asked first when some of them have a result, see `unticked`.
    @discardableResult
    func finish(keepingUnticked keeps: Bool = false) -> Workout? {
        parkTimer()
        if keeps, let active { tickAll(active) }
        guard let workout = active, workout.hasCompletedSets else { return nil }
        let last = workout.orderedItems.flatMap(\.orderedSets).compactMap { $0.isCompleted ? $0.completedAt : nil }.max()
        let end = last.map { Date.now.timeIntervalSince($0) > Self.forgottenAfter ? $0 : .now } ?? .now
        workout.endedAt = max(end, workout.startedAt)
        dropTimer()
        workout.bodyweightKg = (try? weightHistory()).flatMap { Self.weight(on: .now, in: $0) }
        stopRest()
        commitEdits(workout)
        return workout
    }

    // MARK: Cardio

    /// The set that the stopwatch belongs to. Nil when it was deleted, ticked by hand, or its workout has ended.
    var cardioTimerSet: WorkoutSet? {
        guard let id = settings.values.cardioTimer?.setID else { return nil }
        return active?.orderedItems.flatMap(\.orderedSets).first { $0.id == id && !$0.isCompleted }
    }
    var cardioTimer: CardioTimer? { cardioTimerSet == nil ? nil : settings.values.cardioTimer }

    /// Adds a cardio exercise to the running workout, or to a new one, and starts its stopwatch.
    @discardableResult
    func startCardio(_ exercise: Exercise) -> WorkoutSet? {
        let workout = active ?? start(name: "Cardio")
        add([exercise], to: workout)
        guard let set = workout.orderedItems.last?.orderedSets.first else { return nil }
        startTimer(for: set)
        return set
    }

    /// Goes on from the minutes that are already in the set. Only one stopwatch runs at a time.
    func startTimer(for set: WorkoutSet) {
        guard let item = set.item, item.kind == .cardio, !set.isCompleted, item.workout?.endedAt == nil else { return }
        if let timer = cardioTimer, timer.setID == set.id { return }
        parkTimer()
        let planned = active.flatMap { target(for: item.exerciseSlug, in: $0)?.high }
        settings.update { $0.cardioTimer = CardioTimer(setID: set.id, goalSeconds: planned ?? 1200, collected: Double(set.seconds), now: .now) }
        stopRest()
    }
    func toggleTimer(now: Date = .now) {
        guard var timer = cardioTimer else { return }
        if timer.isRunning { timer.pause(at: now) } else { timer.resume(at: now) }
        settings.update { $0.cardioTimer = timer }
        if !timer.isRunning { keepTime(of: timer, now: now) }
    }
    func extendTimer(by seconds: Int) {
        guard cardioTimer != nil else { return }
        settings.update { $0.cardioTimer?.goalSeconds += seconds }
    }

    /// Writes the time into the set and ticks it. False when not even a second has passed.
    @discardableResult
    func finishTimer(distanceMeters: Double?, now: Date = .now) -> Bool {
        guard let timer = cardioTimer, let set = cardioTimerSet else { return false }
        set.seconds = Int(timer.elapsed(at: now))
        if let distanceMeters, distanceMeters > 0 { set.distanceMeters = distanceMeters }
        guard toggle(set) else { return false }
        dropTimer()
        return true
    }
    /// Pauses the stopwatch and writes its time into the set, so that no way out of a workout loses it.
    func parkTimer(now: Date = .now) {
        guard var timer = cardioTimer else { return }
        timer.pause(at: now)
        settings.update { $0.cardioTimer = timer }
        keepTime(of: timer, now: now)
    }
    private func keepTime(of timer: CardioTimer, now: Date) {
        cardioTimerSet?.seconds = Int(timer.elapsed(at: now))
        save()
    }
    private func dropTimer() { if settings.values.cardioTimer != nil { settings.update { $0.cardioTimer = nil } } }

    /// Cardio that was recorded elsewhere and is already over.
    struct PastCardio {
        var exercise: Exercise
        var start: Date
        var seconds: Int
        var distanceMeters: Double?
        var notes = ""
    }

    /// A saved workout with cardio of about the same length at about the same time.
    func similarCardio(start: Date, seconds: Int) -> SessionRecord? {
        sessions.first { session in
            abs(session.date.timeIntervalSince(start)) < 1800 && session.exercises.contains { e in e.kind == .cardio && e.workingSets.contains { abs($0.seconds - seconds) <= 60 } }
        }
    }

    @discardableResult
    func addCardio(_ past: PastCardio, now: Date = .now) -> Workout? {
        guard past.exercise.kind == .cardio, past.seconds > 0 else { return nil }
        let start = min(past.start, now.addingTimeInterval(-Double(past.seconds))), end = start.addingTimeInterval(Double(past.seconds))
        let workout = Workout(name: past.exercise.name, startedAt: start)
        context.insert(workout)
        workout.endedAt = end
        workout.notes = past.notes
        let item = WorkoutExercise(exercise: past.exercise, order: 0, restSeconds: 0)
        context.insert(item)
        let set = WorkoutSet(order: 0, seconds: past.seconds, distanceMeters: past.distanceMeters)
        insert(set, into: item)
        (set.isCompleted, set.completedAt) = (true, end)
        workout.items = [item]
        save()
        rebuildHistory()
        return workout
    }

    // MARK: Corrections

    /// Sets that have a result but no tick. The user decides what happens to them.
    static func unticked(_ workout: Workout) -> [WorkoutSet] {
        workout.orderedItems.flatMap(\.orderedSets).filter { !$0.isCompleted && ($0.reps > 0 || $0.seconds > 0) }
    }
    func tickAll(_ workout: Workout) {
        for set in Self.unticked(workout) { set.isCompleted = true }
        save()
    }

    /// A workout that was done without the phone. It lasts an hour until the user says otherwise.
    func addPast(at start: Date) -> Workout {
        let start = min(start, .now.addingTimeInterval(-3600))
        let workout = Workout(name: Self.defaultName(for: start), startedAt: start)
        context.insert(workout)
        workout.endedAt = start.addingTimeInterval(3600)
        save()
        return workout
    }

    /// Moves a finished workout with all its times. On another day the body weight of that day applies.
    func move(_ workout: Workout, to start: Date) {
        guard let end = workout.endedAt, start < .now else { return }
        let shift = start.timeIntervalSince(workout.startedAt)
        if !Calendar.current.isDate(start, inSameDayAs: workout.startedAt) { workout.bodyweightKg = nil }
        workout.startedAt = start
        workout.endedAt = min(max(end.addingTimeInterval(shift), start), .now)
        for set in workout.orderedItems.flatMap(\.orderedSets) { set.completedAt = set.completedAt?.addingTimeInterval(shift) }
        save()
    }
    func setDuration(_ minutes: Int, of workout: Workout) {
        guard workout.endedAt != nil, minutes > 0 else { return }
        workout.endedAt = min(workout.startedAt.addingTimeInterval(Double(minutes) * 60), .now)
        save()
    }

    /// Cleans up a finished workout after it was edited, then refreshes records.
    func commitEdits(_ workout: Workout) {
        deletedSet = nil
        // Unticking everything must not erase the workout. Deleting it is a separate, confirmed step.
        guard workout.hasCompletedSets else {
            for set in workout.orderedItems.flatMap(\.orderedSets) where (set.reps > 0 || set.seconds > 0) { set.isCompleted = true }
            save()
            rebuildHistory()
            errorMessage = workout.hasCompletedSets
                ? "Trening musi mieć co najmniej jedną zaliczoną serię, więc serie znów są odhaczone. Cały trening usuniesz w menu treningu."
                : "Ten trening nie ma już żadnej serii. Dodaj ją albo usuń trening w menu treningu."
            return
        }
        for item in workout.orderedItems {
            let open = item.orderedSets.filter { !$0.isCompleted }
            if open.count == item.orderedSets.count {
                workout.items?.removeAll { $0.id == item.id }
                context.delete(item)
            } else if !open.isEmpty {
                item.sets?.removeAll { !$0.isCompleted }
                open.forEach(context.delete)
            }
        }
        save()
        rebuildHistory()
    }

    func discardActive() {
        guard let workout = active else { return }
        deletedSet = nil
        dropTimer()
        stopRest()
        forgetPlan(of: workout)
        context.delete(workout)
        active = nil
        save()
    }

    func delete(_ workout: Workout) {
        forgetPlan(of: workout)
        context.delete(workout)
        save()
        rebuildHistory()
    }

    /// Records are always derived from all workouts, so an edit or a delete can never leave a wrong one behind.
    func rebuildHistory() {
        reload()
        do {
            for old in try context.fetch(FetchDescriptor<PersonalRecord>()) { context.delete(old) }
            for entry in StrengthAnalytics.records(sessions: sessions) { context.insert(PersonalRecord(entry)) }
            try context.save()
        } catch { errorMessage = "Nie udało się przeliczyć rekordów. \(error.localizedDescription)" }
    }

    func save() {
        changes += 1
        do { try context.save() } catch { errorMessage = "Nie udało się zapisać zmian. \(error.localizedDescription)" }
    }

    // MARK: Lookups

    /// The snapshot all screens show, with the body weight of that day.
    func record(for workout: Workout) -> SessionRecord { sessions.first { $0.id == workout.id } ?? workout.record }

    /// The latest earlier workout with completed sets of this exercise, logged in the same way.
    /// Without a variant, the machine used last counts.
    func previousPerformance(of slug: String, kind: ExerciseKind? = nil, variant: String? = nil, before workout: Workout? = nil) -> (date: Date, sets: [SetRecord], kind: ExerciseKind, variant: String)? {
        let limit = workout?.startedAt ?? .distantFuture
        for session in sessions where session.date < limit && session.id != workout?.id {
            guard let match = session.performance(of: slug, kind: kind, variant: variant) else { continue }
            return (session.date, match.workingSets, match.kind, match.variant)
        }
        return nil
    }

    /// What to use for an exercise in the workout that follows `session`, or in the next one of all.
    func nextStep(for slug: String, kind: ExerciseKind? = nil, variant: String? = nil, after session: SessionRecord? = nil, before workout: Workout? = nil) -> NextStep? {
        let limit = session?.date ?? workout?.startedAt ?? .distantFuture
        let past = sessions.lazy.filter { (session == nil ? $0.date < limit : $0.date <= limit) && $0.id != workout?.id }
            .compactMap { session in session.performance(of: slug, kind: kind, variant: variant).map { (session.date, $0) } }.prefix(21)
        guard let (date, last) = past.first else { return nil }
        let earlier = past.dropFirst().filter { $0.1.kind == last.kind && $0.1.variant == last.variant }.map(\.1)
        let goal = (workout?.id ?? session?.id).flatMap { planned[$0]?.targets.first { $0.exerciseID == slug } }, range = goal.flatMap { $0.kind.usesReps ? $0.range : nil }
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: workout?.startedAt ?? .now)).day
        // In a lighter week the workout repeats the last weights. What comes after the workout is for the time after it.
        if workout != nil, settings.isLighterWeek() { return Coach.repeating(last) }
        return Coach.nextStep(for: last, previous: earlier.first, unit: settings.values.weightUnit, daysSince: days, range: range, history: Array(earlier),
                              machineStep: settings.values.weightSteps[WeightSteps.key(slug, last.variant)])
    }

    /// Puts the suggested weight into the sets that are not done yet.
    func apply(_ step: NextStep, to item: WorkoutExercise) {
        for set in item.orderedSets where !set.isCompleted && !set.isWarmup { set.weightKg = step.weightKg }
        save()
    }

    func sessions(from start: Date?, to end: Date = .distantFuture) -> [SessionRecord] {
        sessions.filter { $0.date >= (start ?? .distantPast) && $0.date < end }
    }

    static func defaultName(for date: Date) -> String {
        switch Calendar.current.component(.hour, from: date) {
        case 5..<12: "Trening poranny"
        case 12..<18: "Trening popołudniowy"
        default: "Trening wieczorny"
        }
    }
}
