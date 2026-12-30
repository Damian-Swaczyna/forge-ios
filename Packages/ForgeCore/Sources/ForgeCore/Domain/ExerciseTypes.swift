import Foundation

/// Decides which inputs a set has and which numbers may be compared with each other.
public enum ExerciseKind: String, Codable, CaseIterable, Sendable, Identifiable {
    /// External load × reps (barbell, dumbbell, machine, cable).
    case weighted
    /// Body weight × reps, with optional added load.
    case bodyweight
    /// Body weight minus machine or band assistance.
    case assisted
    /// Held for time.
    case timed
    /// Minutes on a machine or outside, with an optional distance. Not strength training: it never counts as sets for a muscle.
    case cardio

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .weighted: "Ciężar × powtórzenia"
        case .bodyweight: "Masa ciała"
        case .assisted: "Ze wspomaganiem"
        case .timed: "Na czas"
        case .cardio: "Czas i dystans"
        }
    }
    public var weightLabel: String? {
        switch self {
        case .weighted: "Ciężar"
        case .bodyweight: "Dodatkowo"
        case .assisted: "Wspomaganie"
        case .timed, .cardio: nil
        }
    }
    public var usesReps: Bool { self != .timed && self != .cardio }
}

public enum ExerciseCategory: String, Codable, CaseIterable, Sendable, Identifiable {
    case chest, back, shoulders, arms, legs, core, cardio
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .chest: "Klatka"
        case .back: "Plecy"
        case .shoulders: "Barki"
        case .arms: "Ramiona"
        case .legs: "Nogi"
        case .core: "Brzuch"
        case .cardio: "Cardio"
        }
    }
}

public enum Equipment: String, Codable, CaseIterable, Sendable, Identifiable {
    case barbell, dumbbell, machine, cable, bodyweight, kettlebell, band, other
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .barbell: "Sztanga"
        case .dumbbell: "Hantle"
        case .machine: "Maszyna"
        case .cable: "Wyciąg"
        case .bodyweight: "Masa ciała"
        case .kettlebell: "Kettlebell"
        case .band: "Guma"
        case .other: "Inne"
        }
    }
}

public enum Difficulty: String, Codable, CaseIterable, Sendable, Identifiable {
    case beginner, intermediate, advanced
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .beginner: "Początkujący"
        case .intermediate: "Średni"
        case .advanced: "Zaawansowany"
        }
    }
}

/// A built-in exercise. `id` is a stable slug that saved workouts refer to.
public struct ExerciseDefinition: Identifiable, Sendable, Hashable {
    public let id: String
    public let name: String
    public let category: ExerciseCategory
    public let equipment: Equipment
    public let kind: ExerciseKind
    public let difficulty: Difficulty
    /// The logged weight is for one side (one dumbbell), so volume counts it twice.
    public let isPerSide: Bool
    /// Share of body weight that is lifted. 0 when it is not meaningful, such as crunches.
    public let bodyweightFraction: Double
    public let muscles: [MuscleInvolvement]
    public let instructions: [String]
}
