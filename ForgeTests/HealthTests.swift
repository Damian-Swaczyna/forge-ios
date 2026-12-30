import Foundation
import HealthKit
import SwiftData
import Testing
import ForgeCore
@testable import Forge

/// Stands in for Apple Health. Each test decides what it answers.
final class FakeHealth: HealthReading, @unchecked Sendable {
    var isAvailable = true
    var changes = HealthWorkoutChanges()
    var days: [HealthMetricKind: [Sample]] = [:]
    var bodies: [MeasurementKind: [HealthBodyData]] = [:]
    var sleep: [DateInterval] = []
    var liveData = AppleLiveData()
    var error: (any Error)?
    private(set) var anchors: [Data?] = []

    func requestAccess() async throws { if let error { throw error } }
    func workouts(from start: Date, anchor: Data?) async throws -> HealthWorkoutChanges {
        if let error { throw error }
        anchors.append(anchor)
        return changes
    }
    func daily(_ kind: HealthMetricKind, from start: Date) async throws -> [Sample] { (days[kind] ?? []).filter { $0.date >= start } }
    func body(_ kind: MeasurementKind, from start: Date) async throws -> [HealthBodyData] { bodies[kind] ?? [] }
    func live(since start: Date) async throws -> AppleLiveData {
        if let error { throw error }
        return liveData
    }
    func heartRate(from start: Date, to end: Date) async throws -> [Sample] {
        if let error { throw error }
        return [Sample(date: start, value: 120)]
    }
    func sleep(from start: Date, to end: Date) async throws -> [DateInterval] {
        if let error { throw error }
        return sleep
    }
}

@MainActor
@Suite(.serialized)
struct HealthTests {
    private let fake = FakeHealth()
    private let today = Calendar.current.startOfDay(for: .now)

