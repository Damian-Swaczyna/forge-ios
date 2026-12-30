import Foundation

public enum HealthActivity: String, Codable, CaseIterable, Sendable {
    case strength, core, hiit, running, walking, cycling, swimming, rowing, elliptical, stairs, yoga, other

    public var title: String {
        switch self {
        case .strength: "Trening siłowy"
        case .core: "Trening brzucha"
        case .hiit: "HIIT"
        case .running: "Bieg"
        case .walking: "Spacer"
        case .cycling: "Rower"
        case .swimming: "Pływanie"
        case .rowing: "Wioślarz"
        case .elliptical: "Orbitrek"
        case .stairs: "Schody"
        case .yoga: "Joga"
        case .other: "Inna aktywność"
        }
    }

    /// Types people pick on the Watch while lifting. A run during a gym visit is never merged with the lifting.
    public var canBeLifting: Bool { [.strength, .core, .hiit, .other].contains(self) }
}

/// Finds workouts that describe the same training in FORGE and in Apple Health.
public enum HealthMatcher {
    public struct Session: Hashable, Sendable {
        public var id: UUID
        public var start: Date
        public var end: Date
        public init(id: UUID, start: Date, end: Date) {
            self.id = id
            self.start = start
            self.end = end
        }
    }

    public struct Imported: Hashable, Sendable {
        public var id: String
        public var activity: HealthActivity
        public var start: Date
        public var end: Date
        public var isFromWatch: Bool
        public init(id: String, activity: HealthActivity, start: Date, end: Date, isFromWatch: Bool) {
            self.id = id
            self.activity = activity
            self.start = start
            self.end = end
            self.isFromWatch = isFromWatch
        }
    }

    public struct Result: Equatable, Sendable {
        /// FORGE session → Apple Health workouts recorded during it, oldest first. More than one when the recording was stopped and started again.
        public var links: [UUID: [String]] = [:]
        /// Recordings that fit more than one session or only partly. They stay visible until the user decides.
        public var ambiguous: Set<String> = []
        /// Apple Health workouts that repeat another one and must not be listed.
        public var duplicates: Set<String> = []
    }

    static func overlap(_ a: (Date, Date), _ b: (Date, Date)) -> TimeInterval {
        max(0, min(a.1, b.1).timeIntervalSince(max(a.0, b.0)))
    }

    /// What the user decided by hand. It always wins over the rules and survives every new import, because it is kept by the id from Apple Health.
    public enum Choice: Codable, Hashable, Sendable { case session(UUID), separate }

