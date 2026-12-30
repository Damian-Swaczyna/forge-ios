import Foundation
import SwiftData
import Synchronization
import Testing
import UserNotifications
import ForgeCore
@testable import Forge

private final class FakeQueue: ReminderQueue {
    private let ids = Mutex<[String]>(["forge.rest"])
    func pending() async -> [String] {
        await Task.yield()
        return ids.withLock { $0 }
    }
    func remove(_ gone: [String]) async { ids.withLock { $0.removeAll { gone.contains($0) } } }
    func add(_ request: UNNotificationRequest) async throws {
        let id = request.identifier
        await Task.yield()
        ids.withLock { list in
            list.removeAll { $0 == id }
            list.append(id)
        }
    }
}

/// One test for each defect that the 0.4.2 audit confirmed and that can be tested without a device.
@MainActor
@Suite(.serialized)
final class StabilizationTests {
    private var kept: [AppServices] = []
    private func services(url: URL? = nil, health: any HealthReading = HealthKitReader()) throws -> AppServices {
        let s = try AppServices(container: Database.container(inMemory: url == nil, url: url), settings: AppSettings(defaults: #require(UserDefaults(suiteName: "forge.fix.\(UUID().uuidString)"))), health: health)
        kept.append(s)
        return s
    }
    private func exercise(_ slug: String, _ s: AppServices) throws -> Exercise {
        try #require(try s.container.mainContext.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.slug == slug })).first)
    }
    private func fill(_ item: WorkoutExercise, _ sets: [(Double, Int)], _ s: AppServices) {
        while item.orderedSets.count > sets.count { s.workouts.delete(item.orderedSets[0]) }
        while item.orderedSets.count < sets.count { s.workouts.addSet(to: item) }
        for (set, value) in zip(item.orderedSets, sets) {
            (set.weightKg, set.reps) = value
            s.workouts.toggle(set)
        }
    }

    @Test func measurementsOfOtherDaysAreKept() throws {
        let s = try services(), context = s.container.mainContext, store = MeasurementStore(context: context)
        let imported = BodyMeasurement(kind: .weight, value: 85, date: .now.addingTimeInterval(-5 * 86_400))
        imported.healthUUID = "x"
        context.insert(imported)
        try store.save(80, kind: .weight, date: .now.addingTimeInterval(-3 * 86_400))
        try store.save(90, kind: .waist, date: .now)
        try store.save(79, kind: .weight, date: .now)
        func values(_ kind: String) throws -> [Double] { try context.fetch(FetchDescriptor<BodyMeasurement>(predicate: #Predicate { $0.kindRaw == kind }, sortBy: [SortDescriptor(\.date)])).map(\.value) }
        #expect(try values("weight") == [85, 80, 79])
        // The same day: replaced. The value from Apple Health gives way to the typed one.
        try store.save(78.5, kind: .weight, date: .now)
        try store.save(84, kind: .weight, date: .now.addingTimeInterval(-5 * 86_400))
        #expect(try values("weight") == [84, 80, 78.5])
        #expect(try values("waist") == [90])
    }

    /// Runs without a pause on the main actor, so the changed time zone can't reach other tests.
    @Test func mealsStayOnTheirDay() throws {
        let home = NSTimeZone.default
        defer { NSTimeZone.default = home }
        let s = try services(), store = NutritionStore(context: s.container.mainContext)
        let skyr = FoodProduct(name: "Skyr", per100: Macros(kcal: 64, protein: 12))
        s.container.mainContext.insert(skyr)
        NSTimeZone.default = try #require(TimeZone(identifier: "Europe/Warsaw"))
        let day = try #require(DayKey.date(from: 20261229))
        store.log(skyr, amount: 100, in: store.meal(named: "Obiad", order: 0, on: day))
        for zone in ["America/New_York", "Asia/Tokyo", "Europe/Warsaw"] {
            NSTimeZone.default = try #require(TimeZone(identifier: zone))
            let there = try #require(DayKey.date(from: 20261229))
            #expect(store.meals(on: there).count == 1, "\(zone)")
            #expect(store.meals(on: there).first?.localDay == there)
            #expect(store.meals(on: there.addingTimeInterval(-3600)).isEmpty)
        }
    }

    @Test func unknownIsNotZero() throws {
        let s = try services(), context = s.container.mainContext, store = NutritionStore(context: context)
        let bar = store.save(RemoteProduct(barcode: "5900000000022", name: "Baton", per100: Macros(kcal: 380, carbs: 40, fat: 14), missing: [.protein, .fiber]))
        #expect(bar.unknown == [.protein, .fiber])
        let meal = store.meal(named: "Obiad", order: 0, on: .now)
        store.log(bar, amount: 50, in: meal)
        store.logQuick(name: "Woda", macros: Macros(), in: meal)
        #expect(meal.gaps(.protein) == 1)
        #expect(meal.gaps(.kcal) == 0)
        #expect(meal.total.kcal == 190)
        // An edit of the amount doesn't invent the value.
        store.change(meal.orderedEntries[0], amount: 100)
        #expect(meal.gaps(.protein) == 1)
        #expect(meal.total.kcal == 380)

        // Typed by hand: empty is unknown, 0 is zero, and complete macros give the calories.
        #expect(!EnteredMacros.isEnough(Macros(), unknown: Set(Nutrient.allCases)))
        #expect(EnteredMacros.isEnough(Macros(), unknown: [.fiber]))
        #expect(!EnteredMacros.isEnough(Macros(protein: 10), unknown: [.kcal, .carbs, .fat, .fiber]))
        let (values, gaps) = EnteredMacros.completed(Macros(protein: 10, carbs: 20, fat: 5), unknown: [.kcal, .fiber])
        #expect(values.kcal == 165)
        #expect(gaps == [.fiber])
    }

    @Test func previousResultMatchesTheKind() throws {
        let s = try services()
        let press = try exercise("machine-chest-press", s)
        let workout = s.workouts.start(name: "A", exercises: [press, press])
        workout.startedAt = .now.addingTimeInterval(-86_400)
        fill(workout.orderedItems[0], [(60, 10)], s)
        fill(workout.orderedItems[1], [(50, 12), (45, 12)], s)
        s.workouts.finish()
        #expect(s.workouts.previousPerformance(of: press.slug)?.sets.map(\.weightKg) == [60, 50, 45])
        #expect(s.workouts.previousPerformance(of: press.slug, kind: .assisted) == nil)
        #expect(s.workouts.nextStep(for: press.slug, kind: .assisted) == nil)
        // Logged as assisted from now on: 60 kg of help is not 60 kg on the bar.
        press.kind = .assisted
        let next = s.workouts.start(name: "B", exercises: [press])
        #expect(next.orderedItems[0].orderedSets.allSatisfy { $0.weightKg == 0 })
    }

    @Test func listAndDetailsShareOneRecord() throws {
        let s = try services()
        let workout = s.workouts.start(name: "A", exercises: [try exercise("pull-up", s)])
        fill(workout.orderedItems[0], [(0, 10)], s)
        s.workouts.finish()
        #expect(StrengthAnalytics.totals(s.workouts.record(for: workout)).volumeKg == 0)
        try MeasurementStore(context: s.container.mainContext).save(80, kind: .weight, date: .now)
        s.workouts.rebuildHistory()
        #expect(StrengthAnalytics.totals(s.workouts.record(for: workout)).volumeKg == 800)
    }

    @Test func aFinishedWorkoutCannotBecomeEmpty() throws {
        let s = try services()
        let workout = s.workouts.start(name: "A", exercises: [try exercise("leg-press", s)])
        fill(workout.orderedItems[0], [(100, 10), (100, 8)], s)
        s.workouts.finish()
        for set in workout.orderedItems[0].orderedSets { s.workouts.toggle(set) }
        s.workouts.commitEdits(workout)
        #expect(workout.orderedItems[0].orderedSets.count == 2)
        #expect(s.workouts.errorMessage != nil)
        #expect(s.workouts.sessions[0].exercises[0].workingSets.count == 2)
        // A normal edit still drops what was unticked.
        s.workouts.toggle(workout.orderedItems[0].orderedSets[1])
        s.workouts.commitEdits(workout)
        #expect(workout.orderedItems[0].orderedSets.count == 1)
    }

    @Test func aForgottenWorkoutEndsAtItsLastSet() throws {
        let s = try services()
        let workout = s.workouts.start(name: "A", exercises: [try exercise("leg-press", s)])
        workout.startedAt = .now.addingTimeInterval(-10 * 3600)
        fill(workout.orderedItems[0], [(100, 10)], s)
        workout.orderedItems[0].orderedSets[0].completedAt = .now.addingTimeInterval(-9 * 3600)
        s.workouts.finish()
        #expect(abs(workout.duration - 3600) < 5)
    }

    @Test func restSurvivesARelaunch() throws {
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).store")
        let first = try services(url: url)
        let workout = first.workouts.start(name: "A", exercises: [try exercise("leg-press", first)])
        fill(workout.orderedItems[0], [(100, 10), (100, 10)], first)
        let again = try services(url: url)
        let rest = try #require(again.workouts.rest), before = try #require(first.workouts.rest)
        #expect(abs(rest.endsAt.timeIntervalSince(before.endsAt)) < 1)
        workout.orderedItems[0].orderedSets.forEach { $0.completedAt = .now.addingTimeInterval(-600) }
        first.workouts.save()
        #expect(try services(url: url).workouts.rest == nil)
    }

    @Test func repeatingAndEditingAnOldWorkout() throws {
        let s = try services()
        let old = s.workouts.start(name: "Nogi", exercises: [try exercise("leg-press", s), try exercise("leg-curl", s)])
        old.startedAt = .now.addingTimeInterval(-2 * 86_400)
        old.orderedItems[0].restSeconds = 150
        fill(old.orderedItems[0], [(100, 10), (110, 8)], s)
        fill(old.orderedItems[1], [(40, 12)], s)
        s.workouts.finish()
        let new = s.workouts.repeatWorkout(old)
        #expect(new.id != old.id)
        #expect(new.orderedItems.map(\.exerciseSlug) == ["leg-press", "leg-curl"])
        #expect(new.orderedItems[0].restSeconds == 150)
        #expect(new.orderedItems[0].orderedSets.map(\.weightKg) == [100, 110])
        #expect(new.orderedItems[0].orderedSets.allSatisfy { !$0.isCompleted })
        s.workouts.discardActive()
        #expect(s.workouts.sessions.count == 1)
        #expect(s.workouts.active == nil)
        // Correcting history moves the records with it.
        old.orderedItems[0].orderedSets[1].weightKg = 200
        s.workouts.commitEdits(old)
        #expect(StrengthAnalytics.totals(s.workouts.sessions[0]).volumeKg == 3080)
    }

    @Test func signatureWarningFollowsTheInstalledFile() async {
        let queue = FakeQueue(), service = NotificationService(queue: queue)
        await service.syncSignature(end: .now.addingTimeInterval(7 * 86_400))
        await service.syncSignature(end: .now.addingTimeInterval(6 * 86_400))
        #expect(await queue.pending() == ["forge.rest", NotificationService.signatureID])
        // Without the file, as in the App Store, the old warning goes away and no new one comes.
        await service.syncSignature(end: nil)
        #expect(await queue.pending() == ["forge.rest"])
    }

    @Test func remindersAreReplacedNotAdded() async throws {
        let queue = FakeQueue()
        let service = NotificationService(queue: queue)
        let now = try #require(Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: .now))
        func reminder(_ id: UUID = UUID(), minute: Int = 600) -> NotificationService.Reminder { .init(id: id, title: "Kreatyna", minute: minute, takenToday: false) }
        let a = reminder(), b = reminder()
        await service.syncSupplements([a], now: now)
        let once = await queue.pending()
        #expect(once.count == 29)
        // Another time of day replaces the plan instead of adding to it.
        await service.syncSupplements([reminder(a.id, minute: 1200)], now: now)
        #expect(await queue.pending().count == 29)
        // Quick changes one after another: only the last one counts.
        let first = Task { await service.syncSupplements([a, b], now: now) }
        let second = Task { await service.syncSupplements([b], now: now) }
        let third = Task { await service.syncSupplements([], now: now) }
        _ = await (first.value, second.value, third.value)
        #expect(await queue.pending() == ["forge.rest"])
    }
}
