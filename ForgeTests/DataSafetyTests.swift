import Foundation
import LocalAuthentication
import SwiftData
import SwiftUI
import Synchronization
import Testing
import UserNotifications
import ForgeCore
@testable import Forge

/// The requests are not Sendable, so a lock guards them by hand.
private final class RecordingQueue: ReminderQueue, @unchecked Sendable {
    private let lock = NSLock()
    private var list: [UNNotificationRequest] = []
    var requests: [UNNotificationRequest] { lock.withLock { list } }
    func pending() async -> [String] { lock.withLock { list.map(\.identifier) } }
    func remove(_ ids: [String]) async { lock.withLock { list.removeAll { ids.contains($0.identifier) } } }
    func add(_ request: UNNotificationRequest) async throws {
        await Task.yield()
        lock.withLock { list.append(request) }
    }
}

/// Answers in place of Face ID.
private final class FakeOwner: OwnerChecking {
    private let state: Mutex<(method: LockMethod, answers: [OwnerAnswer], asked: Int)>
    init(_ answers: [OwnerAnswer], method: LockMethod = .faceID) { state = Mutex((method, answers, 0)) }
    var asked: Int { state.withLock { $0.asked } }
    func set(_ method: LockMethod) { state.withLock { $0.method = method } }
    func method() -> LockMethod { state.withLock { $0.method } }
    func check(reason: String) async -> OwnerAnswer {
        state.withLock { s in
            s.asked += 1
            return s.answers.isEmpty ? .confirmed : s.answers.removeFirst()
        }
    }
}

