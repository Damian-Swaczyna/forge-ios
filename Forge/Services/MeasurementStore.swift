import Foundation
import SwiftData
import ForgeCore

extension Notification.Name {
    /// A save failed. The object is the text for the user, shown by the root view.
    static let forgeSaveFailed = Notification.Name("forge.saveFailed")
}

extension ModelContext {
    /// Saves, and tells the user when it didn't work. What was changed stays in memory and is saved with the next change.
    @MainActor @discardableResult
    func commit() -> Bool {
        do {
            try save()
            return true
        } catch {
            NotificationCenter.default.post(name: .forgeSaveFailed, object: "Nie udało się zapisać zmian. \(error.localizedDescription)")
            return false
        }
    }
}

@MainActor
struct MeasurementStore {
    let context: ModelContext

    /// One value per day and kind: a second one on the same day replaces the first, also one from Apple Health. Other days are never touched.
    func save(_ value: Double, kind: MeasurementKind, date: Date) throws {
        let raw = kind.rawValue
        let start = Calendar.current.startOfDay(for: date)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        let sameDay = try context.fetch(FetchDescriptor<BodyMeasurement>(predicate: #Predicate { $0.kindRaw == raw && $0.date >= start && $0.date < end }))
        for imported in sameDay where imported.healthUUID != nil { context.delete(imported) }
        if let existing = sameDay.first(where: { $0.healthUUID == nil }) {
            existing.value = value
        } else {
            context.insert(BodyMeasurement(kind: kind, value: value, date: date))
        }
        try context.save()
    }
}
