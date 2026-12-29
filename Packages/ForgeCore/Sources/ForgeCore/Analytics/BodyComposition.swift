import Foundation

/// Splits body weight into fat and the rest. Only for days with a measured body fat value: weight alone says nothing about it.
public struct BodyComposition: Hashable, Sendable {
    public var date: Date
    public var weightKg: Double
    public var fatPercent: Double
    public var fatKg: Double { weightKg * fatPercent / 100 }
    public var leanKg: Double { weightKg - fatKg }

    /// Pairs each body fat measurement with the closest weight, at most `maxDays` away.
    public static func series(weights: [Sample], fat: [Sample], maxDays: Double = 3) -> [BodyComposition] {
        fat.sorted { $0.date < $1.date }.compactMap { measured in
            guard (0...100).contains(measured.value),
                  let weight = weights.min(by: { abs($0.date.timeIntervalSince(measured.date)) < abs($1.date.timeIntervalSince(measured.date)) }),
                  abs(weight.date.timeIntervalSince(measured.date)) <= maxDays * 86_400 else { return nil }
            return BodyComposition(date: measured.date, weightKg: weight.value, fatPercent: measured.value)
        }
    }
}
