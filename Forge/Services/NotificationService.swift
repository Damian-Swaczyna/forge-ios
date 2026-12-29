import Foundation
import UserNotifications

/// The part of iOS that keeps planned notifications. Tests replace it.
protocol NotificationQueue: Sendable {
    func pending() async -> [String]
    func remove(_ ids: [String]) async
    func add(_ request: UNNotificationRequest) async throws
}

struct SystemNotificationQueue: NotificationQueue {
    func pending() async -> [String] { await UNUserNotificationCenter.current().pendingNotificationRequests().map(\.identifier) }
    func remove(_ ids: [String]) async { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids) }
    func add(_ request: UNNotificationRequest) async throws { try await UNUserNotificationCenter.current().add(request) }
}

/// Local notifications only. Nothing is sent to a server.
@MainActor
final class NotificationService {
    /// What a reminder needs to know, copied out of the database.
    struct Reminder: Sendable {
        var id: UUID
        var title: String
        var minute: Int
        var takenToday: Bool
    }

    private let queue: any NotificationQueue
    init(queue: any NotificationQueue = SystemNotificationQueue()) { self.queue = queue }
    private var center: UNUserNotificationCenter { .current() }
    private static let restID = "forge.rest"
    private static let supplementPrefix = "forge.supplement."
    private var syncing: Task<Void, Never>?

    func isDenied() async -> Bool { await center.notificationSettings().authorizationStatus == .denied }

    /// Asks once. Later calls return the earlier answer.
    func requestPermission() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func scheduleRest(at date: Date) {
        cancelRest()
        let seconds = date.timeIntervalSinceNow
        guard seconds > 1 else { return }
        let content = UNMutableNotificationContent()
        content.title = "Koniec przerwy"
        content.body = "Czas na kolejną serię."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
        center.add(UNNotificationRequest(identifier: Self.restID, content: content, trigger: trigger))
    }

    func cancelRest() { center.removePendingNotificationRequests(withIdentifiers: [Self.restID]) }

    /// Plans separate reminders for the coming days, so that a day already ticked off stays quiet.
    /// iOS keeps at most 64 pending notifications, which are shared between the supplements.
    /// Runs one after another: two at once could bring back a reminder that was just removed.
    func syncSupplements(_ reminders: [Reminder], now: Date = .now) async {
        let previous = syncing
        previous?.cancel()
        let task = Task {
            await previous?.value
            guard !Task.isCancelled else { return }
            await replaceSupplements(reminders, now: now)
        }
        syncing = task
        await task.value
    }

    private func replaceSupplements(_ reminders: [Reminder], now: Date) async {
        let old = await queue.pending().filter { $0.hasPrefix(Self.supplementPrefix) }
        await queue.remove(old)
        guard !reminders.isEmpty else { return }
        for reminder in reminders {
            for date in Self.dates(for: reminder, days: min(28, max(1, 60 / reminders.count)), now: now) {
                // A newer update is waiting and starts by removing these.
                if Task.isCancelled { return }
                let content = UNMutableNotificationContent()
                content.title = reminder.title
                content.body = "Pora na dzisiejszą porcję. Odhacz ją w FORGE."
                content.sound = .default
                let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
                let id = "\(Self.supplementPrefix)\(reminder.id).\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
                try? await queue.add(UNNotificationRequest(identifier: id, content: content,
                                                            trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
            }
        }
    }

    nonisolated static func dates(for reminder: Reminder, days: Int, now: Date, calendar: Calendar = .current) -> [Date] {
        let today = calendar.startOfDay(for: now)
        return (0..<max(0, days)).compactMap { offset in
            guard !(offset == 0 && reminder.takenToday), let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let date = calendar.date(bySettingHour: reminder.minute / 60, minute: reminder.minute % 60, second: 0, of: day),
                  date > now else { return nil }
            return date
        }
    }
}
