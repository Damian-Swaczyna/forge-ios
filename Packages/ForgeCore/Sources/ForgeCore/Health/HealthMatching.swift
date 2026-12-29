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
        /// FORGE session → Apple Health workout recorded during it.
        public var links: [UUID: String] = [:]
        /// Apple Health workouts that repeat another one and must not be listed.
        public var duplicates: Set<String> = []
    }

    static func overlap(_ a: (Date, Date), _ b: (Date, Date)) -> TimeInterval {
        max(0, min(a.1, b.1).timeIntervalSince(max(a.0, b.0)))
    }

    /// - A lifting-type workout that shares at least half of the shorter of the two times belongs to the FORGE session.
    ///   The one with the longest overlap is linked, the Watch wins a tie, the others are duplicates.
    /// - Two imported workouts of one type that share 80% of the longer one are the same training saved by two apps.
    public static func match(sessions: [Session], imported: [Imported]) -> Result {
        var result = Result()
        var used = Set<String>()
        for session in sessions.sorted(by: { $0.start < $1.start }) {
            let length = session.end.timeIntervalSince(session.start)
            let hits = imported.filter { !used.contains($0.id) && $0.activity.canBeLifting }.compactMap { item -> (Imported, TimeInterval)? in
                let shared = overlap((session.start, session.end), (item.start, item.end))
                let shorter = min(length, item.end.timeIntervalSince(item.start))
                return shorter > 0 && shared >= shorter / 2 ? (item, shared) : nil
            }
            .sorted { ($0.1, $0.0.isFromWatch ? 1 : 0, $1.0.id) > ($1.1, $1.0.isFromWatch ? 1 : 0, $0.0.id) }
            guard let best = hits.first else { continue }
            result.links[session.id] = best.0.id
            used.formUnion(hits.map(\.0.id))
            result.duplicates.formUnion(hits.dropFirst().map(\.0.id))
        }
        let rest = imported.filter { !used.contains($0.id) }.sorted { ($0.isFromWatch ? 0 : 1, $0.start, $0.id) < ($1.isFromWatch ? 0 : 1, $1.start, $1.id) }
        var kept: [Imported] = []
        for item in rest {
            let repeats = kept.contains { other in
                let longer = max(item.end.timeIntervalSince(item.start), other.end.timeIntervalSince(other.start))
                return other.activity == item.activity && longer > 0
                    && overlap((item.start, item.end), (other.start, other.end)) >= longer * 0.8
            }
            if repeats { result.duplicates.insert(item.id) } else { kept.append(item) }
        }
        return result
    }
}
