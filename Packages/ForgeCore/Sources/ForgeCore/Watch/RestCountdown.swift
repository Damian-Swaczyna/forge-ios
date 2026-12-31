import Foundation

/// What the lock screen shows during a workout. Nothing in it comes from Apple Health.
public struct RestCountdown: Codable, Hashable, Sendable {
    public var startedAt: Date?
    public var endsAt: Date?
    /// Such as "Wyciskanie na maszynie".
    public var exercise: String
    /// Such as "Seria 2 z 3 · 55 kg".
    public var detail: String
    /// Set while the stopwatch for cardio runs: the moment it would have started without breaks.
    public var cardioSince: Date?
    /// Seconds on a stopwatch that is paused.
    public var cardioPausedAt: Int?

    public init(startedAt: Date? = nil, endsAt: Date? = nil, exercise: String = "", detail: String = "", cardioSince: Date? = nil, cardioPausedAt: Int? = nil) {
        self.cardioSince = cardioSince
        self.cardioPausedAt = cardioPausedAt
        self.startedAt = startedAt
        self.endsAt = endsAt
        self.exercise = exercise
        self.detail = detail
    }

    /// The same facts as on the watch, so the two never disagree. Nil when no workout is running.
    public init?(_ state: WatchState, restStartedAt: Date?) {
        guard state.workoutName != nil else { return nil }
        self.init(startedAt: restStartedAt, endsAt: state.restEndsAt)
        guard let next = state.next else { return }
        exercise = next.exercise
        detail = "Seria \(next.number) z \(next.count)" + (next.weight.isEmpty ? "" : " · \(next.weight)")
    }

    /// The span to count down. Nil without a break, and never upside down.
    public var interval: ClosedRange<Date>? {
        guard let endsAt else { return nil }
        return min(startedAt ?? endsAt, endsAt)...endsAt
    }
    public func isResting(now: Date) -> Bool { endsAt.map { $0 > now } ?? false }
    /// The stopwatch takes the place of the countdown.
    public var isCardio: Bool { cardioSince != nil || cardioPausedAt != nil }

    /// Shows the stopwatch instead of the next set.
    public mutating func show(_ timer: CardioTimer, exercise: String, now: Date) {
        (startedAt, endsAt) = (nil, nil)
        self.exercise = exercise
        detail = "Cel \(NumberText.duration(timer.goalSeconds))"
        cardioSince = timer.startedAt
        cardioPausedAt = timer.isRunning ? nil : Int(timer.elapsed(at: now))
    }
}

#if os(iOS)
import ActivityKit

public struct RestAttributes: ActivityAttributes {
    public typealias ContentState = RestCountdown
    public var workout: String
    public init(workout: String) { self.workout = workout }
}
#endif
