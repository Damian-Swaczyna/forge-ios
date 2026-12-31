import Foundation

/// Apple Health numbers that the Shortcuts app brings when the signature of FORGE has no HealthKit.
/// The text has a line for each reading: kind|start|end|value|unit.
public struct HealthPost: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case steps, activeEnergy, basalEnergy, distance, cycling, restingHeartRate, weight, bodyFat, sleep
        /// One total for each day.
        var isDaily: Bool { ![.weight, .bodyFat, .sleep].contains(self) }
    }
    public struct Reading: Codable, Equatable, Sendable {
        public var start: Date, end: Date
        /// Steps, kcal, metres, beats per minute, kg or percent. Zero for sleep.
        public var value: Double
        public init(start: Date, end: Date, value: Double) { self.start = start; self.end = end; self.value = value }
    }

    public private(set) var readings: [Kind: [Reading]] = [:]
    /// Lines that could not be understood. They are left out instead of guessed.
    public private(set) var skipped = 0
    public var isEmpty: Bool { readings.values.allSatisfy(\.isEmpty) }
    public init() {}

    public init(text: String, decimalSeparator: String = Locale.current.decimalSeparator ?? ".", calendar: Calendar = .current, now: Date = .now) {
        let dates = ISO8601DateFormatter()
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 5, let kind = Kind(rawValue: parts[0]), let start = dates.date(from: parts[1]), start <= now else {
                skipped += 1
                continue
            }
            let end = max(start, dates.date(from: parts[2]) ?? start)
            if kind == .sleep {
                // Longer than a day can't be one phase of sleep.
                guard !parts[3].isEmpty, end.timeIntervalSince(start) < 86_400 else {
                    skipped += 1
                    continue
                }
                if !Self.isAwake(parts[3]) { readings[kind, default: []].append(Reading(start: start, end: end, value: 0)) }
            } else if let number = Self.number(parts[3], decimalSeparator: decimalSeparator), number >= 0, let value = Self.convert(number, unit: parts[4], kind: kind) {
                readings[kind, default: []].append(Reading(start: start, end: end, value: value))
            } else { skipped += 1 }
        }
        for kind in Kind.allCases where kind.isDaily {
            var days: [Date: [Reading]] = [:]
            for reading in readings[kind] ?? [] { days[calendar.startOfDay(for: reading.start), default: []].append(reading) }
            var kept: [Reading] = []
            for (day, group) in days {
                if group.count > 1, kind != .restingHeartRate {
                    // Without a daily total, steps of the iPhone and of the watch would be added twice.
                    skipped += group.count
                    continue
                }
                kept.append(Reading(start: day, end: day, value: group.map(\.value).reduce(0, +) / Double(group.count)))
            }
            readings[kind] = kept.isEmpty ? nil : kept.sorted { $0.start < $1.start }
        }
    }

    /// Adds newer readings. From the first new one on they replace the old ones, so what was deleted or corrected in Apple Health changes here too.
    public mutating func merge(_ new: HealthPost, keepingFrom oldest: Date) {
        for (kind, added) in new.readings {
            guard let first = added.map(\.start).min() else { continue }
            readings[kind] = ((readings[kind] ?? []).filter { $0.start < first } + added).filter { $0.start >= oldest }.sorted { $0.start < $1.start }
        }
        skipped = new.skipped
    }

    /// Time in bed and awake phases. Shortcuts may name them in the language of the phone.
    private static func isAwake(_ phase: String) -> Bool {
        let phase = phase.lowercased()
        return ["bed", "awake", "łóż", "czuw", "budz", "bezsen"].contains { phase.contains($0) }
    }

    static func number(_ text: String, decimalSeparator: String) -> Double? {
        var text = text.filter { !$0.isWhitespace && $0 != "'" && $0 != "’" }
        let comma = text.lastIndex(of: ","), dot = text.lastIndex(of: ".")
        if let comma, let dot {
            // The later one is the decimal separator.
            text.removeAll { $0 == (comma > dot ? "." : ",") }
        } else if let mark = comma ?? dot, String(text[mark]) != decimalSeparator {
            let isGrouping = text.filter { $0 == text[mark] }.count > 1 || text[text.index(after: mark)...].count == 3 && text[mark] == ","
            if isGrouping { text.remove(at: mark); text.removeAll { $0 == "," || $0 == "." } }
        }
        let plain = text.replacingOccurrences(of: ",", with: ".")
        guard !plain.isEmpty, plain.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }) else { return nil }
        return Double(plain)
    }

    /// Nil for a unit that FORGE doesn't know.
    private static func convert(_ value: Double, unit: String, kind: Kind) -> Double? {
        let unit = unit.lowercased()
        let result: Double?
        switch kind {
        case .steps: result = value
        case .restingHeartRate: result = value
        case .activeEnergy, .basalEnergy:
            result = switch unit {
            case "kcal", "cal": value
            case "kj": value / 4.184
            default: nil
            }
        case .distance, .cycling:
            result = switch unit {
            case "km": value * 1000
            case "m": value
            case "mi": value * 1609.344
            default: nil
            }
        case .weight:
            result = switch unit {
            case "kg": value
            case "g": value / 1000
            case "lb", "lbs": value * 0.45359237
            case "st": value * 6.35029318
            default: nil
            }
        case .bodyFat: result = value <= 1 ? value * 100 : value
        case .sleep: result = 0
        }
        guard let result else { return nil }
        let limit: ClosedRange<Double> = switch kind {
        case .steps: 0...200_000
        case .activeEnergy, .basalEnergy: 0...20_000
        case .distance, .cycling: 0...1_000_000
        case .restingHeartRate: 20...250
        case .weight: 20...500
        case .bodyFat: 1...80
        case .sleep: 0...0
        }
        return limit.contains(result) ? result : nil
    }
}
