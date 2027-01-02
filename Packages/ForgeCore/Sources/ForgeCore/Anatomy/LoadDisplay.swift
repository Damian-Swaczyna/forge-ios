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
