import Foundation

/// What the iPhone tells the watch about the running workout. Only the latest one counts.
public struct WatchState: Codable, Hashable, Sendable {
    public struct NextSet: Codable, Hashable, Sendable {
        public var id: UUID
        public var exercise: String
        public var number: Int
        public var count: Int
        /// Already in the user's unit, such as "60 kg". Empty when there is no weight.
        public var weight: String
        public var isTimed: Bool
        /// Suggested repetitions, or seconds for a timed exercise.
        public var amount: Int
        public init(id: UUID, exercise: String, number: Int, count: Int, weight: String, isTimed: Bool, amount: Int) {
            self.id = id
            self.exercise = exercise
            self.number = number
            self.count = count
            self.weight = weight
            self.isTimed = isTimed
            self.amount = amount
        }
    }
    /// Nil when no workout is running.
    public var workoutName: String?
    public var completedSets: Int
    public var next: NextSet?
    public var restEndsAt: Date?
    // Optional, so that an iPhone and a watch with different versions still understand each other.
    public var startedAt: Date?
    public var totalSets: Int?
    /// The user records with Apple's Workout app, so FORGE on the watch shouldn't offer its own recording first.
    public var usesAppleWorkout: Bool?

    public init(workoutName: String? = nil, completedSets: Int = 0, next: NextSet? = nil, restEndsAt: Date? = nil, startedAt: Date? = nil, totalSets: Int? = nil, usesAppleWorkout: Bool? = nil) {
        self.startedAt = startedAt
        self.totalSets = totalSets
        self.usesAppleWorkout = usesAppleWorkout
        self.workoutName = workoutName
        self.completedSets = completedSets
        self.next = next
        self.restEndsAt = restEndsAt
    }
}

/// The watch says that a set is done. Carries the set's id, so a message delivered twice or late changes nothing.
public struct WatchSetDone: Codable, Hashable, Sendable {
    public var setID: UUID
    public var amount: Int
    public init(setID: UUID, amount: Int) {
        self.setID = setID
        self.amount = amount
    }
}

public enum WatchCoding {
    public static let stateKey = "state", doneKey = "done"
    public static func encode(_ value: some Encodable) -> Data { (try? JSONEncoder().encode(value)) ?? Data() }
    public static func decode<T: Decodable>(_ type: T.Type, _ data: Any?) -> T? { (data as? Data).flatMap { try? JSONDecoder().decode(type, from: $0) } }
}
