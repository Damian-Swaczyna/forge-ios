import Foundation
import HealthKit
import Observation
import UIKit
import SwiftData
import ForgeCore

/// Reading failed. That is something else than "there is no data", and the screens say so.
struct HealthProblem: LocalizedError, Equatable {
    let text: String
    var errorDescription: String? { text }
}

/// Copies Apple Health data into the local database and links it with FORGE workouts.
/// iOS doesn't tell an app that reading was refused: it just returns nothing. So an empty answer never deletes anything here.
@MainActor @Observable
final class HealthSync {
    private(set) var isSyncing = false
    private(set) var errorMessage: String?
    /// Fresh values during the running workout. Nil until the first answer.
    private(set) var live: AppleLiveData?
    private(set) var liveError: String?
    /// Recordings that don't clearly belong to one FORGE workout. The user decides.
    private(set) var ambiguous: Set<String> = []

    /// Why the last run of the shortcut brought less than expected.
    private(set) var shortcutNote: String?

    private let direct: any HealthReading
    private let inbox: HealthInbox
    private var reader: any HealthReading { usesShortcut ? inbox : direct }
    /// Opens a link. Tests replace it.
    var open: @MainActor (URL) async -> Bool = { await UIApplication.shared.open($0) }
    private let workouts: WorkoutStore
    private let settings: AppSettings
    private var context: ModelContext { workouts.context }

    init(reader: any HealthReading, inbox: HealthInbox = HealthInbox(), workouts: WorkoutStore, settings: AppSettings) {
        direct = reader
        self.inbox = inbox
        self.workouts = workouts
        self.settings = settings
    }

    var isAvailable: Bool { reader.isAvailable }
    var isConnected: Bool { settings.values.healthConnected }
    /// The Shortcuts app brings the numbers, because the signature has no HealthKit.
    var usesShortcut: Bool { settings.values.healthFromShortcut }
    /// Recorded workouts and live heart rate come only straight from Apple Health.
    var readsWorkouts: Bool { isConnected && !usesShortcut }
    var lastSync: Date? { settings.values.healthLastSync }

    /// Shows the system permission sheet the first time.
    func connect() async {
        guard isAvailable, !isSyncing else { return }
        errorMessage = nil
        do {
            try await reader.requestAccess()
            settings.update {
                $0.healthConnected = true
                $0.healthAskedForSleep = true
            }
        } catch {
            errorMessage = Self.text(for: error)
            return
        }
        await sync(full: true)
    }

    // MARK: Through the Shortcuts app

    /// Starts the shortcut. It comes back with a link that `receive` reads.
    func runShortcut() async {
        guard !isSyncing else { return }
        errorMessage = nil
        shortcutNote = nil
        let code = UUID().uuidString
        settings.update { $0.healthShortcutCode = .init(text: code, date: .now) }
        guard let link = HealthInbox.runLink(code: code), await open(link) else {
            errorMessage = "Nie udało się otworzyć aplikacji Skróty. Zainstaluj ją z App Store."
            return
        }
    }

    /// Takes the numbers from the shortcut. A link without the code of the last run is ignored.
    func receive(_ link: URL, now: Date = .now) async {
        guard let (code, text) = HealthInbox.parts(of: link), !readsWorkouts,
              let asked = settings.values.healthShortcutCode, asked.text == code, abs(now.timeIntervalSince(asked.date)) < 900 else { return }
        settings.update { $0.healthShortcutCode = nil }
        let post = HealthPost(text: text, now: now)
        guard !post.isEmpty else {
            errorMessage = post.skipped > 0 ? "FORGE nie zrozumiał danych ze skrótu. Napisz, jaką masz wersję iOS." : "Skrót nic nie przyniósł. Sprawdź zgody: aplikacja Zdrowie, Twoje zdjęcie, Aplikacje, Skróty."
            return
        }
        do { try inbox.add(post, now: now) } catch {
            errorMessage = "Nie udało się zapisać danych ze skrótu. \(error.localizedDescription)"
            return
        }
        settings.update {
            $0.healthConnected = true
            $0.healthFromShortcut = true
            $0.healthAskedForSleep = true
        }
        errorMessage = nil
        await sync(full: true)
        shortcutNote = post.skipped > 0 ? "Pominięte odczyty, których FORGE nie zrozumiał: \(post.skipped)." : nil
    }

