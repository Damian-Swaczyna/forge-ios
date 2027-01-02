import Foundation

/// Everything the modules may look at, copied out of the database. The modules never see the database, photos or names.
public struct AgentSnapshot: Sendable {
    public struct FoodDay: Hashable, Sendable {
        public var date: Date
        /// One total per meal.
        public var meals: [Macros]
        /// Nutrients that some food of the day has no value for. The day's total is then too low.
        public var unknown: Set<Nutrient>
        public init(date: Date, meals: [Macros], unknown: Set<Nutrient> = []) {
            self.date = date
            self.meals = meals
            self.unknown = unknown
        }
        public var total: Macros { meals.reduce(Macros(), +) }
    }
    public struct Circumference: Hashable, Sendable {
        public var name: String
        public var samples: [TracedSample]
        public init(name: String, samples: [TracedSample]) {
            self.name = name
            self.samples = samples
        }
    }

    public var now: Date
    public var calendar: Calendar
    /// Finished workouts, newest first.
    public var sessions: [SessionRecord]
    public var goal: FitnessGoal
    public var weeklyWorkoutGoal: Int
    public var weighting: MuscleWeighting
    public var weeklySetTarget: Double
    public var weightUnit: WeightUnit
    public var food: [FoodDay]
    public var target: Macros
    public var weight: [TracedSample]
    public var waist: [TracedSample]
    public var bodyFat: [TracedSample]
    public var circumferences: [Circumference]
    /// Hours per night, dated by the morning.
    public var sleep: [TracedSample]
    public var restingHeartRate: [TracedSample]
    public var preferences: AgentPreferences
    /// Equipment of exercises that aren't in the catalog.
    public var ownEquipment: [String: Equipment]
    /// The user's own plan in its order. Empty without one.
    public var plan: [PlanDayRecord]
    /// Workouts started from the plan, by the id of the session.
    public var planned: [UUID: PlannedSession]
    /// Steps of the weight that the user set for a machine, see `WeightSteps`.
    public var weightSteps: [String: Double] = [:]
    /// Weekly goals of muscles that differ from `weeklySetTarget`, by the raw value of the muscle.
    public var ownMuscleGoals: [String: Double] = [:]
    public var muscleGoals: MuscleGoals { MuscleGoals(usual: weeklySetTarget, own: ownMuscleGoals) }
    /// Rests and weights to reach from the settings, for questions about the time of a workout.
    public var defaultRest = 90
    public var restByExercise: [String: Int] = [:]
    public var liftGoals: [String: Double] = [:]
    /// Muscles of exercises that aren't in the catalog.
    public var ownMuscles: [String: [MuscleInvolvement]] = [:]

    public init(now: Date, calendar: Calendar = .current, sessions: [SessionRecord] = [], goal: FitnessGoal = .maintenance, weeklyWorkoutGoal: Int = 3,
                weighting: MuscleWeighting = .init(), weeklySetTarget: Double = 10, weightUnit: WeightUnit = .kg, food: [FoodDay] = [], target: Macros = Macros(),
                weight: [TracedSample] = [], waist: [TracedSample] = [], bodyFat: [TracedSample] = [], circumferences: [Circumference] = [],
                sleep: [TracedSample] = [], restingHeartRate: [TracedSample] = [], preferences: AgentPreferences = .init(), ownEquipment: [String: Equipment] = [:],
                plan: [PlanDayRecord] = [], planned: [UUID: PlannedSession] = [:]) {
        self.now = now
        self.calendar = calendar
        self.sessions = sessions.sorted { $0.date > $1.date }
        self.goal = goal
        self.weeklyWorkoutGoal = weeklyWorkoutGoal
        self.weighting = weighting
        self.weeklySetTarget = weeklySetTarget
        self.weightUnit = weightUnit
        self.food = food.sorted { $0.date < $1.date }
        self.target = target
        self.weight = weight.sorted { $0.date < $1.date }
        self.waist = waist.sorted { $0.date < $1.date }
        self.bodyFat = bodyFat.sorted { $0.date < $1.date }
        self.circumferences = circumferences
        self.sleep = sleep.sorted { $0.date < $1.date }
        self.restingHeartRate = restingHeartRate.sorted { $0.date < $1.date }
        self.preferences = preferences
        self.ownEquipment = ownEquipment
        self.plan = plan
        self.planned = planned
    }

    /// Start of the day `days` before today.
    func day(_ days: Int) -> Date { calendar.date(byAdding: .day, value: -days, to: calendar.startOfDay(for: now)) ?? now }
    func sessions(from start: Date, to end: Date) -> [SessionRecord] { sessions.filter { $0.date >= start && $0.date < end } }
    /// Whole calendar days from `date` to now.
    func daysSince(_ date: Date) -> Int { AgentMath.days(from: date, to: now, calendar) }
}

/// What the user told the agent about their taste. Separate from measurements, findings and decisions.
public struct AgentPreferences: Codable, Hashable, Sendable {
    public enum Detail: String, Codable, CaseIterable, Sendable, Identifiable {
        case short, full
        public var id: String { rawValue }
        public var title: String { self == .short ? "Krótko" : "Ze szczegółami" }
    }
    /// Exercises marked as favourites.
    public var favorites: Set<String>
    /// Equipment that may be suggested. Empty means all.
    public var equipment: Set<Equipment>
    public var detail: Detail
    /// Tips on the start screen. Answers to questions work without them.
    public var showsTips: Bool

    public init(favorites: Set<String> = [], equipment: Set<Equipment> = [], detail: Detail = .short, showsTips: Bool = true) {
        self.favorites = favorites
        self.equipment = equipment
        self.detail = detail
        self.showsTips = showsTips
    }
    public func allows(_ item: Equipment?) -> Bool { equipment.isEmpty || item.map(equipment.contains) ?? true }
}

enum AgentMath {
    static func days(from: Date, to: Date, _ calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)).day ?? 0
    }
    static func average(_ values: [Double]) -> Double? { values.isEmpty ? nil : values.reduce(0, +) / Double(values.count) }
    static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted(), middle = sorted.count / 2
        return sorted.count % 2 == 1 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2
    }
    /// "+1,5" or "−2"
    static func signed(_ value: Double, decimals: Int = 1) -> String {
        let text = NumberText.short(abs(value), decimals: decimals)
        return text == "0" ? "0" : (value < 0 ? "−" : "+") + text
    }
    static func percent(_ share: Double) -> String { "\(Int((share * 100).rounded()))%" }

    /// Averages of two neighbouring periods of equal length. Nil when either has fewer than `minimum` values.
    struct Comparison {
        var before: Double, after: Double, countBefore: Int, countAfter: Int, days: Int
        var inputs: Set<DataSource>
        var change: Double { after - before }
        var perWeek: Double { change / (Double(days) / 7) }
    }
    static func compare(_ samples: [TracedSample], days: Int, minimum: Int, in s: AgentSnapshot) -> Comparison? {
        let middle = s.day(days - 1), start = s.day(2 * days - 1)
        let after = samples.filter { $0.date >= middle && $0.date <= s.now }, before = samples.filter { $0.date >= start && $0.date < middle }
        guard after.count >= minimum, before.count >= minimum, let a = average(after.map(\.value)), let b = average(before.map(\.value)) else { return nil }
        return Comparison(before: b, after: a, countBefore: before.count, countAfter: after.count, days: days, inputs: Set((after + before).map(\.source)))
    }
}