/// Version 0.6.1: copies, the lock, undoing, the end of a workout and steps of the weight.
@MainActor
@Suite(.serialized)
final class DataSafetyTests {
    private var kept: [AppServices] = []
    private func freshSettings() throws -> AppSettings { AppSettings(defaults: try #require(UserDefaults(suiteName: "forge.safety.\(UUID().uuidString)"))) }
    private func services(url: URL? = nil) throws -> AppServices {
        let s = try AppServices(container: Database.container(inMemory: url == nil, url: url), settings: freshSettings(), health: FakeHealth())
        kept.append(s)
        return s
    }
    private func exercise(_ slug: String, _ s: AppServices) throws -> Exercise {
        try #require(try s.container.mainContext.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.slug == slug })).first)
    }
    private func count<T: PersistentModel>(_ type: T.Type, _ s: AppServices) throws -> Int { try s.container.mainContext.fetchCount(FetchDescriptor<T>()) }
    /// Version 0.7.0: settings from before the light effects have them on, and the choice is kept.
    @Test func lightEffectsStartOnAndStayOff() throws {
        let defaults = try #require(UserDefaults(suiteName: "forge.light.\(UUID().uuidString)"))
        defaults.set(Data(#"{"defaultRest":120}"#.utf8), forKey: "forge.settings")
        let settings = AppSettings(defaults: defaults)
        #expect(settings.values.lightEffects)
        #expect(settings.values.defaultRest == 120)
        settings.update { $0.lightEffects = false }
        #expect(!AppSettings(defaults: defaults).values.lightEffects)
    }

    /// A running workout with these sets, nothing ticked.
    private func running(_ sets: [(Double, Int)], _ s: AppServices, slug: String = "leg-press", variant: String = "") throws -> WorkoutExercise {
        let workout = s.workouts.start(name: "Test", exercises: [try exercise(slug, s)])
        let item = try #require(workout.orderedItems.first)
        s.workouts.setVariant(variant, for: item)
        while item.orderedSets.count > sets.count { s.workouts.delete(item.orderedSets[0]) }
        while item.orderedSets.count < sets.count { s.workouts.addSet(to: item) }
        for (set, value) in zip(item.orderedSets, sets) { (set.weightKg, set.reps) = value }
        return item
    }

    // MARK: Copies

    @Test func aFreshDatabaseOnDiskGetsEverythingBack() throws {
        // Written by 0.5.0, updated to the current database, and then copied.
        let old = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).store"), new = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).store")
        try FileManager.default.copyItem(at: fixtures.appending(path: "v050.store"), to: old)
        let source = try services(url: old)
        source.settings.update { $0.weightSteps = [WeightSteps.key("leg-press", "A"): 10] }
        let photos = try source.container.mainContext.fetch(FetchDescriptor<ProgressPhoto>()).compactMap(\.imageData)
        let file = try backupFile(source.container.mainContext, settings: source.settings.backupData())
        do {
            let target = try services(url: new)
            let opened = try BackupService.open(file, password: testPassword)
            for _ in 0..<2 {
                try BackupService(context: target.container.mainContext).restore(opened, replacingProfile: true)
                target.settings.restore(try #require(opened.content.settings))
            }
            #expect(target.settings.values.weightSteps == source.settings.values.weightSteps)
        }
        // Opened again from the disk, as after a restart.
        let again = try services(url: new)
        let before = source.workouts.sessions, after = again.workouts.sessions
        #expect(after.count == 2 && after.map(\.id) == before.map(\.id) && after.map(\.date) == before.map(\.date) && after.map(\.exercises) == before.map(\.exercises))
        // The body weight of a day isn't part of a workout. One that came from Apple Health stays out of copies on purpose
        // and returns with the next connection. Until then the nearest weight entered by hand stands in.
        #expect(before.map(\.bodyweightKg) == [80.3, 85] && after.map(\.bodyweightKg) == [80.3, 80.4])
        #expect(try again.container.mainContext.fetch(FetchDescriptor<ProgressPhoto>()).compactMap(\.imageData) == photos && !photos.isEmpty)
        #expect(try count(Workout.self, again) == count(Workout.self, source) && count(WorkoutSet.self, again) == count(WorkoutSet.self, source))
        #expect(try count(Meal.self, again) == count(Meal.self, source) && count(FoodEntry.self, again) == count(FoodEntry.self, source))
    }

    @Test func theSavedFileIsCompared() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let prepared = folder.appending(path: "a"), saved = folder.appending(path: "b")
        let data = Data((0..<3_000_000).map { UInt8(truncatingIfNeeded: $0) })
        try data.write(to: prepared)
        try data.write(to: saved)
        #expect(BackupService.isSame(saved, as: prepared) == true)
        try data.dropLast().write(to: saved)
        #expect(BackupService.isSame(saved, as: prepared) == false)
        #expect(BackupService.isSame(folder.appending(path: "missing"), as: prepared) == nil)
    }

    @Test func oneReminderAtATime() async throws {
        let queue = RecordingQueue(), service = NotificationService(queue: queue)
        let now = Date.now, dates = [5, 10, 15].map { now.addingTimeInterval(-86_400 * Double($0)) }
        var values = AppSettings.Values()
        #expect(values.remindsOfBackup && values.backupFrequency == .weekly)
        values.lastBackup = now.addingTimeInterval(-86_400)
        for _ in 0..<3 { await service.syncBackup(workouts: dates, settings: values, now: now) }
        #expect(queue.requests.map(\.identifier) == [NotificationService.backupID])
        let trigger = try #require(queue.requests[0].trigger as? UNCalendarNotificationTrigger)
        #expect(!trigger.repeats && trigger.dateComponents.hour == 18)
        // Switched off while the older plan is still being written.
        var off = values
        off.remindsOfBackup = false
        let on = values, switchedOff = off
        let first = Task { await service.syncBackup(workouts: dates, settings: on, now: now) }
        let second = Task { await service.syncBackup(workouts: dates, settings: switchedOff, now: now) }
        await first.value
        await second.value
        await service.syncBackup(workouts: dates, settings: off, now: now)
        #expect(queue.requests.isEmpty)
        await service.syncBackup(workouts: [], settings: values, now: now)
        #expect(queue.requests.isEmpty)
    }

    @Test func settingsOfThisPhoneStayHere() throws {
        let a = try freshSettings(), b = try freshSettings()
        a.update { ($0.locksApp, $0.lockDelay, $0.lastBackup, $0.lastBackupCheck, $0.backupFrequency, $0.weightSteps) = (true, 300, .now, .verified, .monthly, ["x|A": 5, "y|": 2]) }
        b.update { ($0.coversApp, $0.weightSteps) = (false, ["x|A": 10, "z|": 1]) }
        b.restore(try #require(a.backupData()))
        #expect(!b.values.locksApp && b.values.lockDelay == 0 && b.values.lastBackup == nil && b.values.lastBackupCheck == nil && !b.values.coversApp)
        #expect(b.values.backupFrequency == .monthly && b.values.weightSteps == ["x|A": 10, "y|": 2, "z|": 1])
    }

    // MARK: Lock

    private func makeLock(_ owner: FakeOwner, isOn: Bool = true, delay: Int = 0, covers: Bool = true, clock: @escaping @MainActor () -> ContinuousClock.Instant = { .now }) throws -> (AppLock, AppSettings) {
        let settings = try freshSettings()
        settings.update { ($0.locksApp, $0.lockDelay, $0.coversApp) = (isOn, delay, covers) }
        return (AppLock(settings: settings, owner: owner, now: clock), settings)
    }

    @Test func theLockAsksAfterTheChosenTime() async throws {
        var time = ContinuousClock.now
        let owner = FakeOwner([]), (lock, _) = try makeLock(owner, delay: 60, clock: { time })
        #expect(lock.isLocked && lock.isCovering, "Always locked after a launch")
        await lock.unlock()
        #expect(!lock.isLocked && !lock.isCovering)
        func leave(for seconds: Double) {
            lock.phaseChanged(to: .inactive)
            #expect(lock.isCovering)
            lock.phaseChanged(to: .background)
            time = time.advanced(by: .seconds(seconds))
            lock.phaseChanged(to: .inactive)
            lock.phaseChanged(to: .active)
        }
        leave(for: 59)
        #expect(!lock.isLocked && !lock.isCovering)
        leave(for: 60)
        #expect(lock.isLocked)
        // Pulling down the notification centre isn't leaving.
        await lock.unlock()
        lock.phaseChanged(to: .inactive)
        time = time.advanced(by: .seconds(9999))
        lock.phaseChanged(to: .active)
        #expect(!lock.isLocked)
    }

    @Test func aRefusalStaysLockedAndDoesNotAskForever() async throws {
        let owner = FakeOwner([.failed("Nie rozpoznano"), .cancelled]), (lock, _) = try makeLock(owner)
        await lock.unlock()
        #expect(lock.isLocked && lock.problem == "Nie rozpoznano" && owner.asked == 1)
        // The system's question itself made the app inactive for a moment.
        lock.phaseChanged(to: .inactive)
        lock.phaseChanged(to: .active)
        await Task.yield()
        #expect(owner.asked == 1)
        await lock.unlock()
        #expect(lock.isLocked && lock.problem == nil && owner.asked == 2)
        await lock.unlock()
        #expect(!lock.isLocked && owner.asked == 3)
    }

    @Test func switchingNeedsTheOwner() async throws {
        let owner = FakeOwner([.cancelled, .confirmed, .failed("x"), .confirmed]), (lock, settings) = try makeLock(owner, isOn: false)
        await lock.setEnabled(true)
        #expect(!settings.values.locksApp)
        await lock.setEnabled(true)
        #expect(settings.values.locksApp && !lock.isLocked)
        await lock.setEnabled(false)
        #expect(settings.values.locksApp && lock.problem == "x")
        await lock.setEnabled(false)
        #expect(!settings.values.locksApp)
        // Without a passcode there is nothing to check with.
        owner.set(.none)
        await lock.setEnabled(true)
        #expect(!settings.values.locksApp && lock.problem?.contains("kod") == true)
    }

    @Test func aRemovedPasscodeDoesNotLockTheOwnerOut() async throws {
        let owner = FakeOwner([], method: .none), (lock, settings) = try makeLock(owner)
        await lock.unlock()
        #expect(!lock.isLocked && !settings.values.locksApp && owner.asked == 0)
    }

    @Test func answersOfTheSystem() {
        #expect(SystemOwnerCheck.answer(to: LAError(.userCancel)) == .cancelled && SystemOwnerCheck.answer(to: LAError(.systemCancel)) == .cancelled)
        #expect(SystemOwnerCheck.answer(to: LAError(.passcodeNotSet)) == .unavailable)
        for code in [LAError.authenticationFailed, .biometryLockout, .invalidContext] {
            if case .failed(let text) = SystemOwnerCheck.answer(to: LAError(code)) { #expect(!text.isEmpty) } else { Issue.record("\(code)") }
        }
    }

    @Test func theCoverWorksWithoutTheLock() throws {
        let (on, _) = try makeLock(FakeOwner([]), isOn: false), (off, _) = try makeLock(FakeOwner([]), isOn: false, covers: false)
        for lock in [on, off] { lock.phaseChanged(to: .inactive) }
        #expect(on.isCovering && !off.isCovering)
        on.phaseChanged(to: .active)
        #expect(!on.isCovering && !on.isLocked)
    }

    /// The lock hides the screen and nothing else.
    @Test func theWorkoutGoesOnBehindTheLock() throws {
        let s = try services()
        let item = try running([(100, 10), (100, 0)], s)
        s.workouts.toggle(item.orderedSets[0])
        let rest = s.workouts.rest
        s.settings.update { $0.locksApp = true }
        s.lock.phaseChanged(to: .background)
        #expect(rest != nil && s.workouts.rest == rest && s.workouts.active != nil)
    }

    // MARK: Undo

    @Test func aDeletedSetComesBackUnchanged() throws {
        let s = try services(), item = try running([(20, 12), (100, 10), (100, 8)], s)
        for set in item.orderedSets { s.workouts.toggle(set) }
        let middle = item.orderedSets[1]
        (middle.rpe, middle.isWarmup, middle.restedSeconds) = (8.5, true, 77)
        s.workouts.save()
        let id = middle.id, time = middle.completedAt, before = item.record
        s.workouts.deleteWithUndo(middle)
        #expect(item.orderedSets.count == 2 && s.workouts.deletedSet?.id == id)
        #expect(s.workouts.undoDelete() && !s.workouts.undoDelete(), "Only once")
        #expect(item.record == before && item.orderedSets.map(\.order) == [0, 1, 2] && item.orderedSets[1].id == id && item.orderedSets[1].completedAt == time)
        #expect(try count(WorkoutSet.self, s) == 3)
    }

    @Test func undoingInHistoryRestoresStatistics() throws {
        let s = try services(), item = try running([(100, 10), (120, 10)], s)
        for set in item.orderedSets { s.workouts.toggle(set) }
        let workout = try #require(s.workouts.finish()), before = s.workouts.sessions
        s.workouts.deleteWithUndo(item.orderedSets[1])
        #expect(s.workouts.undoDelete())
        s.workouts.commitEdits(workout)
        #expect(s.workouts.sessions == before && StrengthAnalytics.totals(s.workouts.sessions[0]).volumeKg == 2200)
        // Saved without undoing: the numbers follow, and nothing can come back later.
        s.workouts.deleteWithUndo(item.orderedSets[1])
        s.workouts.commitEdits(workout)
        #expect(StrengthAnalytics.totals(s.workouts.sessions[0]).volumeKg == 1000 && s.workouts.deletedSet == nil && !s.workouts.undoDelete())
    }

    @Test func undoNeedsItsExercise() throws {
        let s = try services(), item = try running([(100, 10), (100, 10)], s)
        s.workouts.deleteWithUndo(item.orderedSets[0])
        s.workouts.remove(item)
        #expect(s.workouts.deletedSet == nil && !s.workouts.undoDelete())
        #expect(try count(WorkoutSet.self, s) == 0)
        s.workouts.discardActive()
        #expect(s.workouts.deletedSet == nil)
    }

    @Test func aDeletedFoodEntryComesBackWithItsMeal() throws {
        let s = try services(), context = s.container.mainContext, store = NutritionStore(context: context)
        let skyr = FoodProduct(name: "Skyr", per100: Macros(kcal: 64, protein: 12))
        skyr.unknown = [.fiber]
        context.insert(skyr)
        let meal = store.meal(named: "Obiad", order: 2, on: .now), mealID = meal.id
        store.log(skyr, amount: 200, in: meal)
        let entry = try #require(meal.orderedEntries.first), id = entry.id, time = entry.loggedAt
        let deleted = try #require(store.delete(entry))
        #expect(store.meals(on: .now).isEmpty)
        #expect(store.restore(deleted) && !store.restore(deleted), "Only once")
        let back = try #require(store.meals(on: .now).first), food = try #require(back.orderedEntries.first)
        #expect(back.id == mealID && back.order == 2 && back.orderedEntries.count == 1 && back.total.kcal == 128)
        #expect(food.id == id && food.loggedAt == time && food.amount == 200 && food.unknown == [.fiber] && food.product?.id == skyr.id && skyr.useCount == 1)
    }

    @Test func undoneFoodJoinsAMealMadeMeanwhile() throws {
        let s = try services(), store = NutritionStore(context: s.container.mainContext)
        store.logQuick(name: "Kawa", macros: Macros(kcal: 40), in: store.meal(named: "Śniadanie", order: 0, on: .now))
        let entry = try #require(store.meals(on: .now)[0].orderedEntries.first)
        let deleted = try #require(store.delete(entry))
        store.logQuick(name: "Chleb", macros: Macros(kcal: 200), in: store.meal(named: "Śniadanie", order: 0, on: .now))
        #expect(store.restore(deleted))
        #expect(store.meals(on: .now).count == 1 && store.meals(on: .now)[0].total.kcal == 240)
    }

    // MARK: End of a workout

    @Test func untickedSetsAreKeptWhenAsked() throws {
        let s = try services(), item = try running([(100, 10), (100, 9), (100, 0)], s)
        s.workouts.toggle(item.orderedSets[0])
        let workout = try #require(s.workouts.active)
        #expect(WorkoutStore.unticked(workout).map(\.reps) == [9], "An empty set is not a result")
        #expect(s.workouts.finish(keepingUnticked: true) != nil)
        #expect(s.workouts.sessions[0].exercises[0].sets.map(\.reps) == [10, 9] && s.workouts.active == nil)
    }

    @Test func aWorkoutWithoutAnyTickCanBeKept() throws {
        let s = try services()
        _ = try running([(100, 10), (100, 9)], s)
        #expect(s.workouts.finish() == nil && s.workouts.active != nil, "Nothing may vanish on its own")
        #expect(s.workouts.finish(keepingUnticked: true) != nil && s.workouts.sessions[0].exercises[0].sets.count == 2)
    }

    @Test func untickedSetsGoOnlyOnRequest() throws {
        let s = try services(), item = try running([(100, 10), (100, 9)], s)
        s.workouts.toggle(item.orderedSets[0])
        #expect(s.workouts.finish() != nil && s.workouts.sessions[0].exercises[0].sets.map(\.reps) == [10])
    }

    // MARK: Steps

    @Test func theStepBelongsToOneMachine() throws {
        let s = try services()
        for machine in ["A", "B"] {
            let item = try running([(100, 12), (100, 12)], s, variant: machine)
            for set in item.orderedSets { s.workouts.toggle(set) }
            s.workouts.finish()
        }
        let before = s.workouts.sessions
        let item = try running([(100, 0)], s, variant: "A")
        #expect(s.workouts.weightStep(for: item) == nil && s.workouts.nextStep(for: "leg-press", variant: "A")?.weightKg == 105)
        s.workouts.setWeightStep(10, for: item)
        #expect(s.workouts.nextStep(for: "leg-press", variant: "A")?.weightKg == 110 && s.workouts.nextStep(for: "leg-press", variant: "B")?.weightKg == 105)
        #expect(try s.agent.makeSnapshot().weightSteps == ["leg-press|A": 10])
        s.workouts.setWeightStep(2.5, for: item)
        #expect(s.workouts.nextStep(for: "leg-press", variant: "A")?.weightKg == 102.5)
        s.workouts.setWeightStep(nil, for: item)
        #expect(s.workouts.weightStep(for: item) == nil && s.settings.values.weightSteps.isEmpty && s.workouts.nextStep(for: "leg-press", variant: "A")?.weightKg == 105)
        #expect(s.workouts.sessions == before, "Suggestions never touch the history")
    }
}
