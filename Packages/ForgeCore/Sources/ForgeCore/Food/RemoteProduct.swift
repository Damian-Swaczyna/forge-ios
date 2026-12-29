import Foundation

public enum Nutrient: String, Codable, CaseIterable, Sendable {
    case kcal, protein, carbs, fat, fiber
    public var title: String {
        switch self {
        case .kcal: "kalorie"
        case .protein: "białko"
        case .carbs: "węglowodany"
        case .fat: "tłuszcz"
        case .fiber: "błonnik"
        }
    }

    /// "protein,fiber", for the database.
    public static func text(_ list: Set<Nutrient>) -> String { allCases.filter(list.contains).map(\.rawValue).joined(separator: ",") }
    public static func list(_ text: String) -> Set<Nutrient> { Set(text.split(separator: ",").compactMap { Nutrient(rawValue: String($0)) }) }
}

/// A product as described by an outside database. The values were typed in by volunteers, so nothing here is taken for granted.
public struct RemoteProduct: Hashable, Sendable, Identifiable {

    public var barcode: String
    public var name: String
    public var brand: String
    public var isLiquid: Bool
    /// Per 100 g or 100 ml. Missing nutrients are 0 here and listed in `missing`.
    public var per100: Macros
    public var missing: [Nutrient]
    /// One serving in g or ml, when the label gives one.
    public var serving: Double?
    public var id: String { barcode }

    public init(barcode: String, name: String, brand: String = "", isLiquid: Bool = false, per100: Macros, missing: [Nutrient] = [], serving: Double? = nil) {
        self.barcode = barcode
        self.name = name
        self.brand = brand
        self.isLiquid = isLiquid
        self.per100 = per100
        self.missing = missing
        self.serving = serving
    }

    /// Values no real food can have, for example grams typed in as milligrams.
    public var isImpossible: Bool {
        let grams = [per100.protein, per100.carbs, per100.fat, per100.fiber]
        return per100.kcal < 0 || per100.kcal > 905 || grams.contains { $0 < 0 || $0 > 100 } || per100.protein + per100.carbs + per100.fat > 101
    }
    /// Labels often leave out fibre, so a product without it is still complete.
    public var missingFromLabel: [Nutrient] { missing.filter { $0 != .fiber } }
    /// The user has to look at the values before they can be logged.
    public var needsReview: Bool { !missingFromLabel.isEmpty || isImpossible || name.isEmpty }
}

enum OpenFoodFactsParser {
    /// Nil when the object isn't a usable product.
    static func product(_ json: [String: Any]) -> RemoteProduct? {
        guard let raw = text(json["code"]), let barcode = Barcode.normalized(raw) else { return nil }
        let name = ["product_name_pl", "product_name", "generic_name_pl", "generic_name"].lazy.compactMap { text(json[$0]) }.first ?? ""
        let nutriments = json["nutriments"] as? [String: Any] ?? [:]
        func value(_ key: String) -> Double? { number(nutriments["\(key)_100g"]) }
        let kcal = value("energy-kcal") ?? (value("energy-kj") ?? value("energy")).map { $0 / 4.184 }
        let known: [(Nutrient, Double?)] = [(.kcal, kcal), (.protein, value("proteins")), (.carbs, value("carbohydrates")), (.fat, value("fat")), (.fiber, value("fiber"))]
        let serving = number(json["serving_quantity"])
        return RemoteProduct(
            barcode: barcode, name: name, brand: brand(json["brands"]), isLiquid: isLiquid(json),
            per100: Macros(kcal: rounded(kcal), protein: rounded(known[1].1), carbs: rounded(known[2].1), fat: rounded(known[3].1), fiber: rounded(known[4].1)),
            missing: known.filter { $0.1 == nil }.map(\.0),
            serving: serving.flatMap { (1...2000).contains($0) ? $0 : nil })
    }

    private static func rounded(_ value: Double?) -> Double { ((value ?? 0) * 100).rounded() / 100 }

    /// Text can be plain or one value per language.
    private static func text(_ value: Any?) -> String? {
        let found: String? = switch value {
        case let string as String: string
        case let languages as [String: Any]: ["pl", "main", "en"].lazy.compactMap { languages[$0] as? String }.first { !$0.isEmpty } ?? languages.values.lazy.compactMap { $0 as? String }.first
        case let number as NSNumber: number.stringValue
        default: nil
        }
        let clean = found?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return clean.isEmpty ? nil : clean
    }

    private static func brand(_ value: Any?) -> String {
        let all = (value as? [String]) ?? (value as? String)?.components(separatedBy: ",") ?? []
        // The search answers with a language in front: "xx:Bakoma".
        return (all.first ?? "").replacingOccurrences(of: "^[a-z]{2}:", with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }

    static func number(_ value: Any?) -> Double? {
        let found: Double? = switch value {
        case let number as NSNumber: number.doubleValue
        case let string as String: NumberText.parse(string)
        default: nil
        }
        return found.flatMap { $0.isFinite ? $0 : nil }
    }

    /// Decided by the package size, because the database has no "is a drink" field.
    private static func isLiquid(_ json: [String: Any]) -> Bool {
        if let unit = text(json["product_quantity_unit"])?.lowercased() { return ["ml", "cl", "dl", "l"].contains(unit) }
        let size = text(json["quantity"])?.lowercased() ?? ""
        return size.range(of: #"\d\s*(ml|cl|dl|l|litr[a-zóy]*)\b"#, options: .regularExpression) != nil
    }
}