    private func services(url: URL? = nil) throws -> AppServices {
        try AppServices(container: Database.container(inMemory: url == nil, url: url),
                        settings: AppSettings(defaults: #require(UserDefaults(suiteName: "forge.health.\(UUID().uuidString)"))), health: fake)
    }
    private func day(_ back: Int) -> Date { Calendar.current.date(byAdding: .day, value: -back, to: today)! }
    private func workout(_ id: String, _ activity: HealthActivity, _ start: Date, minutes: Double, watch: Bool = true) -> HealthWorkoutData {
        HealthWorkoutData(id: id, activity: activity, start: start, end: start.addingTimeInterval(minutes * 60), sourceName: watch ? "Zegarek" : "Strava",
                          isFromWatch: watch, activeKcal: 300, averageHeartRate: 121, maxHeartRate: 158)
    }
    /// A finished one-hour FORGE workout.
    private func session(_ s: AppServices, start: Date) throws -> Workout {
        let context = s.container.mainContext
        let exercise = try #require(try context.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.slug == "leg-press" })).first)
        let workout = s.workouts.start(name: "Nogi", exercises: [exercise])
        workout.startedAt = start
        let set = try #require(workout.orderedItems.first?.orderedSets.first)
        (set.weightKg, set.reps) = (100, 10)
        #expect(s.workouts.toggle(set))
        _ = s.workouts.finish()
        workout.endedAt = start.addingTimeInterval(3600)
        s.workouts.rebuildHistory()
        return workout
    }
    private func all<T: PersistentModel>(_ type: T.Type, _ s: AppServices) throws -> [T] { try s.container.mainContext.fetch(FetchDescriptor<T>()) }

    @Test func aFailedSyncKeepsWhatWasTyped() async throws {
        let s = try services()
        await s.health.connect()
        let workout = s.workouts.start(name: "Nogi", exercises: [try #require(try all(Exercise.self, s).first)])
        let set = try #require(workout.orderedItems.first?.orderedSets.first)
        set.reps = 11
        fake.error = CocoaError(.fileReadUnknown)
        await s.health.sync()
        #expect(s.health.errorMessage != nil && set.reps == 11 && s.workouts.active?.id == workout.id)
        // Until there is data again, the next try works as usual.
        fake.error = nil
        await s.health.sync()
        #expect(s.health.errorMessage == nil && set.reps == 11)
    }

    @Test func watchRecordingIsLinkedNotListedTwice() async throws {
        let s = try services()
        let start = day(2).addingTimeInterval(36_000)
        let own = try session(s, start: start)
        fake.changes = HealthWorkoutChanges(workouts: [
            workout("watch", .strength, start.addingTimeInterval(120), minutes: 60),
            workout("run", .running, day(1).addingTimeInterval(25_000), minutes: 30),
            workout("run-copy", .running, day(1).addingTimeInterval(25_010), minutes: 30, watch: false),
        ])
        await s.health.connect()
        await s.health.sync(full: true)

        let rows = try all(HealthWorkout.self, s)
        #expect(rows.count == 3 && s.health.errorMessage == nil)
        #expect(rows.first { $0.healthUUID == "watch" }?.sessionID == own.id)
        #expect(rows.filter { $0.sessionID == nil && !$0.isDuplicate }.map(\.healthUUID) == ["run"])
        #expect(rows.first { $0.healthUUID == "run" }?.source == .appleWatch)
        // Imported workouts have no sets, so they never enter the strength history.
        #expect(s.workouts.sessions.count == 1)

        s.workouts.delete(own)
        s.health.reconcile()
        #expect(try all(HealthWorkout.self, s).first { $0.healthUUID == "watch" }?.sessionID == nil)
    }

    @Test func anEmptyAnswerDeletesNothingButADeletionDoes() async throws {
        let s = try services()
        fake.changes = HealthWorkoutChanges(workouts: [workout("a", .running, day(3), minutes: 30), workout("b", .running, day(2), minutes: 30)], anchor: Data([1]))
        fake.days = [.steps: [Sample(date: day(1), value: 8000)]]
        await s.health.connect()

        // Access switched off in iOS looks like this.
        fake.changes = HealthWorkoutChanges()
        fake.days = [:]
        await s.health.sync(full: true)
        #expect(try all(HealthWorkout.self, s).count == 2 && all(HealthMetric.self, s).count == 1)

        fake.changes = HealthWorkoutChanges(deleted: ["a"], anchor: Data([2]))
        await s.health.sync()
        #expect(try all(HealthWorkout.self, s).map(\.healthUUID) == ["b"])
        fake.changes = HealthWorkoutChanges(anchor: Data([3]))
        await s.health.sync()
        #expect(fake.anchors.last == Data([2]))
    }

    /// A refusal hides other apps, but not what FORGE recorded itself.
    @Test func anAnswerWithOnlyOwnWorkoutsKeepsTheOthers() async throws {
        let s = try services()
        var own = workout("own", .strength, day(4), minutes: 50)
        own.sourceName = "FORGE"
        let apple = workout("apple", .strength, day(3), minutes: 60), other = workout("apple-2", .running, day(2), minutes: 30)
        fake.changes = HealthWorkoutChanges(workouts: [own, apple, other], anchor: Data([1]))
        await s.health.connect()
        #expect(try all(HealthWorkout.self, s).count == 3)
        fake.changes = HealthWorkoutChanges(workouts: [own], anchor: Data([2]))
        await s.health.sync(full: true)
        #expect(Set(try all(HealthWorkout.self, s).map(\.healthUUID)) == ["own", "apple", "apple-2"])
        // With access, a workout that is gone from Apple Health goes away here too, and a repeated import adds nothing.
        fake.changes = HealthWorkoutChanges(workouts: [own, apple], anchor: Data([3]))
        for _ in 0..<2 { await s.health.sync(full: true) }
        #expect(try all(HealthWorkout.self, s).map(\.healthUUID).sorted() == ["apple", "own"])
    }

    @Test func withoutPermissionEverythingElseWorks() async throws {
        let s = try services()
        fake.error = HKError(.errorAuthorizationDenied)
        await s.health.connect()
        #expect(!s.health.isConnected && s.health.errorMessage?.contains("zgody") == true)
        let own = try session(s, start: day(2).addingTimeInterval(36_000))
        await s.health.sync(full: true)
        #expect(s.workouts.sessions.map(\.id) == [own.id] && s.workouts.nextStep(for: "leg-press") != nil)
        #expect(try s.agent.makeSnapshot().sessions.count == 1 && s.health.linkStatus(isLinked: false) == .notConnected)
        fake.error = nil
        fake.isAvailable = false
        await s.health.connect()
        #expect(!s.health.isConnected && s.workouts.sessions.count == 1)
    }

    /// Imported workouts keep the real dates, and linking never rewrites what was logged in FORGE.
    @Test func realDatesAreReadAndOwnOnesAreLeftAlone() async throws {
        let s = try services()
        let start = day(5).addingTimeInterval(61_200), own = try session(s, start: start)
        let before = s.workouts.sessions
        let recording = workout("watch", .strength, start.addingTimeInterval(-300), minutes: 70), older = workout("older", .strength, day(40).addingTimeInterval(61_200), minutes: 55)
        fake.changes = HealthWorkoutChanges(workouts: [recording, older])
        await s.health.connect()
        let rows = try all(HealthWorkout.self, s)
        #expect(rows.first { $0.healthUUID == "older" }.map { $0.startedAt == older.start && $0.endedAt == older.end && $0.sessionID == nil } == true)
        #expect(rows.first { $0.healthUUID == "watch" }?.sessionID == own.id)
        #expect(s.workouts.sessions == before && own.startedAt == start && own.endedAt == start.addingTimeInterval(3600))
    }

    @Test func dailyTotalsAreUpdatedNotRepeated() async throws {
        let s = try services()
        fake.days = [.steps: [Sample(date: day(1), value: 8000), Sample(date: today, value: 1000)]]
        await s.health.connect()
        fake.days = [.steps: [Sample(date: day(1), value: 8000), Sample(date: today, value: 4500)]]
        await s.health.sync()
        #expect(try all(HealthMetric.self, s).sorted { $0.startDate < $1.startDate }.map(\.value) == [8000, 4500])
    }

    @Test func manualWeightWinsOverAppleHealth() async throws {
        let s = try services()
        let context = s.container.mainContext
        context.insert(BodyMeasurement(kind: .weight, value: 80, date: day(1).addingTimeInterval(30_000)))
        fake.bodies = [.weight: [
            HealthBodyData(id: "same-day", value: 82, date: day(1).addingTimeInterval(20_000)),
            HealthBodyData(id: "morning", value: 81, date: day(4).addingTimeInterval(20_000)),
            HealthBodyData(id: "evening", value: 81.5, date: day(4).addingTimeInterval(70_000)),
            HealthBodyData(id: "mistake", value: 8, date: day(5)),
        ]]
        await s.health.connect()
        await s.health.sync(full: true)
        #expect(try all(BodyMeasurement.self, s).map(\.value).sorted() == [80, 81.5])

        // The backup holds only what the user typed in.
        #expect(try BackupService(context: context).export().measurements.map(\.value) == [80])
        s.health.disconnect()
        #expect(try all(BodyMeasurement.self, s).map(\.value) == [80] && !s.health.isConnected)
    }

    @Test func sleepIsReadForTheNightBefore() async throws {
        let s = try services()
        fake.sleep = [DateInterval(start: today.addingTimeInterval(-3600), duration: 6 * 3600), DateInterval(start: today, duration: 3600)]
        #expect(try await s.health.sleepHours(before: .now) == nil, "Not connected")
        await s.health.connect()
        #expect(try await s.health.sleepHours(before: .now) == 6)
        fake.sleep = []
        #expect(try await s.health.sleepHours(before: .now) == nil)
    }

    /// Apple's recording was stopped and started again during one FORGE workout.
    @Test func partsOfOneRecordingAreAddedAndCopiesAreNot() async throws {
        let s = try services()
        let start = day(2).addingTimeInterval(36_000)
        let own = try session(s, start: start)
        fake.changes = HealthWorkoutChanges(workouts: [
            workout("part-1", .strength, start, minutes: 25),
            workout("part-2", .strength, start.addingTimeInterval(28 * 60), minutes: 30),
            workout("copy", .strength, start.addingTimeInterval(60), minutes: 58, watch: false),
        ])
        await s.health.connect()
        // Read again and again, for example after every start of the app.
        for _ in 0..<3 { await s.health.sync(full: true) }
        let rows = try all(HealthWorkout.self, s)
        #expect(rows.count == 3)
        let linked = rows.filter { $0.sessionID == own.id }, hidden = rows.filter(\.isDuplicate)
        #expect(!linked.isEmpty && linked.count + hidden.count == 3, "Nothing may be listed next to the FORGE workout")
        let time = linked.map(\.duration).reduce(0, +)
        #expect(time <= 3600, "Overlapping recordings must not be added up")
    }

    @Test func theUsersChoiceSurvivesEverySync() async throws {
        let s = try services()
        let start = day(2).addingTimeInterval(36_000)
        let own = try session(s, start: start)
        fake.changes = HealthWorkoutChanges(workouts: [workout("watch", .strength, start, minutes: 60), workout("late", .strength, start.addingTimeInterval(4 * 3600), minutes: 30)])
        await s.health.connect()
        func row(_ id: String) throws -> HealthWorkout { try #require(try all(HealthWorkout.self, s).first { $0.healthUUID == id }) }
        #expect(try row("watch").sessionID == own.id && row("late").sessionID == nil)

        s.health.separate(try row("watch"))
        s.health.link(try row("late"), to: own)
        await s.health.sync(full: true)
        #expect(try row("watch").sessionID == nil && !row("watch").isDuplicate && row("late").sessionID == own.id)

        s.health.forgetChoice(for: try row("watch"))
        s.health.forgetChoice(for: try row("late"))
        #expect(try row("watch").sessionID == own.id && row("late").sessionID == nil)
        #expect(s.settings.values.healthChoices.isEmpty)
    }

    @Test func liveValuesSayWhatIsKnown() async throws {
        let s = try services()
        #expect(s.health.liveStatus(now: .now) == .notConnected)
        await s.health.connect()
        let now = Date.now
        await s.health.refreshLive(since: now.addingTimeInterval(-1200))
        #expect(s.health.liveStatus(now: now) == .notDetected)
        fake.liveData = AppleLiveData(heartRate: (0..<20).map { Sample(date: now.addingTimeInterval(Double($0) * -5), value: 120) }, activeKcal: 90)
        await s.health.refreshLive(since: now.addingTimeInterval(-1200))
        #expect(s.health.liveStatus(now: now) == .detected)
        // Nothing of this is stored.
        #expect(try all(HealthMetric.self, s).isEmpty && all(HealthWorkout.self, s).isEmpty)
        fake.error = URLError(.unknown)
        await s.health.refreshLive(since: now)
        guard case .failed = s.health.liveStatus(now: now) else {
            Issue.record("A failure must not look like missing data")
            return
        }
        await #expect(throws: HealthProblem.self) { try await s.health.heartRate(from: now.addingTimeInterval(-60), to: now) }
        await #expect(throws: HealthProblem.self) { try await s.health.sleepHours(before: now) }
        s.health.disconnect()
        #expect(s.health.live == nil)
    }

    @Test func aFailureIsShownAndKeepsTheData() async throws {
        let s = try services()
        fake.changes = HealthWorkoutChanges(workouts: [workout("a", .running, day(3), minutes: 30)])
        await s.health.connect()
        fake.error = URLError(.unknown)
        await s.health.sync()
        #expect(s.health.errorMessage != nil && !s.health.isSyncing)
        #expect(try all(HealthWorkout.self, s).count == 1)
    }

    @Test func aDatabaseFromStageOneOpens() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "forge.store")
        do {
            let schema = Schema(versionedSchema: ForgeSchemaV1.self)
            let old = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
            old.mainContext.insert(BodyMeasurement(kind: .weight, value: 79))
            try old.mainContext.save()
        }
        let s = try services(url: url)
        #expect(try all(BodyMeasurement.self, s).map(\.value) == [79])
        s.container.mainContext.insert(HealthWorkout(healthUUID: "x"))
        try s.container.mainContext.save()
    }

    @Test func settingsFromStageOneAreKept() throws {
        let name = "forge.health.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        AppSettings(defaults: defaults).update {
            $0.weightUnit = .lb
            $0.didOnboard = true
            $0.cards = [.muscles, .weight]
        }
        let saved = try #require(defaults.data(forKey: "forge.settings"))
        var stored = try #require(try JSONSerialization.jsonObject(with: saved) as? [String: Any])
        stored["healthConnected"] = nil
        defaults.set(try JSONSerialization.data(withJSONObject: stored), forKey: "forge.settings")
        let values = AppSettings(defaults: defaults).values
        #expect(values.weightUnit == .lb && values.didOnboard && values.cards == [.muscles, .activity, .weight] && !values.healthConnected)
    }
}
