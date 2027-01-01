import Foundation

/// Food that is eaten together often, such as "Moje śniadanie". The values are copied, so a later change of a product doesn't change the set.
public struct FoodSet: Codable, Hashable, Sendable, Identifiable {
    public struct Item: Codable, Hashable, Sendable {
        public var name: String
        public var amount: Double
        public var unit: String
        public var macros: Macros
        /// Values that nobody knows, in the form of the database.
        public var unknown: String
        public var productID: UUID?
        public init(name: String, amount: Double, unit: String, macros: Macros, unknown: String = "", productID: UUID? = nil) {
            self.name = name
            self.amount = amount
            self.unit = unit
            self.macros = macros
            self.unknown = unknown
            self.productID = productID
        }
    }
    public var id: UUID
    public var name: String
    /// The meal that it goes to.
    public var meal: String
    public var items: [Item]
    public init(id: UUID = UUID(), name: String, meal: String, items: [Item]) {
        self.id = id
        self.name = name
        self.meal = meal
        self.items = items
    }
    public var total: Macros { items.map(\.macros).reduce(Macros(), +) }

    /// "Moje śniadanie", "Mój obiad". A meal with a name of the user's own keeps it.
    public static func suggestedName(for meal: String) -> String {
        let own = ["śniadanie": "Moje", "drugie śniadanie": "Moje", "obiad": "Mój", "kolacja": "Moja", "przekąski": "Moje"]
        return own[meal.lowercased()].map { "\($0) \(meal.lowercased())" } ?? meal
    }
    /// A set with the same name is replaced and keeps its place.
    public static func add(_ set: FoodSet, to list: inout [FoodSet]) {
        if let index = list.firstIndex(where: { $0.name.lowercased() == set.name.lowercased() }) {
            list[index] = FoodSet(id: list[index].id, name: set.name, meal: set.meal, items: set.items)
        } else { list.append(set) }
    }
}
