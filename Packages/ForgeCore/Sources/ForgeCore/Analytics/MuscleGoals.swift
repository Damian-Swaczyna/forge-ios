import Foundation

/// Sets a week that the user wants for each muscle: one number for all, and own ones where they differ.
public struct MuscleGoals: Hashable, Sendable {
    public var usual: Double
    /// By the raw value of the muscle, which is how the settings keep it.
    public var own: [String: Double]
    public init(usual: Double = 10, own: [String: Double] = [:]) {
        self.usual = usual
        self.own = own
    }
    public subscript(_ muscle: MuscleGroup) -> Double {
        guard let value = own[muscle.rawValue], value.isFinite, value > 0 else { return usual }
        return value
    }
}

extension [MuscleInvolvement] {
    /// Main muscles first, then the helping ones, as how much of the muscle works: a main muscle fully, a helping one by its share.
    public func involvement(of muscle: MuscleGroup) -> MuscleInvolvement? {
        filter { $0.muscle == muscle }.max { ($0.role == .primary ? 1 : 0, $0.contribution) < ($1.role == .primary ? 1 : 0, $1.contribution) }
    }
    /// A lift for several big muscles at once, such as a press, a row or a squat. Flyes, curls and extensions aren't.
    public var isCompound: Bool {
        let big: Set<MuscleGroup> = [.chest, .lats, .frontDelts, .triceps, .quads, .glutes, .hamstrings]
        guard let main = first(where: { $0.role == .primary && big.contains($0.muscle) }) else { return false }
        return filter { $0.muscle != main.muscle }.map(\.contribution).reduce(0, +) >= 1.39
    }
}
