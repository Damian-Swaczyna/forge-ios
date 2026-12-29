import Foundation

/// What FORGE knows about a workout recorded by Apple's Workout app.
public enum AppleWorkoutStatus: Hashable, Sendable {
    /// Apple Health isn't connected, so nothing can be known.
    case notConnected
    case notDetected
    /// Concluded from frequent heart rate samples. Apple gives no way to ask whether another app is recording.
    case detected
    case syncing
    case finished
    case linked
    case failed(String)

    public var title: String {
        switch self {
        case .notConnected: "Apple Zdrowie nie jest połączone"
        case .notDetected: "Nie wykryto aktywnego treningu Apple"
        case .detected: "Wykryto aktywny trening"
        case .syncing: "Trwa synchronizacja"
        case .finished: "Trening Apple zakończony"
        case .linked: "Dane zostały połączone"
        case .failed: "Nie udało się połączyć danych"
        }
    }
}

/// Fresh values from Apple Health during a workout. The watch passes them to the iPhone with a delay that Apple doesn't promise anything about.
public struct AppleLiveData: Hashable, Sendable {
    /// Heart rate from an Apple Watch, oldest first.
    public var heartRate: [Sample]
    /// Active calories since the start of the FORGE workout, all devices merged by Apple Health.
    public var activeKcal: Double?
    /// A lifting workout that was saved to Apple Health and overlaps the FORGE workout.
    public var finishedDuration: TimeInterval?
    public var finishedAt: Date?

    public init(heartRate: [Sample] = [], activeKcal: Double? = nil, finishedDuration: TimeInterval? = nil, finishedAt: Date? = nil) {
        self.finishedAt = finishedAt
        self.heartRate = heartRate.sorted { $0.date < $1.date }
        self.activeKcal = activeKcal
        self.finishedDuration = finishedDuration
    }

    /// Samples in one window that only a running workout produces. Outside of workouts the watch measures every few minutes.
    static let denseCount = 6
    static let denseWindow: TimeInterval = 120
    /// Older than this says nothing about now.
    static let freshness: TimeInterval = 5 * 60

    /// The newest heart rate, while it still describes the present.
    public func currentHeartRate(now: Date) -> Sample? {
        heartRate.last.flatMap { now.timeIntervalSince($0.date) <= Self.freshness && $0.date <= now.addingTimeInterval(60) ? $0 : nil }
    }
    /// After a workout the watch keeps measuring for about three minutes. Those samples don't mean that a new one has begun.
    static let cooldown: TimeInterval = 4 * 60

    public func isRecording(now: Date) -> Bool {
        guard let last = currentHeartRate(now: now) else { return false }
        let begin = finishedAt?.addingTimeInterval(Self.cooldown) ?? .distantPast
        return heartRate.count { $0.date > begin && last.date.timeIntervalSince($0.date) <= Self.denseWindow } >= Self.denseCount
    }
    public func status(now: Date) -> AppleWorkoutStatus {
        if finishedDuration == nil || finishedAt != nil, isRecording(now: now) { return .detected }
        return finishedDuration != nil ? .finished : .notDetected
    }
}
