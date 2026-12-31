import Foundation

/// Cardio of one calendar week against the goal. Warm-ups count too: the heart doesn't know the difference.
public struct CardioWeek: Equatable, Sendable {
    public struct Day: Equatable, Sendable, Identifiable {
        public var date: Date
        public var seconds: Int
        public var id: Date { date }
    }
    /// Seven days, in the calendar's own week order.
    public let days: [Day]
    public let seconds: Int
    public let meters: Double
    /// Workouts with cardio in them.
    public let workouts: Int
    public let goalMinutes: Int

    public init(sessions: [SessionRecord], goalMinutes: Int, now: Date, calendar: Calendar = .current) {
        self.goalMinutes = max(1, goalMinutes)
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else {
            (days, seconds, meters, workouts) = ([], 0, 0, 0)
            return
        }
        var bySession: [(date: Date, seconds: Int, meters: Double)] = []
        for session in sessions where session.date >= week.start && session.date < week.end {
            let sets = session.exercises.filter { $0.kind == .cardio }.flatMap(\.sets).filter { $0.isCompleted && $0.seconds > 0 }
            guard !sets.isEmpty else { continue }
            bySession.append((session.date, sets.reduce(0) { $0 + $1.seconds }, sets.reduce(0) { $0 + ($1.distanceMeters ?? 0) }))
        }
        days = (0..<7).compactMap { n in
            guard let date = calendar.date(byAdding: .day, value: n, to: week.start) else { return nil }
            return Day(date: date, seconds: bySession.filter { calendar.isDate($0.date, inSameDayAs: date) }.reduce(0) { $0 + $1.seconds })
        }
        seconds = bySession.reduce(0) { $0 + $1.seconds }
        meters = bySession.reduce(0) { $0 + $1.meters }
        workouts = bySession.count
    }

    /// Whole minutes that are full. Rounded down, so that the goal is never shown as reached too early.
    public var minutes: Int { seconds / 60 }
    /// How full the heart is, 0 to 1.
    public var level: Double { min(1, Double(seconds) / Double(goalMinutes * 60)) }
    public var isReached: Bool { seconds >= goalMinutes * 60 }
    public var minutesLeft: Int { max(0, goalMinutes - minutes) }
}

extension SessionRecord {
    /// Only cardio, without a single strength set. Such a workout doesn't count toward the goal of strength workouts.
    public var isCardioOnly: Bool {
        let done = exercises.filter { !$0.workingSets.isEmpty }
        return !done.isEmpty && done.allSatisfy { $0.kind == .cardio }
    }
}

extension Sequence where Element == SessionRecord {
    /// The workouts that the weekly goal is about.
    public var towardGoal: [SessionRecord] { filter { !$0.isCardioOnly } }
}

/// A stopwatch for one cardio set. It only keeps times, so it goes on while FORGE is closed.
public struct CardioTimer: Codable, Hashable, Sendable {
    public var setID: UUID
    public var goalSeconds: Int
    /// Time from before the last start.
    public private(set) var collected: TimeInterval = 0
    /// Nil while paused.
    public private(set) var resumedAt: Date?

    public static let longest: TimeInterval = 36_000

    public init(setID: UUID, goalSeconds: Int, collected: TimeInterval = 0, now: Date) {
        self.setID = setID
        self.goalSeconds = goalSeconds
        self.collected = collected
        resumedAt = now
    }

    public var isRunning: Bool { resumedAt != nil }
    /// Never negative, also after the clock of the phone was moved back, and at most ten hours.
    public func elapsed(at now: Date) -> TimeInterval { min(Self.longest, collected + max(0, resumedAt.map { now.timeIntervalSince($0) } ?? 0)) }
    public func progress(at now: Date) -> Double { goalSeconds > 0 ? min(1, elapsed(at: now) / Double(goalSeconds)) : 1 }
    /// The moment a running stopwatch would have started without any break. For clocks that iOS draws by itself.
    public var startedAt: Date? { resumedAt.map { $0.addingTimeInterval(-collected) } }

    public mutating func pause(at now: Date) {
        collected = elapsed(at: now)
        resumedAt = nil
    }
    public mutating func resume(at now: Date) { if resumedAt == nil { resumedAt = now } }
}
