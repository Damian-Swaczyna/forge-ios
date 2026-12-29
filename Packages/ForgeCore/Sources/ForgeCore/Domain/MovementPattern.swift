import Foundation

/// What a whole exercise does. One exercise has exactly one pattern, so a set is never counted on both sides of a balance.
public enum MovementPattern: String, Codable, CaseIterable, Sendable {
    case push, pull, quads, hips, upperOther, lowerOther, core

    public var isUpper: Bool { [.push, .pull, .upperOther].contains(self) }
    public var isLower: Bool { [.quads, .hips, .lowerOther].contains(self) }

    private static func of(_ muscle: MuscleGroup) -> MovementPattern {
        switch muscle {
        case .chest, .frontDelts, .triceps: .push
        case .lats, .rhomboids, .rearDelts, .biceps, .traps: .pull
        case .quads: .quads
        case .glutes, .hamstrings, .lowerBack: .hips
        case .sideDelts, .forearms, .rotatorCuff: .upperOther
        case .adductors, .calves, .tibialis: .lowerOther
        case .abs, .obliques: .core
        }
    }

    /// Decided by the main muscles. The order of `allCases` settles a tie, so a squat with equal quads and glutes is a quad exercise.
    public init?(_ muscles: [MuscleInvolvement]) {
        let main = muscles.filter { $0.role == .primary }
        let counts = Dictionary(grouping: main.isEmpty ? muscles : main) { Self.of($0.muscle) }.mapValues { $0.map(\.contribution).reduce(0, +) }
        guard let best = counts.values.max(), let pattern = Self.allCases.first(where: { counts[$0] == best }) else { return nil }
        self = pattern
    }
}
