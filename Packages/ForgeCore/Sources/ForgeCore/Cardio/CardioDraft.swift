import Foundation

/// One activity from one screenshot, before it is saved. Several of them wait next to each other, and none is ever joined or saved by itself.
public struct CardioDraft: Hashable, Sendable, Identifiable {
    public typealias Field = WorkoutScreenshot.Field
    public var id: UUID
    /// An exercise of the catalog.
    public var exerciseID: String?
    public var start: Date
    /// False when only the day is known.
    public var hasTime: Bool
    public var seconds: Int?
    public var meters: Double?
    public var heartRate: Int?
    public var activeKcal: Int?
    public var isStrength: Bool
    /// Found values that the user should look at. Changing one of them takes it out.
    public var uncertain: Set<Field>
    /// The user said that the values are right.
    public var isConfirmed = false

    public init(id: UUID = UUID(), exerciseID: String? = nil, start: Date, hasTime: Bool = true, seconds: Int? = nil, meters: Double? = nil, heartRate: Int? = nil, activeKcal: Int? = nil,
                isStrength: Bool = false, uncertain: Set<Field> = []) {
        (self.id, self.exerciseID, self.start, self.hasTime, self.seconds, self.meters) = (id, exerciseID, start, hasTime, seconds, meters)
        (self.heartRate, self.activeKcal, self.isStrength, self.uncertain) = (heartRate, activeKcal, isStrength, uncertain)
    }
    public init(_ found: WorkoutScreenshot, now: Date) {
        self.init(exerciseID: found.exerciseID, start: found.start ?? now.addingTimeInterval(-Double(found.seconds ?? 0)), hasTime: found.hasTime, seconds: found.seconds, meters: found.meters,
                  heartRate: found.heartRate, activeKcal: found.activeKcal, isStrength: found.isStrength, uncertain: found.uncertain)
    }

    public enum Problem: Hashable, Sendable {
        case noExercise, noTime, inTheFuture, unconfirmed
        public var text: String {
            switch self {
            case .noExercise: "Wybierz rodzaj cardio."
            case .noTime: "Wpisz czas."
            case .inTheFuture: "Aktywność kończy się w przyszłości. Popraw datę."
            case .unconfirmed: "Sprawdź oznaczone wartości i potwierdź."
            }
        }
    }
    /// What stops it from being saved, the first thing first.
    public func problem(now: Date) -> Problem? {
        if exerciseID == nil { return .noExercise }
        guard let seconds, seconds > 0 else { return .noTime }
        // Without an hour the start is only a guess, and it moves back when it is saved.
        if start > now || hasTime && start.addingTimeInterval(Double(seconds)) > now.addingTimeInterval(60) { return .inTheFuture }
        return uncertain.isEmpty || isConfirmed ? nil : .unconfirmed
    }

    // MARK: The same activity twice

    public enum Likeness: Int, Comparable, Sendable {
        /// Perhaps the same: the times are close, or the day and the length are, without an hour.
        case possible
        /// The same hour and the same length.
        case same
        public static func < (a: Likeness, b: Likeness) -> Bool { a.rawValue < b.rawValue }
    }
    private static func close(_ a: Int, _ b: Int) -> Bool { abs(a - b) <= max(60, max(a, b) * 3 / 100) }

    public static func likeness(_ a: CardioDraft, _ b: CardioDraft, calendar: Calendar = .current) -> Likeness? {
        let length = a.seconds.flatMap { x in b.seconds.map { close(x, $0) } }, way = a.meters.flatMap { x in b.meters.map { abs(x - $0) <= max(x, $0) * 0.02 } }
        if length == false, way == false { return overlap(a, b) ? .possible : nil }
        if a.hasTime, b.hasTime {
            guard abs(a.start.timeIntervalSince(b.start)) < 1800 || overlap(a, b) else { return nil }
            return length == true && way != false && abs(a.start.timeIntervalSince(b.start)) < 1800 ? .same : .possible
        }
        // Without an hour, the day has to be the same, and something has to fit.
        let isDayKnown = !a.uncertain.contains(.start) || !b.uncertain.contains(.start)
        guard calendar.isDate(a.start, inSameDayAs: b.start) || !isDayKnown else { return nil }
        return length == true || way == true ? .possible : nil
    }
    private static func overlap(_ a: CardioDraft, _ b: CardioDraft) -> Bool {
        guard a.hasTime, b.hasTime, let x = a.seconds, let y = b.seconds else { return false }
        return a.start < b.start.addingTimeInterval(Double(y)) && b.start < a.start.addingTimeInterval(Double(x))
    }

    /// The first earlier screenshot of the same import that looks like this one.
    public func twin(in drafts: [CardioDraft], calendar: Calendar = .current) -> (draft: CardioDraft, likeness: Likeness)? {
        guard let index = drafts.firstIndex(where: { $0.id == id }) else { return nil }
        return drafts[..<index].compactMap { other in Self.likeness(other, self, calendar: calendar).map { (other, $0) } }.max { $0.1 < $1.1 }
    }
    /// A saved workout that looks like this activity.
    public func saved(in sessions: [SessionRecord], calendar: Calendar = .current) -> (session: SessionRecord, likeness: Likeness)? {
        sessions.compactMap { session -> (SessionRecord, Likeness)? in
            session.exercises.filter { $0.kind == .cardio }.flatMap(\.workingSets).compactMap { set in
                Self.likeness(CardioDraft(start: session.date, seconds: set.seconds, meters: set.distanceMeters), self, calendar: calendar)
            }.max().map { (session, $0) }
        }.max { $0.1 < $1.1 }
    }

    // MARK: Joining, only when the user says so

    /// Values that both have and that differ. For each of them the user picks one.
    public func differences(from other: CardioDraft) -> [Field] {
        func differ<T: Equatable>(_ a: T?, _ b: T?) -> Bool { a != nil && b != nil && a != b }
        return Field.allCases.filter { field in
            switch field {
            case .exercise: differ(exerciseID, other.exerciseID)
            case .start: hasTime && other.hasTime && start != other.start
            case .seconds: differ(seconds, other.seconds)
            case .meters: differ(meters, other.meters)
            case .heartRate: differ(heartRate, other.heartRate)
            case .activeKcal: differ(activeKcal, other.activeKcal)
            }
        }
    }
    /// Fills in what this one lacks. Where both have a value, only the fields in `taking` come from the other one.
    public func joined(with other: CardioDraft, taking: Set<Field> = []) -> CardioDraft {
        var new = self
        func pick<T>(_ field: Field, _ own: T?, _ its: T?) -> T? {
            guard let its, own == nil || taking.contains(field) else { return own }
            if other.uncertain.contains(field) { new.uncertain.insert(field) } else { new.uncertain.remove(field) }
            return its
        }
        new.exerciseID = pick(.exercise, exerciseID, other.exerciseID)
        new.seconds = pick(.seconds, seconds, other.seconds)
        new.meters = pick(.meters, meters, other.meters)
        new.heartRate = pick(.heartRate, heartRate, other.heartRate)
        new.activeKcal = pick(.activeKcal, activeKcal, other.activeKcal)
        if other.hasTime, !hasTime || taking.contains(.start) {
            (new.start, new.hasTime) = (other.start, true)
            if other.uncertain.contains(.start) { new.uncertain.insert(.start) } else { new.uncertain.remove(.start) }
        }
        new.isStrength = isStrength && other.isStrength
        new.isConfirmed = false
        return new
    }
}
