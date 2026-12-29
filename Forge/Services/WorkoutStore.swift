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
    /// A failed save, shown to the user by the root view.
    var errorMessage: String?

    let context: ModelContext
    private let settings: AppSettings
    private let notifications: NotificationService

    init(context: ModelContext, settings: AppSettings, notifications: NotificationService) {
        self.context = context
        self.settings = settings
        self.notifications = notifications
        reload()
    }

    /// Picks up an unfinished workout after the app was closed and refreshes the snapshots.
    func reload() {
        do {
            let running = FetchDescriptor<Workout>(predicate: #Predicate { $0.endedAt == nil }, sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
            active = try context.fetch(running).first
            let done = FetchDescriptor<Workout>(predicate: #Predicate { $0.endedAt != nil }, sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
            let weights = try weightHistory()
            sessions = try context.fetch(done).map { workout in
                var record = workout.record
                record.bodyweightKg = record.bodyweightKg ?? Self.weight(on: workout.startedAt, in: weights)
                return record
            }
        } catch { errorMessage = "Nie udało się odczytać treningów. \(error.localizedDescription)" }
    }

    private func weightHistory() throws -> [BodyMeasurement] {
        let raw = MeasurementKind.weight.rawValue
        return try context.fetch(FetchDescriptor<BodyMeasurement>(predicate: #Predicate { $0.kindRaw == raw }, sortBy: [SortDescriptor(\.date)]))
    }

    /// Last weight on or before the day, otherwise the first one after it.
    static func weight(on date: Date, in history: [BodyMeasurement]) -> Double? {
        (history.last { $0.date <= date } ?? history.first)?.value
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
            context.insert(copy)
            copy.workout = workout
            for (n, set) in item.orderedSets.filter(\.isCompleted).enumerated() {
                insert(WorkoutSet(order: n, weightKg: set.weightKg, reps: set.reps, seconds: set.seconds, isWarmup: set.isWarmup), into: copy)
            }
        }
        save()
        return workout
    }

    func add(_ exercises: [Exercise], to workout: Workout) {
        var order = (workout.items ?? []).map(\.order).max() ?? -1
        for exercise in exercises {
            order += 1
            let item = WorkoutExercise(exercise: exercise, order: order, restSeconds: settings.values.defaultRest)
            context.insert(item)
            item.workout = workout
            let previous = previousPerformance(of: exercise.slug, before: workout)?.sets ?? []
            let count = previous.isEmpty ? 3 : previous.count
            for n in 0..<count {
                // Weight is prefilled from last time. Reps are left to the user, with last time shown as a hint.
                insert(WorkoutSet(order: n, weightKg: previous.indices.contains(n) ? previous[n].weightKg : 0), into: item)
            }
        }
        save()
    }

    private func insert(_ set: WorkoutSet, into item: WorkoutExercise) {
        context.insert(set)
        set.item = item
    }

    func addSet(to item: WorkoutExercise) {
        let last = item.orderedSets.last
        insert(WorkoutSet(order: (last?.order ?? -1) + 1, weightKg: last?.weightKg ?? 0, seconds: 0), into: item)
        save()
    }

    func delete(_ set: WorkoutSet) {
        let siblings = (set.item?.orderedSets ?? []).filter { $0.id != set.id }
        context.delete(set)
        for (n, s) in siblings.enumerated() { s.order = n }
        save()
    }

    func remove(_ item: WorkoutExercise) {
        let siblings = (item.workout?.orderedItems ?? []).filter { $0.id != item.id }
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
        guard item.kind == .timed ? set.seconds > 0 : set.reps > 0 else { return false }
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

    /// Ends the running workout. Unticked sets and exercises without a completed set are dropped.
    @discardableResult
    func finish() -> Workout? {
        guard let workout = active, workout.hasCompletedSets else { return nil }
        workout.endedAt = max(.now, workout.startedAt)
        workout.bodyweightKg = (try? weightHistory()).flatMap { Self.weight(on: .now, in: $0) }
        stopRest()
        commitEdits(workout)
        return workout
    }

    /// Cleans up a finished workout after it was edited, then refreshes records.
    func commitEdits(_ workout: Workout) {
        for item in workout.orderedItems {
            for set in item.orderedSets where !set.isCompleted { context.delete(set) }
            if !item.orderedSets.contains(where: \.isCompleted) { context.delete(item) }
        }
        save()
        rebuildHistory()
    }

    func discardActive() {
        guard let workout = active else { return }
        stopRest()
        context.delete(workout)
        active = nil
        save()
    }

    func delete(_ workout: Workout) {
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
        do { try context.save() } catch { errorMessage = "Nie udało się zapisać zmian. \(error.localizedDescription)" }
    }

    // MARK: Lookups

    /// The latest earlier workout with completed sets of this exercise.
    func previousPerformance(of slug: String, before workout: Workout? = nil) -> (date: Date, sets: [SetRecord], kind: ExerciseKind)? {
        let limit = workout?.startedAt ?? .distantFuture
        for session in sessions where session.date < limit && session.id != workout?.id {
            guard let match = session.exercises.first(where: { $0.exerciseID == slug && !$0.workingSets.isEmpty }) else { continue }
            return (session.date, match.workingSets, match.kind)
        }
        return nil
    }

    /// What to use for an exercise in the workout that follows `session`, or in the next one of all.
    func nextStep(for slug: String, after session: SessionRecord? = nil, before workout: Workout? = nil) -> NextStep? {
        let limit = session?.date ?? workout?.startedAt ?? .distantFuture
        let past = sessions.filter { (session == nil ? $0.date < limit : $0.date <= limit) && $0.id != workout?.id }
            .lazy.compactMap { $0.exercises.first { $0.exerciseID == slug && !$0.workingSets.isEmpty } }.prefix(2)
        return past.first.flatMap { Coach.nextStep(for: $0, previous: past.dropFirst().first, unit: settings.values.weightUnit) }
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
