import Foundation
import Observation
import WatchConnectivity
import ForgeCore

/// Keeps the watch app up to date with the running workout and ticks sets that were finished on the wrist.
@MainActor @Observable
final class WatchLink {
    enum Status { case unsupported, notPaired, notInstalled, ready }
    private(set) var status = Status.unsupported

    private let workouts: WorkoutStore
    private let settings: AppSettings
    private var channel: Channel?
    private var sent: WatchState?
    /// Only the newest observer goes on. Each change of the connection starts a new one.
    @ObservationIgnored private var generation = 0

    init(workouts: WorkoutStore, settings: AppSettings) {
        self.workouts = workouts
        self.settings = settings
    }

    func start() {
        guard channel == nil, WCSession.isSupported() else { return }
        let channel = Channel(
            onStatus: { [weak self] status in Task { @MainActor in self?.update(status) } },
            onSetDone: { [weak self] done in Task { @MainActor in self?.complete(done) } })
        self.channel = channel
        WCSession.default.delegate = channel
        WCSession.default.activate()
    }

    private func update(_ status: Status) {
        self.status = status
        guard status == .ready else { return }
        sent = nil
        generation += 1
        follow(generation)
    }

    /// Sends the state now and again after every change of anything it was made from.
    private func follow(_ number: Int) {
        guard number == generation else { return }
        let state = withObservationTracking { currentState() } onChange: { [weak self] in
            Task { @MainActor in self?.follow(number) }
        }
        guard status == .ready, state != sent else { return }
        do {
            // The system keeps only the newest state for a watch that is out of reach.
            try WCSession.default.updateApplicationContext([WatchCoding.stateKey: WatchCoding.encode(state)])
            sent = state
        } catch {
            // Tried again with the next change.
            sent = nil
        }
    }

    func currentState() -> WatchState {
        guard let workout = workouts.active else { return WatchState(usesAppleWorkout: settings.values.recording == .appleWorkout) }
        // Cardio is entered on the iPhone: the watch counts repetitions or seconds of one set.
        let items = workout.orderedItems.filter { $0.kind != .cardio }
        var state = WatchState(workoutName: workout.name, completedSets: items.flatMap(\.orderedSets).count(where: \.isCompleted), restEndsAt: workouts.rest?.endsAt,
                               startedAt: workout.startedAt, totalSets: items.flatMap(\.orderedSets).count, usesAppleWorkout: settings.values.recording == .appleWorkout)
        // The exercise worked on last comes first, so that skipping ahead on the iPhone is respected.
        let latest = items.max { lastDone($0) < lastDone($1) }.flatMap { lastDone($0) == .distantPast ? nil : $0 }
        let open = ([latest].compactMap { $0 } + items).first { $0.orderedSets.contains { !$0.isCompleted } }
        guard let open, let set = open.orderedSets.first(where: { !$0.isCompleted }) else { return state }
        let sets = open.orderedSets
        let previous = workouts.previousPerformance(of: open.exerciseSlug, kind: open.kind, variant: open.variant, before: workout)?.sets ?? []
        let step = workouts.nextStep(for: open.exerciseSlug, kind: open.kind, variant: open.variant, before: workout)
        let isTimed = open.kind == .timed
        let own = isTimed ? set.seconds : set.reps
        let earlier = sets.last { $0.isCompleted && $0.isWarmup == set.isWarmup }.map { isTimed ? $0.seconds : $0.reps }
        let hint = earlier ?? (isTimed ? step?.seconds : step?.reps) ?? previous.first.map { isTimed ? $0.seconds : $0.reps } ?? 0
        state.next = .init(id: set.id, exercise: open.variant.isEmpty ? open.exerciseName : "\(open.exerciseName) (\(open.variant))", number: (sets.firstIndex { $0.id == set.id } ?? 0) + 1, count: sets.count,
                           weight: isTimed || set.weightKg == 0 ? "" : settings.weight(set.weightKg), isTimed: isTimed,
                           amount: own > 0 ? own : hint > 0 ? hint : isTimed ? 30 : 10)
        return state
    }
    private func lastDone(_ item: WorkoutExercise) -> Date { item.orderedSets.compactMap { $0.isCompleted ? $0.completedAt : nil }.max() ?? .distantPast }

    /// Ignores sets that are already done or gone, so a repeated message is harmless.
    func complete(_ done: WatchSetDone) {
        guard let set = workouts.active?.orderedItems.flatMap(\.orderedSets).first(where: { $0.id == done.setID }), !set.isCompleted,
              (1...3600).contains(done.amount) else { return }
        if set.item?.kind == .timed { set.seconds = done.amount } else { set.reps = done.amount }
        workouts.toggle(set)
    }
}

/// WatchConnectivity calls back on its own queue. This only passes values on.
private final class Channel: NSObject, WCSessionDelegate, Sendable {
    let onStatus: @Sendable (WatchLink.Status) -> Void
    let onSetDone: @Sendable (WatchSetDone) -> Void

    init(onStatus: @escaping @Sendable (WatchLink.Status) -> Void, onSetDone: @escaping @Sendable (WatchSetDone) -> Void) {
        self.onStatus = onStatus
        self.onSetDone = onSetDone
    }

    private func report(_ session: WCSession) {
        guard session.activationState == .activated else { return }
        onStatus(!session.isPaired ? .notPaired : session.isWatchAppInstalled ? .ready : .notInstalled)
    }
    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: (any Error)?) { report(session) }
    func sessionWatchStateDidChange(_ session: WCSession) { report(session) }
    func sessionDidBecomeInactive(_ session: WCSession) {}
    /// The user switched to another watch.
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) { receive(message) }
    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) { receive(userInfo) }
    private func receive(_ values: [String: Any]) {
        if let done = WatchCoding.decode(WatchSetDone.self, values[WatchCoding.doneKey]) { onSetDone(done) }
    }
}