    /// - A lifting-type workout that shares at least half of the shorter of the two times belongs to the FORGE session.
    ///   The one with the longest overlap is linked, the Watch wins a tie.
    /// - Others in the same session are further parts of the recording when they don't overlap what is linked already, and duplicates when they do.
    ///   So calories of the parts can be added up, and nothing is counted twice.
    /// - Two imported workouts of one type that share 80% of the longer one are the same training saved by two apps.
    public static func match(sessions: [Session], imported: [Imported], choices: [String: Choice] = [:]) -> Result {
        var result = Result()
        var used = Set<String>()
        let known = Set(sessions.map(\.id))
        // A choice that points to a deleted workout no longer counts.
        let choices = choices.filter { if case .session(let id) = $0.value { known.contains(id) } else { true } }
        for session in sessions.sorted(by: { $0.start < $1.start }) {
            let length = session.end.timeIntervalSince(session.start)
            let hits = imported.filter { !used.contains($0.id) }.compactMap { item -> (item: Imported, shared: TimeInterval, isChosen: Bool)? in
                let shared = overlap((session.start, session.end), (item.start, item.end))
                if let choice = choices[item.id] { return choice == .session(session.id) ? (item, shared, true) : nil }
                guard item.activity.canBeLifting else { return nil }
                let shorter = min(length, item.end.timeIntervalSince(item.start))
                return shorter > 0 && shared >= shorter / 2 ? (item, shared, false) : nil
            }
            .sorted { ($0.isChosen ? 1 : 0, $0.shared, $0.item.isFromWatch ? 1 : 0, $1.item.id) > ($1.isChosen ? 1 : 0, $1.shared, $1.item.isFromWatch ? 1 : 0, $0.item.id) }
            var parts: [Imported] = []
            for (item, _, _) in hits {
                used.insert(item.id)
                let own = max(1, item.end.timeIntervalSince(item.start))
                // A minute of slack for clocks that differ between devices.
                let isPart = parts.allSatisfy { overlap(($0.start, $0.end), (item.start, item.end)) <= min(60, own * 0.1) }
                if isPart { parts.append(item) } else { result.duplicates.insert(item.id) }
            }
            if !parts.isEmpty { result.links[session.id] = parts.sorted { $0.start < $1.start }.map(\.id) }
        }
        // One recording that spans two FORGE workouts, or one that touches a workout without matching it.
        for item in imported where item.activity.canBeLifting && choices[item.id] == nil && !result.duplicates.contains(item.id) {
            let touched = sessions.count { overlap(($0.start, $0.end), (item.start, item.end)) >= 5 * 60 }
            if touched > 1 || (touched == 1 && !used.contains(item.id)) { result.ambiguous.insert(item.id) }
        }
        let rest = imported.filter { !used.contains($0.id) }.sorted { ($0.isFromWatch ? 0 : 1, $0.start, $0.id) < ($1.isFromWatch ? 0 : 1, $1.start, $1.id) }
        var kept: [Imported] = []
        for item in rest {
            let repeats = choices[item.id] == nil && kept.contains { other in
                let longer = max(item.end.timeIntervalSince(item.start), other.end.timeIntervalSince(other.start))
                return other.activity == item.activity && longer > 0
                    && overlap((item.start, item.end), (other.start, other.end)) >= longer * 0.8
            }
            if repeats { result.duplicates.insert(item.id) } else { kept.append(item) }
        }
        return result
    }
}

/// Everything Apple Health knows about one workout, put together from the parts of its recording.
public struct HealthTotals: Hashable, Sendable {
    public struct Part: Hashable, Sendable {
        public var duration: TimeInterval
        public var activeKcal: Double?
        /// Energy the body would have used anyway during that time.
        public var basalKcal: Double?
        public var averageHeartRate: Double?
        public var maxHeartRate: Double?
        public init(duration: TimeInterval, activeKcal: Double? = nil, basalKcal: Double? = nil, averageHeartRate: Double? = nil, maxHeartRate: Double? = nil) {
            self.duration = duration
            self.activeKcal = activeKcal
            self.basalKcal = basalKcal
            self.averageHeartRate = averageHeartRate
            self.maxHeartRate = maxHeartRate
        }
    }
    public var duration: TimeInterval
    /// Nil when no part has calories.
    public var activeKcal: Double?
    /// Active and basal energy together. Nil unless every part has both, because half a sum would look like the whole.
    public var totalKcal: Double?
    /// Weighted by the length of the parts.
    public var averageHeartRate: Double?
    public var maxHeartRate: Double?
    /// Some part has no calories, so the sum is too low.
    public var isKcalIncomplete: Bool

    /// The parts must not overlap, which `HealthMatcher` guarantees.
    public init(_ parts: [Part]) {
        duration = parts.map(\.duration).reduce(0, +)
        let kcal = parts.compactMap(\.activeKcal)
        activeKcal = kcal.isEmpty ? nil : kcal.reduce(0, +)
        let whole = parts.compactMap { part in part.activeKcal.flatMap { active in part.basalKcal.map { active + $0 } } }
        totalKcal = !whole.isEmpty && whole.count == parts.count ? whole.reduce(0, +) : nil
        isKcalIncomplete = !kcal.isEmpty && kcal.count < parts.count
        let heart = parts.filter { $0.averageHeartRate != nil && $0.duration > 0 }
        let time = heart.map(\.duration).reduce(0, +)
        averageHeartRate = time > 0 ? heart.map { ($0.averageHeartRate ?? 0) * $0.duration }.reduce(0, +) / time : nil
        maxHeartRate = parts.compactMap(\.maxHeartRate).max()
    }
}
