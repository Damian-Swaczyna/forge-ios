import Foundation

/// Which meal to offer at this time of day. Goes by the names, because users add, remove and reorder them.
public enum MealSuggestion {
    public static func name(from names: [String], hour: Int) -> String? {
        let wanted: [String] = switch hour {
        case 4..<10: ["sniadan", "breakfast"]
        case 10..<12: ["drugie sniadan", "drugie", "lunch", "przekas", "sniadan"]
        case 12..<17: ["obiad", "lunch", "dinner"]
        case 17..<21: ["kolac", "supper", "dinner"]
        default: ["przekas", "kolac", "snack"]
        }
        let plain = names.map { AgentAnswers.tokens($0).joined(separator: " ") }
        for word in wanted {
            // "Śniadanie" must not end up as "Drugie śniadanie", so the start of the name goes first.
            if let i = plain.firstIndex(where: { $0.hasPrefix(word) }) ?? plain.firstIndex(where: { $0.contains(word) }) { return names[i] }
        }
        guard !names.isEmpty else { return nil }
        // Own names, such as "Posiłek 1" to "Posiłek 4": spread over the day from 6 to 22.
        return names[min(names.count - 1, max(0, (hour - 6) * names.count / 16))]
    }
}
