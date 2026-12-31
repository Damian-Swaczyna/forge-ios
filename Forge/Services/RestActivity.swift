import ActivityKit
import Foundation
import Observation
import ForgeCore

/// Keeps the countdown on the lock screen and in the Dynamic Island in step with the running workout.
/// iOS only lets an app start it while the app is open, which is where sets are ticked. Later changes also work in the background.
@MainActor
final class RestActivity {
    private let workouts: WorkoutStore
    private let watch: WatchLink
    private var shown: RestCountdown?
    private var generation = 0
    /// Each change waits for the one before it, so an old countdown can't overwrite a new one.
    private var last: Task<Void, Never>?

    init(workouts: WorkoutStore, watch: WatchLink) {
        self.workouts = workouts
        self.watch = watch
    }

    func start() {
        // A workout that ended while FORGE was closed leaves nothing behind.
        if workouts.active == nil { send(nil, workout: "") }
        follow(generation)
    }

    func countdown() -> RestCountdown? {
        var state = RestCountdown(watch.currentState(), restStartedAt: workouts.rest?.startedAt)
        if let timer = workouts.cardioTimer, let set = workouts.cardioTimerSet { state?.show(timer, exercise: set.item?.exerciseName ?? "Cardio", now: .now) }
        return state
    }

    private func follow(_ number: Int) {
        guard number == generation else { return }
        generation += 1
        let next = generation
        let state = withObservationTracking { countdown() } onChange: { [weak self] in Task { @MainActor in self?.follow(next) } }
        guard state != shown else { return }
        // It appears with the first break or stopwatch and then stays until the end of the workout, also when FORGE was closed in between.
        guard state == nil || shown != nil || !Activity<RestAttributes>.activities.isEmpty || state?.isResting(now: .now) == true || state?.isCardio == true else { return }
        shown = state
        send(state, workout: workouts.active?.name ?? "")
    }

    private func send(_ state: RestCountdown?, workout: String) {
        let before = last
        last = Task {
            await before?.value
            await Self.apply(state, workout: workout)
        }
    }

    private nonisolated static func apply(_ state: RestCountdown?, workout: String) async {
        let running = Activity<RestAttributes>.activities
        guard let state else {
            for activity in running { await activity.end(nil, dismissalPolicy: .immediate) }
            return
        }
        // After the end of the break iOS marks the content as out of date, and the view then says that it is time for a set.
        let content = ActivityContent(state: state, staleDate: state.endsAt)
        let current = running.filter { $0.activityState == .active || $0.activityState == .stale }
        if current.isEmpty {
            guard ActivityAuthorizationInfo().areActivitiesEnabled, state.isResting(now: .now) || state.isCardio else { return }
            // Switched off in the settings, or FORGE isn't open. The rest alert works without it.
            _ = try? Activity.request(attributes: RestAttributes(workout: workout), content: content)
        } else {
            for activity in current { await activity.update(content) }
        }
    }
}
