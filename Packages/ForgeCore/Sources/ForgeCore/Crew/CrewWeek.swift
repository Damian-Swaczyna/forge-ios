import Foundation

/// One person's week, small enough for a message. It holds no weights, no body data, no food and nothing from Apple Health.
public struct CrewWeek: Codable, Hashable, Sendable, Identifiable {
    public static let format = "forge-ekipa", currentVersion = 1
    public static let nameLimit = 24, sizeLimit = 20_000, crewLimit = 8
    /// Sets that make a part of the body count as trained this week.
    public static let setsForPart = 2.0

    public var format = CrewWeek.format
    public var version = CrewWeek.currentVersion
    /// A random number made for this feature alone. It keeps one person from appearing twice.
    public var person: UUID
    public var name: String
    /// First day of the week, such as "2026-12-28".
    public var week: String
    /// How bright each muscle is, 0 to 1, by its raw name.
    public var muscles: [String: Double]
    public var done: Int
    public var goal: Int
    public var id: UUID { person }

    public var load: [MuscleGroup: Double] { Dictionary(uniqueKeysWithValues: muscles.compactMap { key, value in MuscleGroup(rawValue: key).map { ($0, value) } }) }
    /// Major muscles that got at least a little work.
    public var trained: Set<MuscleGroup> { Set(load.filter { $0.key.isMajor && $0.value >= 0.35 }.keys) }

    static let majors = MuscleGroup.allCases.filter(\.isMajor)
    public var planShare: Double { goal > 0 ? min(1, Double(done) / Double(goal)) : 0 }
    /// Share of the major muscles that were trained. More weight or more sets don't raise it.
    public var balance: Double { Double(trained.count) / Double(Self.majors.count) }
    /// Half for one's own plan, half for balance. Everybody can reach 100.
    public var points: Int { Int((50 * planShare + 50 * balance).rounded()) }

    public init(person: UUID, name: String, sessions: [SessionRecord], goal: Int, weeklyTarget: Double, weighting: MuscleWeighting = .init(), now: Date, calendar: Calendar = .current) {
        self.person = person
        self.name = Self.clean(name)
        self.goal = max(1, goal)
        let interval = calendar.dateInterval(of: .weekOfYear, for: now)
        let own = sessions.filter { interval?.contains($0.date) == true && $0.date <= now }
        week = Self.key(interval?.start ?? now, calendar)
        done = own.towardGoal.count
        // Two steps only, so that the file doesn't give away how much somebody trains.
        muscles = MuscleAnalytics.loads(own, weighting: weighting).reduce(into: [:]) { out, item in
            guard item.value.effectiveSets > 0 else { return }
            out[item.key.rawValue] = item.value.effectiveSets < Self.setsForPart ? 0.3 : item.value.effectiveSets < max(Self.setsForPart, weeklyTarget * 0.6) ? 0.6 : 1
        }
    }

    public static func key(_ date: Date, _ calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    public static func clean(_ name: String) -> String {
        String(name.components(separatedBy: .controlCharacters).joined().trimmingCharacters(in: .whitespacesAndNewlines).prefix(nameLimit))
    }

    public func data() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }

    public enum Failure: Error, Equatable, Sendable {
        case notCrew, newer, tooBig
        public var text: String {
            switch self {
            case .notCrew: "To nie jest plik ekipy z FORGE."
            case .newer: "Ten plik jest z nowszej wersji FORGE. Zaktualizuj aplikację."
            case .tooBig: "Ten plik jest za duży na plik ekipy."
            }
        }
    }
    /// Reads a file from somebody else. Nothing in it is trusted: numbers are cut to what is possible and the points are counted again here.
    public init(file: Data) throws {
        guard file.count <= Self.sizeLimit else { throw Failure.tooBig }
        struct Head: Decodable { let format: String; let version: Int }
        guard let head = try? JSONDecoder().decode(Head.self, from: file), head.format == Self.format else { throw Failure.notCrew }
        guard head.version <= Self.currentVersion else { throw Failure.newer }
        guard var new = try? JSONDecoder().decode(CrewWeek.self, from: file) else { throw Failure.notCrew }
        new.name = Self.clean(new.name)
        let parts = new.week.split(separator: "-").compactMap { Int($0) }
        guard !new.name.isEmpty, new.week.count == 10, parts.count == 3, (2020...2200).contains(parts[0]), (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { throw Failure.notCrew }
        new.muscles = new.muscles.filter { MuscleGroup(rawValue: $0.key) != nil && $0.value.isFinite && $0.value > 0 }.mapValues { min(1, $0) }
        new.goal = min(14, max(1, new.goal))
        new.done = min(21, max(0, new.done))
        self = new
    }
}

/// Everybody whose file was opened on this phone.
public enum Crew {
    /// Adds a week, or replaces an older one of the same person. False when it is not newer in any way or the crew is full.
    public static func add(_ new: CrewWeek, to crew: inout [CrewWeek]) -> Bool {
        if let index = crew.firstIndex(where: { $0.person == new.person }) {
            guard new.week >= crew[index].week, new != crew[index] else { return false }
            crew[index] = new
            return true
        }
        guard crew.count < CrewWeek.crewLimit else { return false }
        crew.append(new)
        return true
    }
    /// The league of one week. Equal points stand in the order of names.
    public static func table(_ crew: [CrewWeek], week: String) -> [CrewWeek] {
        crew.filter { $0.week == week }.sorted { ($1.points, $0.name) < ($0.points, $1.name) }
    }
    /// Major muscles that nobody trained this week. Only for at least two people.
    public static func skippedByAll(_ crew: [CrewWeek]) -> [MuscleGroup] {
        guard crew.count >= 2 else { return [] }
        let trained = crew.reduce(into: Set<MuscleGroup>()) { $0.formUnion($1.trained) }
        return CrewWeek.majors.filter { !trained.contains($0) }
    }
}
