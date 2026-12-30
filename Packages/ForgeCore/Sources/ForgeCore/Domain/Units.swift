import Foundation

/// Everything is stored in kg and cm. Units only change what is shown and typed.
public enum WeightUnit: String, Codable, CaseIterable, Sendable, Identifiable {
    case kg, lb
    public var id: String { rawValue }
    static let kgPerLb = 0.45359237
    public func fromKg(_ kg: Double) -> Double { self == .kg ? kg : kg / Self.kgPerLb }
    public func toKg(_ value: Double) -> Double { self == .kg ? value : value * Self.kgPerLb }
    /// Usual smallest jump on a bar.
    public var step: Double { self == .kg ? 2.5 : 5 }
}

public enum LengthUnit: String, Codable, CaseIterable, Sendable, Identifiable {
    case cm, inch = "in"
    public var id: String { rawValue }
    public func fromCm(_ cm: Double) -> Double { self == .cm ? cm : cm / 2.54 }
    public func toCm(_ value: Double) -> Double { self == .cm ? value : value * 2.54 }
}

public enum NumberText {
    /// "60", "62.5", never "60.0".
    public static func short(_ value: Double, decimals: Int = 1, locale: Locale = .current) -> String {
        value.formatted(.number.precision(.fractionLength(0...decimals)).locale(locale))
    }

    /// Accepts both "62.5" and "62,5". Rejects negatives and anything that is not a number.
    public static func parse(_ text: String) -> Double? {
        let clean = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !clean.isEmpty, clean.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
              let value = Double(clean), value.isFinite else { return nil }
        return value
    }

    public static func duration(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}

public enum Plural {
    /// Polish plural forms: 1 seria, 2 serie, 5 serii, 12 serii, 22 serie.
    public static func form(_ count: Int, _ one: String, _ few: String, _ many: String) -> String {
        let n = abs(count)
        if n == 1 { return one }
        return (2...4).contains(n % 10) && !(12...14).contains(n % 100) ? few : many
    }
    public static func text(_ count: Int, _ one: String, _ few: String, _ many: String) -> String {
        "\(count) \(form(count, one, few, many))"
    }
    public static func sets(_ n: Int) -> String { text(n, "seria", "serie", "serii") }
    /// After a verb: usuń 1 serię, zachowaj 2 serie.
    public static func setsAsObject(_ n: Int) -> String { text(n, "serię", "serie", "serii") }
    public static func workouts(_ n: Int) -> String { text(n, "trening", "treningi", "treningów") }
}
