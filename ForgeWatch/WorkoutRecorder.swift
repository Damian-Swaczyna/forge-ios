import Foundation
import HealthKit
import Observation

/// Records a strength workout with the watch sensors and saves it to Apple Health.
/// The iPhone app then finds it there and links it with the sets.
@MainActor @Observable
final class WorkoutRecorder {
    struct Summary: Equatable {
        var duration: TimeInterval
        var averageHeartRate: Double?
        var maxHeartRate: Double?
        var kcal: Double?
    }
    enum Phase: Equatable { case idle, starting, running, paused, saving, finished(Summary), failed(String) }

    private(set) var phase = Phase.idle
    private(set) var heartRate: Double?
    private(set) var kcal: Double?
    private var averageHeartRate: Double?
    private var maxHeartRate: Double?

    private let store = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var events: Events?
    private var discards = false
    private var isRescuing = false
    private var previewStart: Date?

    var isActive: Bool { phase == .running || phase == .paused }
    /// Without the pauses.
    func elapsed(at date: Date) -> TimeInterval { previewStart.map { date.timeIntervalSince($0) } ?? builder?.elapsedTime(at: date) ?? 0 }

    func start() async {
        switch phase {
        case .idle, .finished, .failed: break
        default: return
        }
        guard HKHealthStore.isHealthDataAvailable() else {
            phase = .failed("Apple Zdrowie nie jest dostępne na tym zegarku.")
            return
        }
        phase = .starting
        do {
            try await store.requestAuthorization(toShare: [.workoutType()], read: [HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned)])
            guard store.authorizationStatus(for: .workoutType()) == .sharingAuthorized else {
                phase = .failed("Bez zgody na zapis treningów FORGE nie może nagrywać. Zmienisz to w Ustawieniach zegarka, w sekcji Zdrowie.")
                return
            }
            let configuration = HKWorkoutConfiguration()
            configuration.activityType = .traditionalStrengthTraining
            configuration.locationType = .indoor
            let session = try HKWorkoutSession(healthStore: store, configuration: configuration)
            attach(session)
            let now = Date.now
            session.startActivity(with: now)
            try await builder?.beginCollection(at: now)
            phase = .running
        } catch {
            session?.end()
            clear()
            phase = .failed(Self.text(for: error) ?? "Nie udało się zacząć nagrywania. \(error.localizedDescription)")
        }
    }

    func recover() {
        store.recoverActiveWorkoutSession { [weak self] session, _ in
            guard let session else { return }
            Task { @MainActor in
                self?.attach(session)
                self?.phase = session.state == .paused ? .paused : .running
            }
        }
    }

    private func attach(_ session: HKWorkoutSession) {
        clear()
        let builder = session.associatedWorkoutBuilder()
        builder.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: session.workoutConfiguration)
        let events = Events(
            onState: { [weak self] state in Task { @MainActor in await self?.changed(to: state) } },
            onFailure: { [weak self] text in Task { @MainActor in await self?.fail(text) } },
            onHeart: { [weak self] now, average, highest in
                Task { @MainActor in
                    self?.heartRate = now
                    self?.averageHeartRate = average
                    self?.maxHeartRate = highest
                }
            },
            onEnergy: { [weak self] kcal in Task { @MainActor in self?.kcal = kcal } })
        session.delegate = events
        builder.delegate = events
        self.session = session
        self.builder = builder
        self.events = events
    }

    func togglePause() {
        if phase == .running { session?.pause() } else if phase == .paused { session?.resume() }
    }

    func end(discarding: Bool = false) {
        guard isActive else { return }
        discards = discarding
        phase = .saving
        session?.end()
    }

    func dismissResult() { phase = .idle }

    private func changed(to state: HKWorkoutSessionState) async {
        switch state {
        case .running where phase == .paused: phase = .running
        case .paused where phase == .running: phase = .paused
        // After a failure the recording is already being saved.
        case .ended where phase == .saving && !isRescuing: await save()
        // Ended from outside, without FORGE asking for it.
        case .ended where isActive:
            phase = .saving
            await save()
        default: break
        }
    }

    private func save() async {
        guard let builder else { return }
        let end = Date.now
        do {
            try await builder.endCollection(at: end)
            if discards {
                builder.discardWorkout()
                clear()
                phase = .idle
                return
            }
            let summary = Summary(duration: builder.elapsedTime(at: end), averageHeartRate: averageHeartRate, maxHeartRate: maxHeartRate, kcal: kcal)
            _ = try await builder.finishWorkout()
            clear()
            phase = .finished(summary)
        } catch {
            clear()
            phase = .failed("Trening nie zapisał się w Apple Zdrowiu. \(error.localizedDescription)")
        }
    }

    /// The session is over, for example because Apple's Workout app started one. What was recorded until then is still saved.
    private func fail(_ text: String) async {
        guard isActive || phase == .starting else { return }
        let reason = "Nagrywanie zostało przerwane. \(text)"
        guard isActive, let builder else {
            clear()
            phase = .failed(reason)
            return
        }
        isRescuing = true
        defer { isRescuing = false }
        phase = .saving
        do {
            try await builder.endCollection(at: .now)
            let isSaved = try await builder.finishWorkout() != nil
            clear()
            phase = .failed(isSaved ? "\(reason) Zapisano część do tego momentu." : reason)
        } catch {
            clear()
            phase = .failed("\(reason) Tej części nie udało się zapisać.")
        }
    }

    nonisolated static func text(for error: any Error) -> String? {
        (error as? HKError)?.code == .errorAnotherWorkoutSessionStarted ? "Na zegarku zaczął się inny trening, a działać może tylko jeden." : nil
    }

    private func clear() {
        session = nil
        builder = nil
        events = nil
        discards = false
        heartRate = nil
        kcal = nil
        averageHeartRate = nil
        maxHeartRate = nil
    }

    #if DEBUG
    func preview(heartRate: Double, kcal: Double) {
        self.heartRate = heartRate
        self.kcal = kcal
        previewStart = .now.addingTimeInterval(-1934)
        phase = .running
    }
    #endif
}

/// HealthKit calls back on its own queue. This turns its objects into plain values.
private final class Events: NSObject, HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate, Sendable {
    let onState: @Sendable (HKWorkoutSessionState) -> Void
    let onFailure: @Sendable (String) -> Void
    let onHeart: @Sendable (Double?, Double?, Double?) -> Void
    let onEnergy: @Sendable (Double?) -> Void

    init(onState: @escaping @Sendable (HKWorkoutSessionState) -> Void, onFailure: @escaping @Sendable (String) -> Void,
         onHeart: @escaping @Sendable (Double?, Double?, Double?) -> Void, onEnergy: @escaping @Sendable (Double?) -> Void) {
        self.onState = onState
        self.onFailure = onFailure
        self.onHeart = onHeart
        self.onEnergy = onEnergy
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) { onState(toState) }
    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: any Error) { onFailure(WorkoutRecorder.text(for: error) ?? error.localizedDescription) }
    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let heart = HKQuantityType(.heartRate), energy = HKQuantityType(.activeEnergyBurned)
        if collectedTypes.contains(heart), let s = workoutBuilder.statistics(for: heart) {
            let bpm = HKUnit.count().unitDivided(by: .minute())
            onHeart(s.mostRecentQuantity()?.doubleValue(for: bpm), s.averageQuantity()?.doubleValue(for: bpm), s.maximumQuantity()?.doubleValue(for: bpm))
        }
        if collectedTypes.contains(energy) { onEnergy(workoutBuilder.statistics(for: energy)?.sumQuantity()?.doubleValue(for: .kilocalorie())) }
    }
}
