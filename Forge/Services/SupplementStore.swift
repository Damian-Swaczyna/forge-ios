import Foundation
import SwiftData
import ForgeCore

@MainActor
struct SupplementStore {
    let context: ModelContext
    let notifications: NotificationService

    /// Ticks or unticks a day. A day can hold only one log per supplement.
    func toggle(_ supplement: Supplement, on day: Date = .now) {
        if let log = supplement.log(on: day) {
            supplement.logs?.removeAll { $0.id == log.id }
            context.delete(log)
        } else {
            let log = SupplementLog(takenAt: day, dose: supplement.dose)
            context.insert(log)
            supplement.logs = (supplement.logs ?? []) + [log]
        }
        context.commit()
        syncReminders()
    }

    func syncReminders() {
        let all = (try? context.fetch(FetchDescriptor<Supplement>())) ?? []
        let reminders = all.filter { $0.remindersOn && !$0.isArchived }.map {
            NotificationService.Reminder(id: $0.id, title: "\($0.name), \($0.doseText)", minute: $0.reminderMinute, takenToday: $0.log(on: .now) != nil)
        }
        Task { await notifications.syncSupplements(reminders) }
    }
}
