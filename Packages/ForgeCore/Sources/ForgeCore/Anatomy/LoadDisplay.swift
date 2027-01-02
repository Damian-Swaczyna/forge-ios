import Foundation

/// The set that the figure shows: what the user typed in, and where it comes from. FORGE only reads it for the picture.
public struct ShownLoad: Equatable, Sendable {
    public enum Source: Equatable, Sendable {
        /// A set of the running workout: its number and how many there are. Warm-up sets have no number.
        case workout(number: Int?, of: Int)
        /// The newest finished workout with this exercise.
        case last
    }
    public var weightKg: Double
    public var reps: Int
    public var source: Source

    public init(weightKg: Double, reps: Int, source: Source) {
        self.weightKg = weightKg
        self.reps = reps
        self.source = source
    }

    /// The set to do next, or the last one when all are done.
    public static func current(in sets: [SetRecord]) -> ShownLoad? {
        guard let index = sets.firstIndex(where: { !$0.isCompleted }) ?? sets.indices.last else { return nil }
        let set = sets[index], work = sets.filter { !$0.isWarmup }.count
        return ShownLoad(weightKg: set.weightKg, reps: set.reps, source: .workout(number: set.isWarmup ? nil : sets[...index].filter { !$0.isWarmup }.count, of: work))
    }
    /// The heaviest working set of the newest workout.
    public static func last(in sets: [SetRecord]) -> ShownLoad? {
        sets.filter { !$0.isWarmup }.max { ($0.weightKg, $0.reps) < ($1.weightKg, $1.reps) }.map { ShownLoad(weightKg: $0.weightKg, reps: $0.reps, source: .last) }
    }
}

/// How a weight stack is set for a weight. A picture, not a measurement: real machines have other plates, pulleys and levers,
/// so the number of plates says nothing about the force at the handles. More weight never shows fewer plates.
public struct StackSetting: Equatable, Sendable {
    /// Plates that move, counted from the top. The top plate always moves with the cable.
    public let lifted: Int
    /// A small plate on top, for a weight between two plates.
    public let hasExtra: Bool
    /// No weight was given, so there is no pin.
    public let isEmpty: Bool

    /// The upper half of the stack has plates of 5 kg, the lower half of 10 kg, as on many machines.
    public init(weightKg: Double, plates: Int) {
        let plates = max(1, plates), light = (plates + 1) / 2
        guard weightKg.isFinite, weightKg > 0 else {
            lifted = 1
            hasExtra = false
            isEmpty = true
            return
        }
        var left = weightKg, count = 0
        while count < plates {
            let next = count < light ? 5.0 : 10.0
            guard left >= next - 0.01 else { break }
            left -= next
            count += 1
        }
        lifted = max(1, count)
        hasExtra = count > 0 && count < plates && left >= 1
        isEmpty = false
    }
}

/// Plates on a bar or a machine, and heads of a dumbbell, as they are drawn for a weight. Sizes follow common gym plates.
/// A picture, not a measurement; more weight never shows less iron.
public enum LoadLook {
    public struct Plate: Equatable, Sendable {
        public let weightKg: Double
        /// Metres.
        public let radius: Float
        public let thickness: Float
    }

    /// One plate. Bumper plates of 10 kg and more all have the same height, so that the bar lies at the right height on the floor.
    public static func plate(_ weightKg: Double, isBumper: Bool = false) -> Plate {
        let kg = max(0.1, weightKg.isFinite ? weightKg : 0.1)
        if isBumper, kg >= 10 { return Plate(weightKg: kg, radius: 0.225, thickness: Float(min(0.07, 0.014 + 0.0019 * kg))) }
        let sizes: [(kg: Double, radius: Float, thickness: Float)] = [(0.5, 0.062, 0.010), (1.25, 0.080, 0.011), (2.5, 0.097, 0.014), (5, 0.118, 0.018), (10, 0.163, 0.021), (15, 0.200, 0.023), (20, 0.225, 0.025), (25, 0.225, 0.030), (50, 0.225, 0.055)]
        guard let next = sizes.firstIndex(where: { $0.kg >= kg - 0.001 }) else { return Plate(weightKg: kg, radius: 0.225, thickness: 0.055) }
        guard next > 0, sizes[next].kg > kg + 0.001 else { return Plate(weightKg: kg, radius: sizes[next].radius, thickness: sizes[next].thickness) }
        // Plates in pounds lie between two sizes.
        let a = sizes[next - 1], b = sizes[next], t = Float((kg - a.kg) / (b.kg - a.kg))
        return Plate(weightKg: kg, radius: a.radius + (b.radius - a.radius) * t, thickness: a.thickness + (b.thickness - a.thickness) * t)
    }

    /// The plates on one sleeve, the biggest inside. `share` is the part of the weight that hangs there. Plates that find no room are left out.
    public static func plates(weightKg: Double?, barKg: Double, sizesKg: [Double], share: Double, isBumper: Bool, room: Float) -> [Plate] {
        // Without a weight a bar on the floor still needs its plates to lie at the right height.
        guard let weightKg, weightKg.isFinite, weightKg > 0 else { return isBumper ? [plate(10, isBumper: true)] : [] }
        let rest = max(0, weightKg - barKg) * share * 2
        let loading = Plates.load(min(1000, rest), bar: 0, plates: sizesKg)
        var all = (loading?.plates ?? []).flatMap { size in (0..<size.count).map { _ in plate(size.weight, isBumper: isBumper) } }
        if isBumper, (all.first?.radius ?? 0) < 0.22 { all.insert(plate(10, isBumper: true), at: 0) }
        var left = room
        return all.prefix { plate in
            left -= plate.thickness + 0.001
            return left >= 0
        }
    }

    /// Radius and length of each of the two round heads of a dumbbell, in metres: iron of half the weight, a little longer than wide.
    public static func dumbbell(weightKg: Double?) -> (radius: Float, length: Float) {
        let kg = weightKg.flatMap { $0.isFinite && $0 > 0 ? min(80, $0) : nil } ?? 8
        let radius = max(0.030, pow(kg / 2 / (7200 * .pi * 1.0), 1.0 / 3))
        return (Float(radius), Float(radius))
    }
}
