import Foundation
import ImageIO
import SwiftData
import Testing
import UIKit
import ForgeCore
@testable import Forge

@MainActor
@Suite(.serialized)
struct ForgeTests {
    private func services(url: URL? = nil) throws -> AppServices {
        let suite = "forge.unit.\(UUID().uuidString)"
        return try AppServices(container: Database.container(inMemory: url == nil, url: url), settings: AppSettings(defaults: #require(UserDefaults(suiteName: suite))))
    }
    private func exercise(_ slug: String, _ s: AppServices) throws -> Exercise {
        try #require(try s.container.mainContext.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.slug == slug })).first)
    }
    /// Logs one workout through the same calls the UI makes.
    @discardableResult
    private func log(_ slug: String, _ sets: [(Double, Int)], _ s: AppServices, daysAgo: Int) throws -> Workout {
        let workout = s.workouts.start(name: "Test")
        workout.startedAt = Date.now.addingTimeInterval(-86_400 * Double(daysAgo))
        s.workouts.add([try exercise(slug, s)], to: workout)
        let item = try #require(workout.orderedItems.first)
        while item.orderedSets.count < sets.count { s.workouts.addSet(to: item) }
        for (set, value) in zip(item.orderedSets, sets) {
            (set.weightKg, set.reps) = value
            #expect(s.workouts.toggle(set))
        }
        return try #require(s.workouts.finish())
    }

    @Test func catalogSyncIsIdempotent() throws {
        let s = try services()
        let context = s.container.mainContext
        try SeedService.syncCatalog(context)
        #expect(try context.fetchCount(FetchDescriptor<Exercise>()) == ExerciseCatalog.all.count)
        #expect(try context.fetchCount(FetchDescriptor<ExerciseMuscleMapping>()) == ExerciseCatalog.all.map(\.muscles.count).reduce(0, +))
        #expect(try context.fetchCount(FetchDescriptor<UserProfile>()) == 1)
    }

    @Test func workoutFlowDrivesHistoryRecordsAndMap() throws {
        let s = try services()
        try log("machine-chest-press", [(60, 12), (55, 12), (55, 12)], s, daysAgo: 7)
        #expect(s.workouts.active == nil && s.workouts.sessions.count == 1)

        let previous = try #require(s.workouts.previousPerformance(of: "machine-chest-press"))
        #expect(previous.sets.map(\.weightKg) == [60, 55, 55] && previous.sets.map(\.reps) == [12, 12, 12])

        let second = try log("machine-chest-press", [(65, 12)], s, daysAgo: 0)
        let records = try s.container.mainContext.fetch(FetchDescriptor<PersonalRecord>())
        #expect(records.contains { $0.metric == .heaviestSet && $0.value == 65 && $0.previousValue == 60 && $0.workoutID == second.id })

        let map = s.settings.highlighter.byRole(MuscleAnalytics.loads([second.record]))
        #expect(map[.chest] == 1 && map[.triceps] == 0.45 && map[.quads] == nil)

        s.workouts.delete(second)
        #expect(try s.container.mainContext.fetchCount(FetchDescriptor<PersonalRecord>()) == 0)
    }

    @Test func theNextTargetFollowsTheLastTwoWorkouts() throws {
        let s = try services()
        #expect(s.workouts.nextStep(for: "machine-chest-press") == nil)
        try log("machine-chest-press", [(60, 10), (60, 9)], s, daysAgo: 7)
        #expect(s.workouts.nextStep(for: "machine-chest-press")?.reps == 10)
        let last = try log("machine-chest-press", [(60, 12), (60, 12)], s, daysAgo: 1)
        let step = try #require(s.workouts.nextStep(for: "machine-chest-press"))
        #expect(step.action == .addWeight && step.weightKg == 62.5)
        #expect(s.workouts.nextStep(for: "machine-chest-press", after: last.record) == step)

        let new = s.workouts.start(name: "Test")
        s.workouts.add([try exercise("machine-chest-press", s)], to: new)
        let item = try #require(new.orderedItems.first)
        s.workouts.apply(step, to: item)
        #expect(item.orderedSets.allSatisfy { $0.weightKg == 62.5 })
    }

    @Test func theWatchSeesTheNextSetAndTicksItOnce() throws {
        let s = try services()
        #expect(s.watch.currentState() == WatchState(usesAppleWorkout: true))
        try log("machine-chest-press", [(60, 11), (60, 10)], s, daysAgo: 3)
        let workout = s.workouts.start(name: "Test")
        s.workouts.add([try exercise("machine-chest-press", s), try exercise("plank", s)], to: workout)
        let first = try #require(s.watch.currentState().next)
        #expect(first.number == 1 && first.count == 2 && first.weight == "60 kg" && !first.isTimed && first.amount > 0)
        s.watch.complete(WatchSetDone(setID: first.id, amount: 9))
        s.watch.complete(WatchSetDone(setID: first.id, amount: 5))
        s.watch.complete(WatchSetDone(setID: UUID(), amount: 5))
        let sets = try #require(workout.orderedItems.first).orderedSets
        #expect(sets[0].isCompleted && sets[0].reps == 9 && !sets[1].isCompleted)
        let state = s.watch.currentState()
        #expect(state.totalSets == workout.orderedItems.flatMap(\.orderedSets).count && state.startedAt == workout.startedAt)
        #expect(state.completedSets == 1 && state.next?.number == 2 && state.next?.amount == 9 && state.restEndsAt != nil)
        s.watch.complete(WatchSetDone(setID: sets[1].id, amount: 0))
        #expect(!sets[1].isCompleted)
        s.watch.complete(WatchSetDone(setID: sets[1].id, amount: 8))
        #expect(s.watch.currentState().next?.isTimed == true)
        s.workouts.finish()
        #expect(s.watch.currentState().workoutName == nil)
    }

    @Test func theModelHasEveryMuscleOnBothSides() async throws {
        let model = try #require(await MuscleScene.load())
        for muscle in MuscleGroup.allCases { #expect(model.parts.count { $0.muscle == muscle } == 2, "\(muscle.rawValue)") }
        let scene = MuscleScene(model: model)
        scene.show([.chest: 1], selected: .lats)
    }

    @Test func photosLoseTheirMetadataAndShrink() async throws {
        let big = UIGraphicsImageRenderer(size: CGSize(width: 1500, height: 2000), format: { let f = UIGraphicsImageRendererFormat(); f.scale = 2; return f }()).jpegData(withCompressionQuality: 0.9) { _ in }
        let source = try #require(CGImageSourceCreateWithData(big as CFData, nil))
        let tagged = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(tagged, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImageFromSource(destination, source, 0, [kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 52.2, kCGImagePropertyGPSLatitudeRef: "N"]] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        func properties(_ data: Data) throws -> [CFString: Any] {
            let image = try #require(CGImageSourceCreateWithData(data as CFData, nil))
            return try #require(CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any])
        }
        #expect(try properties(tagged as Data)[kCGImagePropertyGPSDictionary] != nil)
        let ready = try #require(await PhotoFile.prepared(tagged as Data))
        #expect(try properties(ready)[kCGImagePropertyGPSDictionary] == nil && properties(ready)[kCGImagePropertyPixelHeight] as? Int == 1800)
        #expect(await PhotoFile.prepared(Data([1, 2, 3])) == nil)
    }

    @Test func newExercisePrefillsLastWeights() throws {
        let s = try services()
        try log("leg-press", [(100, 10), (110, 8)], s, daysAgo: 3)
        let workout = s.workouts.start()
        s.workouts.add([try exercise("leg-press", s)], to: workout)
        #expect(workout.orderedItems[0].orderedSets.map(\.weightKg) == [100, 110])
        #expect(workout.orderedItems[0].orderedSets.allSatisfy { !$0.isCompleted && $0.reps == 0 })
    }

    @Test func emptySetsCannotBeCompletedAndUntickedOnesAreDropped() throws {
        let s = try services()
        let workout = s.workouts.start()
        s.workouts.add([try exercise("leg-press", s), try exercise("leg-curl", s)], to: workout)
        let set = workout.orderedItems[0].orderedSets[0]
        #expect(!s.workouts.toggle(set))
        #expect(s.workouts.finish() == nil)
        set.reps = 10
        #expect(s.workouts.toggle(set))
        #expect(s.workouts.rest != nil)
        let done = try #require(s.workouts.finish())
        #expect(done.orderedItems.count == 1 && done.orderedItems[0].orderedSets.count == 1)
        #expect(s.workouts.rest == nil)
    }

    @Test func reorderAndDeleteKeepOrderDense() throws {
        let s = try services()
        let workout = s.workouts.start()
        s.workouts.add(try ["leg-press", "leg-curl", "plank"].map { try exercise($0, s) }, to: workout)
        s.workouts.reorder(workout.orderedItems.reversed())
        #expect(workout.orderedItems.map(\.exerciseSlug) == ["plank", "leg-curl", "leg-press"])
        s.workouts.remove(workout.orderedItems[1])
        #expect(workout.orderedItems.map(\.order) == [0, 1])
        s.workouts.delete(workout.orderedItems[0].orderedSets[0])
        #expect(workout.orderedItems[0].orderedSets.map(\.order) == [0, 1])
    }

    @Test func dataSurvivesReopening() throws {
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).store")
        do {
            let s = try services(url: url)
            try log("leg-press", [(100, 10)], s, daysAgo: 1)
            s.workouts.start(name: "Niedokończony")
            s.workouts.save()
        }
        let again = try services(url: url)
        #expect(again.workouts.sessions.count == 1)
        #expect(again.workouts.sessions[0].exercises[0].sets[0].weightKg == 100)
        #expect(again.workouts.active?.name == "Niedokończony")
    }

    @Test func backupRoundTripAddsNothingTwice() throws {
        let source = try services()
        try log("pull-up", [(0, 8)], source, daysAgo: 1)
        source.container.mainContext.insert(BodyMeasurement(kind: .weight, value: 80))
        let data = try backupFile(source.container.mainContext)

        let target = try services()
        let backup = BackupService(context: target.container.mainContext)
        let opened = try BackupService.open(data, password: testPassword)
        #expect(try backup.restore(opened, replacingProfile: true).workouts == 1)
        #expect(try backup.restore(opened, replacingProfile: true) == RestoreSummary())
        target.workouts.rebuildHistory()
        #expect(target.workouts.sessions.count == 1)
        #expect(StrengthAnalytics.totals(target.workouts.sessions[0]).volumeKg == 640)
        #expect(MuscleAnalytics.loads(target.workouts.sessions)[.lats]?.strongestRole == .primary)
        #expect(try target.container.mainContext.fetchCount(FetchDescriptor<BodyMeasurement>()) == 1)
        #expect(throws: BackupError.self) { try BackupService.open(Data("nope".utf8), password: "") }
        #expect(try BackupService(context: source.container.mainContext).csv().count > 60)
    }

    @Test func supplementTicksOncePerDay() throws {
        let s = try services()
        let context = s.container.mainContext
        let creatine = Supplement(name: "Kreatyna", dose: 5, unit: "g")
        context.insert(creatine)
        let store = SupplementStore(context: context, notifications: s.notifications)
        store.toggle(creatine)
        #expect(creatine.log(on: .now)?.dose == 5)
        store.toggle(creatine)
        #expect(creatine.log(on: .now) == nil)
        #expect(try context.fetchCount(FetchDescriptor<SupplementLog>()) == 0)
    }

    @Test func remindersSkipTakenDayAndPastTimes() throws {
        let now = try #require(Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: .now))
        func count(_ minute: Int, taken: Bool) -> Int {
            NotificationService.dates(for: .init(id: UUID(), title: "", minute: minute, takenToday: taken), days: 5, now: now).count
        }
        #expect(count(18 * 60, taken: false) == 5)
        #expect(count(18 * 60, taken: true) == 4)
        #expect(count(9 * 60, taken: false) == 4)
    }

    @Test func foodIsScaledAndHistoryIsNotRewritten() throws {
        let s = try services()
        let context = s.container.mainContext
        let store = NutritionStore(context: context)
        let skyr = FoodProduct(name: "Skyr", per100: Macros(kcal: 64, protein: 12))
        context.insert(skyr)
        store.log(skyr, amount: 150, in: store.meal(named: "Obiad", order: 2, on: .now))
        store.log(skyr, amount: 50, in: store.meal(named: "Obiad", order: 2, on: .now))
        let meals = store.meals(on: .now)
        #expect(meals.count == 1 && meals[0].total.kcal == 128)
        skyr.per100 = Macros(kcal: 999)
        #expect(meals[0].total.kcal == 128)
        store.change(meals[0].orderedEntries[0], amount: 300)
        #expect(abs(meals[0].total.protein - 42) < 0.001)
    }

    @Test func settingsPersist() throws {
        let defaults = try #require(UserDefaults(suiteName: "forge.unit.\(UUID().uuidString)"))
        AppSettings(defaults: defaults).update { $0.weightUnit = .lb; $0.cards = [.weight] }
        #expect(AppSettings(defaults: defaults).values.weightUnit == .lb)
        #expect(AppSettings(defaults: defaults).values.cards == [.weight])
    }
}
