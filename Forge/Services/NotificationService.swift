import Foundation
import Synchronization
import UserNotifications
import ForgeCore

/// The part of iOS that keeps planned notifications. Tests replace it.
protocol ReminderQueue: Sendable {
    func pending() async -> [String]
    func remove(_ ids: [String]) async
    func add(_ request: UNNotificationRequest) async throws
}

struct SystemReminderQueue: ReminderQueue {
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

    private let queue: any ReminderQueue
    private let presenter = NotificationPresenter()
    init(queue: any ReminderQueue = SystemReminderQueue()) { self.queue = queue }

    /// Without a delegate iOS shows and plays nothing while FORGE is open, not even the end of a rest.
    func start() { center.delegate = presenter }
    /// What a tap on the reminder about a backup does.
    func onBackupTap(_ action: @escaping @MainActor @Sendable () -> Void) { presenter.onBackup.withLock { $0 = action } }
    /// The workout screen shows the end of a rest itself, so a banner on top would only be in the way.
    func setWorkoutVisible(_ isVisible: Bool) { presenter.isWorkoutVisible.withLock { $0 = isVisible } }

    /// A system question in the middle of an automated test would block it.
    private static let asksForPermission: Bool = {
        #if DEBUG
        !ProcessInfo.processInfo.arguments.contains("-forgeTest") && ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil
        #else
        true
        #endif
    }()
    private var center: UNUserNotificationCenter { .current() }
    nonisolated static let restID = "forge.rest"
    nonisolated static let signatureID = "forge.signature"
    nonisolated static let backupID = "forge.backup"
    private static let supplementPrefix = "forge.supplement."
    private var syncing: Task<Void, Never>?
    private var syncingBackup: Task<Void, Never>?

    func isDenied() async -> Bool { await center.notificationSettings().authorizationStatus == .denied }

    /// Asks once. Later calls return the earlier answer.
    func requestPermission() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func scheduleRest(at date: Date) {
        cancelRest()
        guard date.timeIntervalSinceNow > 1 else { return }
        let content = UNMutableNotificationContent()
        content.title = "Koniec przerwy"
        content.body = "Czas na kolejną serię."
        content.sound = .default
        restRequest += 1
        let number = restRequest
        Task {
            // iOS drops notifications without a word when it was never asked. The first rest is the moment when the question makes sense.
            if Self.asksForPermission, await center.notificationSettings().authorizationStatus == .notDetermined { _ = await requestPermission() }
            // Skipped or changed while the question was on the screen.
            guard number == restRequest else { return }
            let left = date.timeIntervalSinceNow
            guard left > 1 else { return }
            try? await center.add(UNNotificationRequest(identifier: Self.restID, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: left, repeats: false)))
        }
    }

    func cancelRest() {
        restRequest += 1
        center.removePendingNotificationRequests(withIdentifiers: [Self.restID])
    }
    private var restRequest = 0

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

    /// When the signature of this installation ends. Nil in the App Store and in the simulator, where the file is missing.
    nonisolated static let signatureEnd: Date? = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision")
        .flatMap { try? Data(contentsOf: $0) }.flatMap(AppSignature.expiration)

    /// Replaces the warning at every launch, because a renewed installation has a new end. Asks for no permission.
    func syncSignature(end: Date? = NotificationService.signatureEnd, now: Date = .now) async {
        await queue.remove([Self.signatureID])
        guard let end, let date = AppSignature.warning(before: end, now: now) else { return }
        let content = UNMutableNotificationContent()
        content.title = "Odnów FORGE w Sideloadly"
        content.body = "Podpis kończy się \(end.formatted(.dateTime.weekday(.wide).hour().minute())). Potem aplikacja się nie otworzy. Zainstaluj ją ponownie, nie usuwając starej, a dane zostaną."
        content.sound = .default
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        try? await queue.add(UNNotificationRequest(identifier: Self.signatureID, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
    }

    /// Plans the one reminder about a backup, or takes it away. It has a fixed name, so there is never a second one. Asks for no permission.
    func syncBackup(workouts: [Date], settings: AppSettings.Values, now: Date = .now) async {
        let previous = syncingBackup
        let task = Task {
            await previous?.value
            await queue.remove([Self.backupID])
            guard settings.remindsOfBackup, let date = BackupReminder.nextNotice(workouts: workouts, last: settings.lastBackup, snoozedUntil: settings.backupSnoozedUntil, every: settings.backupFrequency, now: now) else { return }
            let content = UNMutableNotificationContent()
            content.title = "Zrób kopię danych FORGE"
            content.body = settings.lastBackup.map { "Ostatnia kopia: \($0.formatted(.dateTime.day().month().year())). Zapisz nową poza iPhone'em." } ?? "Nie masz jeszcze kopii. Zapisz ją poza iPhone'em."
            content.sound = .default
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            try? await queue.add(UNNotificationRequest(identifier: Self.backupID, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
        }
        syncingBackup = task
        await task.value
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

/// Decides what a notification does while FORGE is open.
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    let isWorkoutVisible = Mutex(false)
    let onBackup = Mutex<(@MainActor @Sendable () -> Void)?>(nil)

    static func options(for id: String, isWorkoutVisible: Bool) -> UNNotificationPresentationOptions {
        id == NotificationService.restID && isWorkoutVisible ? [.sound] : [.sound, .banner]
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler(Self.options(for: notification.request.identifier, isWorkoutVisible: isWorkoutVisible.withLock { $0 }))
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        if response.notification.request.identifier == NotificationService.backupID, let action = onBackup.withLock({ $0 }) { Task { @MainActor in action() } }
        completionHandler()
    }
}