    /// Forgets everything that came from Apple Health. The permission itself can only be changed in iOS.
    func disconnect() {
        guard !isSyncing else { return }
        do {
            try context.delete(model: HealthWorkout.self)
            try context.delete(model: HealthMetric.self)
            for row in try context.fetch(FetchDescriptor<BodyMeasurement>(predicate: #Predicate { $0.healthUUID != nil })) { context.delete(row) }
            try context.save()
            try inbox.clear()
        } catch {
            errorMessage = Self.text(for: error)
            return
        }
        shortcutNote = nil
        settings.update {
            $0.healthConnected = false
            $0.healthFromShortcut = false
            $0.healthShortcutCode = nil
            $0.healthLastSync = nil
            $0.healthAnchor = nil
            $0.decisions.removeAll(where: \.dependsOnAppleHealth)
        }
        errorMessage = nil
        live = nil
        ambiguous = []
        workouts.rebuildHistory()
    }

    // MARK: The running workout

    /// Reads what the watch has passed on so far. Nothing is stored: the finished workout arrives with the next sync.
    func refreshLive(since start: Date) async {
        guard readsWorkouts, isAvailable else { return }
        do {
            let new = try await reader.live(since: start)
            guard isConnected, !Task.isCancelled else { return }
            live = new
            liveError = nil
        } catch {
            guard !Task.isCancelled else { return }
            liveError = Self.text(for: error)
        }
    }
    func forgetLive() {
        live = nil
        liveError = nil
    }
    func liveStatus(now: Date) -> AppleWorkoutStatus {
        guard readsWorkouts, isAvailable else { return .notConnected }
        if let liveError { return .failed(liveError) }
        return live?.status(now: now) ?? .syncing
    }

    /// Where a finished FORGE workout stands. A recording can reach the iPhone minutes after its end.
    func linkStatus(isLinked: Bool) -> AppleWorkoutStatus {
        guard readsWorkouts, isAvailable else { return .notConnected }
        return isLinked ? .linked : isSyncing ? .syncing : errorMessage.map { .failed($0) } ?? .notDetected
    }

    // MARK: Decisions by hand

    func link(_ recording: HealthWorkout, to workout: Workout) { choose(.session(workout.id), for: recording) }
    func separate(_ recording: HealthWorkout) { choose(.separate, for: recording) }
    /// Back to the automatic rules.
    func forgetChoice(for recording: HealthWorkout) { choose(nil, for: recording) }
    func choice(for recording: HealthWorkout) -> HealthMatcher.Choice? { settings.values.healthChoices[recording.healthUUID] }
    private func choose(_ choice: HealthMatcher.Choice?, for recording: HealthWorkout) {
        let id = recording.healthUUID
        settings.update { $0.healthChoices[id] = choice }
        reconcile()
    }

    /// Reads what is new. A full run reads the last year again, which also picks up permissions granted later.
    func sync(full: Bool = false) async {
        guard isConnected, isAvailable, !isSyncing else { return }
        // Between two runs of the shortcut there is nothing new.
        if usesShortcut, !full { return }
        isSyncing = true
        defer { isSyncing = false }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let year = calendar.date(byAdding: .year, value: -1, to: today) ?? today
        let twoWeeks = calendar.date(byAdding: .day, value: -14, to: today) ?? today
        let recent = full ? year : lastSync.map { max(year, min(twoWeeks, calendar.startOfDay(for: $0))) } ?? year
        var isStoring = false
        do {
            // An anchor taken while access was refused would hide older workouts, so it only counts once something was imported.
            let hasWorkouts = try context.fetchCount(FetchDescriptor<HealthWorkout>()) > 0
            // Workouts imported before 0.6.0 have no resting calories, so they are read once more.
            let anchor = full || !hasWorkouts || !settings.values.healthHasBasal ? nil : settings.values.healthAnchor
            let changes = try await reader.workouts(from: year, anchor: anchor)
            var days: [HealthMetricKind: [Sample]] = [:]
            for kind in HealthMetricKind.allCases { days[kind] = try await reader.daily(kind, from: recent) }
            var body: [MeasurementKind: [HealthBodyData]] = [:]
            for kind in [MeasurementKind.weight, .bodyFat, .waist] { body[kind] = try await reader.body(kind, from: recent) }
            // Disconnected while reading.
            guard isConnected else { return }
            // What the user typed meanwhile must survive a rollback.
            try context.save()
            isStoring = true

            try store(changes, isComplete: anchor == nil, from: year)
            for (kind, samples) in days { try store(samples, kind: kind, from: recent) }
            var weightChanged = false
            for (kind, values) in body {
                let changed = try store(values, kind: kind, from: recent)
                if kind == .weight { weightChanged = changed }
            }
            try context.save()
            settings.update {
                $0.healthAnchor = changes.anchor
                $0.healthLastSync = .now
                $0.healthHasBasal = true
            }
            errorMessage = nil
            if weightChanged { workouts.rebuildHistory() }
            reconcile()
        } catch {
            if isStoring { context.rollback() }
            errorMessage = Self.text(for: error)
        }
    }

    /// Links imported workouts to FORGE workouts and hides repeats. Always starts from scratch, so deleting a workout undoes its link.
    func reconcile() {
        do {
            let imported = try context.fetch(FetchDescriptor<HealthWorkout>())
            guard !imported.isEmpty else {
                ambiguous = []
                return
            }
            let sessions = try context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.endedAt != nil }))
            let result = HealthMatcher.match(
                sessions: sessions.map { .init(id: $0.id, start: $0.startedAt, end: $0.endedAt ?? $0.startedAt) },
                imported: imported.map { .init(id: $0.healthUUID, activity: $0.activity, start: $0.startedAt, end: $0.endedAt, isFromWatch: $0.isFromWatch) },
                choices: settings.values.healthChoices)
            let owners = Dictionary(result.links.flatMap { link in link.value.map { ($0, link.key) } }, uniquingKeysWith: { a, _ in a })
            if ambiguous != result.ambiguous { ambiguous = result.ambiguous }
            for row in imported {
                if row.sessionID != owners[row.healthUUID] { row.sessionID = owners[row.healthUUID] }
                let isDuplicate = result.duplicates.contains(row.healthUUID)
                if row.isDuplicate != isDuplicate { row.isDuplicate = isDuplicate }
            }
            try context.save()
        } catch { errorMessage = Self.text(for: error) }
    }

    /// Heart rate during a workout, read on demand and not stored. Empty without data.
    func heartRate(from start: Date, to end: Date) async throws -> [Sample] {
        guard isConnected, isAvailable, end > start else { return [] }
        do { return try await reader.heartRate(from: start, to: end) } catch { throw HealthProblem(text: Self.text(for: error)) }
    }

    /// Hours slept in the night before `day`. Nil without data. Read on demand and not stored.
    func sleepHours(before day: Date) async throws -> Double? {
        guard isConnected, isAvailable else { return nil }
        let night = Coach.night(before: day)
        do {
            let periods = try await reader.sleep(from: night.start, to: night.end)
            return periods.isEmpty ? nil : Coach.hours(periods)
        } catch { throw HealthProblem(text: Self.text(for: error)) }
    }

    /// Hours of each night of the last `days` days that has data, dated by the morning. Not stored.
    func sleepNights(days: Int, now: Date = .now) async throws -> [Sample] {
        guard isConnected, isAvailable, let first = Calendar.current.date(byAdding: .day, value: -days, to: now) else { return [] }
        do { return Coach.nights(try await reader.sleep(from: Coach.night(before: first).start, to: now), days: days, now: now) } catch { throw HealthProblem(text: Self.text(for: error)) }
    }

    // MARK: Storing

    private func store(_ changes: HealthWorkoutChanges, isComplete: Bool, from start: Date) throws {
        var rows = Dictionary(try context.fetch(FetchDescriptor<HealthWorkout>()).map { ($0.healthUUID, $0) }, uniquingKeysWith: { a, _ in a })
        for item in changes.workouts {
            let row = rows[item.id] ?? HealthWorkout(healthUUID: item.id)
            if rows[item.id] == nil {
                context.insert(row)
                rows[item.id] = row
            }
            row.activityRaw = item.activity.rawValue
            row.sourceName = item.sourceName
            row.isFromWatch = item.isFromWatch
            row.startedAt = item.start
            row.endedAt = item.end
            row.activeKcal = item.activeKcal
            row.basalKcal = item.basalKcal
            row.distanceMeters = item.distanceMeters
            row.averageHeartRate = item.averageHeartRate
            row.maxHeartRate = item.maxHeartRate
        }
        var gone = Set(changes.deleted)
        if isComplete, !changes.workouts.isEmpty {
            let present = Set(changes.workouts.map(\.id))
            // With reading refused, iOS still returns what FORGE itself recorded on the watch. That says nothing about workouts of other apps.
            let sources = Set(changes.workouts.map(\.sourceName))
            gone.formUnion(rows.values.filter { $0.startedAt >= start && sources.contains($0.sourceName) && !present.contains($0.healthUUID) }.map(\.healthUUID))
        }
        for id in gone { if let row = rows[id] { context.delete(row) } }
    }

    private func store(_ samples: [Sample], kind: HealthMetricKind, from start: Date) throws {
        guard !samples.isEmpty else { return }
        let raw = kind.rawValue
        let calendar = Calendar.current
        var old: [Date: HealthMetric] = [:]
        for row in try context.fetch(FetchDescriptor<HealthMetric>(predicate: #Predicate { $0.typeRaw == raw && $0.startDate >= start })) {
            let day = calendar.startOfDay(for: row.startDate)
            if old[day] == nil { old[day] = row } else { context.delete(row) }
        }
        for sample in samples {
            let day = calendar.startOfDay(for: sample.date)
            if let row = old.removeValue(forKey: day) {
                if row.value != sample.value { row.value = sample.value }
            } else {
                context.insert(HealthMetric(type: raw, value: sample.value, unit: kind.unit, start: day, end: calendar.date(byAdding: .day, value: 1, to: day) ?? day))
            }
        }
        for row in old.values { context.delete(row) }
    }

    /// Keeps the latest value of each day. A value typed in by hand always wins over Apple Health.
    private func store(_ values: [HealthBodyData], kind: MeasurementKind, from start: Date) throws -> Bool {
        let valid = values.filter { kind.validRange.contains($0.value) }
        guard !valid.isEmpty else { return false }
        let raw = kind.rawValue
        let calendar = Calendar.current
        let rows = try context.fetch(FetchDescriptor<BodyMeasurement>(predicate: #Predicate { $0.kindRaw == raw && $0.date >= start }))
        let manual = Set(rows.filter { $0.healthUUID == nil }.map { calendar.startOfDay(for: $0.date) })
        var latest: [Date: HealthBodyData] = [:]
        for value in valid.sorted(by: { $0.date < $1.date }) { latest[calendar.startOfDay(for: value.date)] = value }
        latest = latest.filter { !manual.contains($0.key) }
        var changed = false
        for row in rows where row.healthUUID != nil {
            let day = calendar.startOfDay(for: row.date)
            if let value = latest[day], value.id == row.healthUUID {
                latest[day] = nil
            } else {
                context.delete(row)
                changed = true
            }
        }
        for value in latest.values {
            let row = BodyMeasurement(kind: kind, value: value.value, date: value.date)
            context.insert(row)
            row.healthUUID = value.id
            row.sourceRaw = WorkoutSource.appleHealth.rawValue
            changed = true
        }
        return changed
    }

    private static func text(for error: any Error) -> String {
        // A free Apple account may sign FORGE without HealthKit. iOS reports that like a refusal, but asking again can't help.
        if (error as NSError).domain == HKErrorDomain, error.localizedDescription.localizedCaseInsensitiveContains("entitlement") {
            return "Podpis tej instalacji nie obejmuje Apple Zdrowia, więc iPhone nie pozwala go połączyć. Reszta FORGE działa normalnie."
        }
        let detail = error as NSError
        // The code tells apart causes that iOS describes with the same sentence.
        let code = " (\(detail.domain) \(detail.code))"
        return base(for: error) + code
    }
    private static func base(for error: any Error) -> String {
        switch (error as? HKError)?.code {
        case .errorHealthDataUnavailable: "Apple Zdrowie nie jest dostępne na tym urządzeniu."
        case .errorHealthDataRestricted: "Dostęp do Apple Zdrowia jest zablokowany w ustawieniach tego iPhone'a."
        case .errorDatabaseInaccessible: "Apple Zdrowie jest zablokowane. Odblokuj iPhone'a i spróbuj ponownie."
        case .errorAuthorizationNotDetermined, .errorAuthorizationDenied: "FORGE nie ma zgody na odczyt. Połącz Apple Zdrowie jeszcze raz."
        default: "Nie udało się odczytać Apple Zdrowia. \(error.localizedDescription)"
        }
    }
}
