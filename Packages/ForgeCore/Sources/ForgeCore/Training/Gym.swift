import Foundation

/// Which plates go on each side of a bar.
public enum Plates {
    public static let standardKg = [25, 20, 15, 10, 5, 2.5, 1.25], standardLb = [45, 35, 25, 10, 5, 2.5]
    public static let barsKg = [20.0, 15, 10, 7.5, 0], barsLb = [45.0, 35, 25, 15, 0]

    public struct Loading: Equatable, Sendable {
        public struct Plate: Equatable, Sendable, Identifiable {
            public var weight: Double
            /// On one side.
            public var count: Int
            public var id: Double { weight }
        }
        public var plates: [Plate]
        /// What is really on the bar. Lower than asked when the plates don't reach it exactly.
        public var total: Double
        public var isExact: Bool
    }

    /// The closest weight that isn't above `total`, with as few plates as possible. All numbers in one unit. Nil when the bar alone is heavier.
    public static func load(_ total: Double, bar: Double, plates: [Double]) -> Loading? {
        guard total.isFinite, bar.isFinite, bar >= 0, total >= bar - 0.001, total <= 1000 else { return nil }
        let sizes = Set(plates.filter { $0.isFinite && $0 >= 0.1 && $0 <= 100 }.map { Int(($0 * 100).rounded()) }).sorted(by: >)
        let goal = Int(((total - bar) * 50 + 0.0001).rounded(.down))
        guard goal > 0, !sizes.isEmpty else { return Loading(plates: [], total: bar, isExact: abs(total - bar) < 0.005) }
        // Fewest plates for every weight up to the goal. Greedy would miss some weights with an unusual set of plates.
        var fewest = [Int](repeating: .max, count: goal + 1), last = [Int](repeating: 0, count: goal + 1)
        fewest[0] = 0
        for weight in 1...goal {
            for size in sizes where size <= weight && fewest[weight - size] != .max && fewest[weight - size] + 1 < fewest[weight] {
                (fewest[weight], last[weight]) = (fewest[weight - size] + 1, size)
            }
        }
        let reached = fewest.lastIndex { $0 != .max } ?? 0
        var counts: [Int: Int] = [:], rest = reached
        while rest > 0 {
            counts[last[rest], default: 0] += 1
            rest -= last[rest]
        }
        let real = bar + Double(reached) / 50
        return Loading(plates: counts.sorted { $0.key > $1.key }.map { .init(weight: Double($0.key) / 100, count: $0.value) }, total: real, isExact: abs(real - total) < 0.005)
    }
}

/// What a gym has. Exercises that can't be done there are left out of lists and suggestions, never out of the history.
public struct GymProfile: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var equipment: Set<Equipment>
    /// Single exercises that aren't possible there although the equipment is, by their slug.
    public var missing: Set<String>
    /// Plates in kilograms.
    public var platesKg: [Double]

    public init(id: UUID = UUID(), name: String, equipment: Set<Equipment> = Set(Equipment.allCases), missing: Set<String> = [], platesKg: [Double] = Plates.standardKg) {
        (self.id, self.name, self.equipment, self.missing, self.platesKg) = (id, name, equipment, missing, platesKg)
    }
    public static let nameLimit = 30

    /// The body and things of the user's own are always there.
    public func has(_ slug: String, _ item: Equipment) -> Bool {
        !missing.contains(slug) && (item == .bodyweight || item == .other || equipment.contains(item))
    }
}
