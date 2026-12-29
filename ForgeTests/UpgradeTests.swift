import Foundation
import SwiftData
import Testing
import UserNotifications
import ForgeCore
@testable import Forge

/// Database version 4, its safety copy, and the parts of the app that were added with it.
@MainActor
@Suite(.serialized)
final class UpgradeTests {
    private var kept: [AppServices] = []
    private let fake = FakeHealth()
    private func services(url: URL? = nil) throws -> AppServices {
        let s = try AppServices(container: Database.container(inMemory: url == nil, url: url), settings: AppSettings(defaults: #require(UserDefaults(suiteName: "forge.upgrade.\(UUID().uuidString)"))), health: fake)
        kept.append(s)
        return s
    }
    private func folder() throws -> URL {
        let url = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    private func exercise(_ slug: String, _ s: AppServices) throws -> Exercise {
        try #require(try s.container.mainContext.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.slug == slug })).first)
    }
    @discardableResult
    private func log(_ slug: String, _ sets: [(Double, Int)], _ s: AppServices, daysAgo: Int, variant: String = "") throws -> Workout {
        let workout = s.workouts.start(name: "Test")
        workout.startedAt = Date.now.addingTimeInterval(-86_400 * Double(daysAgo))
        s.workouts.add([try exercise(slug, s)], to: workout)
        let item = try #require(workout.orderedItems.first)
        item.variant = variant
        while item.orderedSets.count > sets.count { s.workouts.delete(item.orderedSets[0]) }
        while item.orderedSets.count < sets.count { s.workouts.addSet(to: item) }
        for (set, value) in zip(item.orderedSets, sets) {
            (set.weightKg, set.reps) = value
            #expect(s.workouts.toggle(set))
        }
        return try #require(s.workouts.finish())
    }

    // MARK: Database

    /// A database of version 3, written with its frozen models, opens with every row and gets its new columns.
    @Test func aDatabaseOfVersionThreeOpens() throws {
        let url = try folder().appending(path: "forge.store")
        let id = UUID()
        do {
            let schema = Schema(versionedSchema: ForgeSchemaV3.self)
            let old = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
            let context = old.mainContext
            let exercise = FrozenTraining.Exercise()
            (exercise.slug, exercise.name, exercise.isCustom) = ("mine", "Moja maszyna", true)
            context.insert(exercise)
            let muscle = FrozenTraining.ExerciseMuscleMapping()
            context.insert(muscle)
            muscle.exercise = exercise
            let workout = FrozenTraining.Workout()
            (workout.id, workout.name, workout.endedAt) = (id, "Stary", .now)
            context.insert(workout)
            let item = FrozenTraining.WorkoutExercise()
            (item.exerciseSlug, item.exerciseName) = ("mine", "Moja maszyna")
            context.insert(item)
            (item.exercise, item.workout) = (exercise, workout)
            let set = FrozenTraining.WorkoutSet()
            (set.weightKg, set.reps, set.isCompleted, set.restedSeconds) = (42.5, 9, true, 77)
            context.insert(set)
            set.item = item
            let product = FrozenNutrition3.FoodProduct()
            (product.name, product.kcal, product.unknownRaw) = ("Skyr", 64, "fiber")
            context.insert(product)
            let meal = FrozenNutrition3.Meal()
            (meal.name, meal.dayKey) = ("Obiad", 20261220)
            context.insert(meal)
            let entry = FrozenNutrition3.FoodEntry()
            (entry.name, entry.kcal, entry.amount) = ("Skyr", 128, 200)
            context.insert(entry)
            (entry.meal, entry.product) = (meal, product)
            try context.save()
        }
        let s = try services(url: url), context = s.container.mainContext
        let session = try #require(s.workouts.sessions.first)
        #expect(session.id == id && session.exercises[0].sets.map(\.weightKg) == [42.5] && session.exercises[0].sets[0].restedSeconds == 77)
        #expect(session.exercises[0].muscles.map(\.muscle) == [.chest])
        #expect(try context.fetch(FetchDescriptor<WorkoutExercise>()).allSatisfy { !$0.musclesRaw.isEmpty && $0.variant.isEmpty })
        let product = try #require(try context.fetch(FetchDescriptor<FoodProduct>()).first)
        #expect(product.serving == 0 && product.entries?.count == 1 && product.unknown == [.fiber])
        #expect(try context.fetch(FetchDescriptor<Meal>()).map(\.dayKey) == [20261220])
    }

    /// Old maps must not change when the exercise is corrected later.
    @Test func workoutsKeepTheirMuscles() throws {
        let s = try services()
        try log("leg-press", [(100, 10)], s, daysAgo: 3)
        let press = try exercise("leg-press", s), before = s.workouts.sessions[0].exercises[0].muscles
        press.setInvolvements([MuscleInvolvement(.chest, .primary)], in: s.container.mainContext)
        s.workouts.rebuildHistory()
        #expect(s.workouts.sessions[0].exercises[0].muscles == before && before.contains { $0.muscle == .quads })
        #expect(s.workouts.start(exercises: [press]).orderedItems[0].muscles.map(\.muscle) == [.chest])
    }

    @Test func theBackupCarriesTheNewFields() throws {
        let a = try services(), context = a.container.mainContext
        try log("leg-press", [(100, 10)], a, daysAgo: 2, variant: "Technogym")
        let bread = FoodProduct(name: "Chleb", per100: Macros(kcal: 250, protein: 8))
        (bread.serving, bread.servingName) = (35, "kromka")
        context.insert(bread)
        let file = try backupFile(context)
        let b = try services()
        try BackupService(context: b.container.mainContext).restore(BackupService.open(file, password: testPassword), replacingProfile: false)
        b.workouts.rebuildHistory()
        #expect(b.workouts.sessions == a.workouts.sessions && b.workouts.sessions[0].exercises[0].variant == "Technogym")
        let back = try #require(try b.container.mainContext.fetch(FetchDescriptor<FoodProduct>()).first)
        #expect(back.serving == 35 && back.servingTitle == "kromka")
    }

    @Test func theCopyBeforeAnUpdateCanBeRestored() throws {
        let home = try folder(), store = home.appending(path: "forge.store")
        let defaults = try #require(UserDefaults(suiteName: "forge.rescue.\(UUID().uuidString)"))
        let rescue = DatabaseRescue(store: store, folder: home.appending(path: "rescue", directoryHint: .isDirectory), defaults: defaults)
        // Nothing to copy on a fresh install.
        try rescue.copyBeforeMigration()
        #expect(!rescue.hasCopy)
        try FileManager.default.copyItem(at: fixtures.appending(path: "v050.store"), to: store)
        try rescue.copyBeforeMigration()
        #expect(rescue.hasCopy)
        rescue.opened()
        // The same version again: no new copy, the old one stays.
        let first = rescue.copyDate
        try rescue.copyBeforeMigration()
        #expect(rescue.copyDate == first)

        // The database breaks. Going back gives the old one, and the broken file is kept.
        try Data("zepsute".utf8).write(to: store)
        try rescue.restoreCopy()
        #expect(try Data(contentsOf: store) == Data(contentsOf: fixtures.appending(path: "v050.store")))
        let aside = try FileManager.default.contentsOfDirectory(at: rescue.folder, includingPropertiesForKeys: nil).filter { $0.lastPathComponent.hasPrefix("odlozona") }
        #expect(aside.count == 1)
        #expect(try Data(contentsOf: #require(aside.first).appending(path: "forge.store")) == Data("zepsute".utf8))
        #expect(try services(url: store).workouts.sessions.count == 2)

        // Only after a month is the copy dropped.
        rescue.opened(now: .now.addingTimeInterval(31 * 86_400))
        #expect(!rescue.hasCopy)
    }

    /// The copy of an earlier update lacks everything since then, so the next update needs its own.
    @Test func everyUpdateMakesItsOwnCopy() throws {
        let home = try folder(), store = home.appending(path: "forge.store"), copy = home.appending(path: "rescue/przed-aktualizacja/forge.store")
        let defaults = try #require(UserDefaults(suiteName: "forge.rescue.\(UUID().uuidString)"))
        let rescue = DatabaseRescue(store: store, folder: home.appending(path: "rescue", directoryHint: .isDirectory), defaults: defaults)
        try Data("stare".utf8).write(to: store)
        try rescue.copyBeforeMigration()
        // A second try of the same update keeps the first copy.
        try Data("w polowie".utf8).write(to: store)
        try rescue.copyBeforeMigration()
        #expect(try Data(contentsOf: copy) == Data("stare".utf8))
        rescue.opened()
        try Data("nowsze".utf8).write(to: store)
        defaults.set(Database.version - 1, forKey: "forge.schemaVersion")
        try rescue.copyBeforeMigration()
        #expect(try Data(contentsOf: copy) == Data("nowsze".utf8))
    }

    // MARK: Training

    @Test func machinesAreComparedSeparately() throws {
        let s = try services()
        try log("leg-press", [(100, 10)], s, daysAgo: 6, variant: "A")
        try log("leg-press", [(160, 10)], s, daysAgo: 3, variant: "B")
        #expect(s.workouts.previousPerformance(of: "leg-press", variant: "A")?.sets.map(\.weightKg) == [100])
        let new = s.workouts.start(name: "Test", exercises: [try exercise("leg-press", s)])
        #expect(new.orderedItems[0].variant == "B" && new.orderedItems[0].orderedSets[0].weightKg == 160)
    }

    @Test func quickChangesAndRememberedRest() throws {
        let s = try services()
        let press = try exercise("leg-press", s)
        let workout = s.workouts.start(name: "Test", exercises: [press]), item = workout.orderedItems[0]
        while item.orderedSets.count < 3 { s.workouts.addSet(to: item) }
        for set in item.orderedSets { (set.weightKg, set.reps) = (100, 10) }
        s.workouts.toggle(item.orderedSets[0])
        s.workouts.nudge(item.orderedSets[1], by: 5)
        #expect(item.orderedSets.map(\.weightKg) == [100, 105, 105], "A done set never changes")
        s.workouts.nudge(item.orderedSets[1], by: -500)
        #expect(item.orderedSets[1].weightKg == 0)
        s.workouts.setRest(180, for: item)
        s.workouts.discardActive()
        #expect(s.workouts.start(name: "Test", exercises: [press]).orderedItems[0].restSeconds == 180)
    }

    @Test func historyCanBeCorrected() throws {
        let s = try services()
        let workout = try log("leg-press", [(100, 10), (100, 9)], s, daysAgo: 5)
        s.workouts.setDuration(50, of: workout)
        let start = try #require(Calendar.current.date(byAdding: .day, value: -9, to: .now)), done = try #require(workout.orderedItems[0].orderedSets[0].completedAt), old = workout.startedAt
        s.workouts.move(workout, to: start)
        s.workouts.commitEdits(workout)
        #expect(s.workouts.sessions[0].date == start && abs(workout.duration - 3000) < 1)
        #expect(abs(workout.orderedItems[0].orderedSets[0].completedAt!.timeIntervalSince(done) - start.timeIntervalSince(old)) < 1)

        workout.orderedItems[0].orderedSets[1].isCompleted = false
        #expect(WorkoutStore.unticked(workout).count == 1)
        s.workouts.tickAll(workout)
        s.workouts.commitEdits(workout)
        #expect(s.workouts.sessions[0].exercises[0].workingSets.count == 2)

        let past = s.workouts.addPast(at: .now)
        #expect(past.endedAt != nil && past.endedAt! <= .now && s.workouts.active == nil)
    }

    @Test func csvFitsThePolishSpreadsheet() throws {
        let s = try services()
        try log("leg-press", [(62.5, 10)], s, daysAgo: 1, variant: "Technogym")
        let service = BackupService(context: s.container.mainContext)
        let polish = String(decoding: try service.csv(locale: Locale(identifier: "pl_PL")), as: UTF8.self).split(separator: "\n")
        #expect(polish.count == 2 && polish[1].contains(";62,5;10;") && polish[1].contains("Technogym"))
        #expect(polish[0].split(separator: ";", omittingEmptySubsequences: false).count == polish[1].split(separator: ";", omittingEmptySubsequences: false).count)
        #expect(String(decoding: try service.csv(locale: Locale(identifier: "en_US")), as: UTF8.self).contains(",62.5,10,"))
    }

    @Test func notificationsWhileTheAppIsOpen() {
        #expect(NotificationPresenter.options(for: NotificationService.restID, isWorkoutVisible: true) == [.sound])
        #expect(NotificationPresenter.options(for: NotificationService.restID, isWorkoutVisible: false) == [.sound, .banner])
        #expect(NotificationPresenter.options(for: "supplement", isWorkoutVisible: true) == [.sound, .banner])
    }

    // MARK: Food

    @Test func foodCanBeCopiedAndTheCopyUndone() throws {
        let s = try services(), store = NutritionStore(context: s.container.mainContext)
        let yesterday = Date.now.addingTimeInterval(-86_400)
        let skyr = FoodProduct(name: "Skyr", per100: Macros(kcal: 64, protein: 12))
        s.container.mainContext.insert(skyr)
        store.log(skyr, amount: 200, in: store.meal(named: "Obiad", order: 1, on: yesterday))
        store.logQuick(name: "Kawa", macros: Macros(kcal: 40), unknown: [.protein], in: store.meal(named: "Śniadanie", order: 0, on: yesterday))
        store.logQuick(name: "Jest", macros: Macros(kcal: 10), in: store.meal(named: "Obiad", order: 1, on: .now))
        let ids = store.copy(store.meals(on: yesterday), to: .now)
        #expect(ids.count == 2 && store.meals(on: .now).map(\.name) == ["Śniadanie", "Obiad"])
        #expect(store.meals(on: .now).map(\.total.kcal).reduce(0, +) == 178)
        #expect(store.meals(on: .now)[0].gaps(.protein) == 1 && skyr.entries?.count == 2)
        store.undoCopy(ids)
        #expect(store.meals(on: .now).flatMap(\.orderedEntries).map(\.name) == ["Jest"] && store.meals(on: yesterday).count == 2)
    }

    @Test func aDeletedProductComesBackWithItsHistory() throws {
        let s = try services(), context = s.container.mainContext, store = NutritionStore(context: context)
        let bread = FoodProduct(name: "Chleb", per100: Macros(kcal: 250, protein: 8))
        (bread.barcode, bread.isFavorite, bread.serving) = ("5900000000015", true, 35)
        context.insert(bread)
        store.log(bread, amount: 70, in: store.meal(named: "Obiad", order: 0, on: .now))
        let id = bread.id
        let deleted = store.delete(bread)
        #expect(try context.fetchCount(FetchDescriptor<FoodProduct>()) == 0 && store.meals(on: .now)[0].total.kcal == 175)
        store.restore(deleted)
        let back = try #require(try context.fetch(FetchDescriptor<FoodProduct>()).first)
        #expect(back.id == id && back.isFavorite && back.serving == 35 && back.barcode == "5900000000015" && back.per100.kcal == 250 && back.entries?.count == 1)
    }

    // MARK: Agent

    @Test func theAgentReadsTheDatabaseAndChangesNothing() async throws {
        let s = try services(), context = s.container.mainContext
        try UITestSupport.addSample(context)
        s.workouts.rebuildHistory()
        let own = BodyMeasurement(kind: .weight, value: 81, date: .now.addingTimeInterval(-60))
        own.healthUUID = "x"
        context.insert(own)
        try context.save()
        func dump() throws -> Data {
            var b = try BackupService(context: context).export()
            b.exportedAt = .distantPast
            b.workouts.sort { $0.id.uuidString < $1.id.uuidString }
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            return try encoder.encode(b.workouts)
        }
        let before = try dump()
        await s.agent.refresh()
        let snapshot = try #require(s.agent.snapshot), report = try #require(s.agent.report)
        #expect(snapshot.sessions.count == s.workouts.sessions.count && snapshot.food.count == 7 && snapshot.target.kcal == 2700)
        #expect(snapshot.weight.first { $0.value == 81 && $0.source == .appleHealth } != nil && snapshot.weight.count { $0.source == .appleHealth } == 1, "The source has to follow the value")
        #expect(report.tips.count <= 3)
        for question in AgentQuestion.allCases { #expect(s.agent.answer(question)?.summary.isEmpty == false) }
        #expect(s.agent.answer(text: "jaka jutro pogoda")?.isAnswered == false)
        #expect(!context.hasChanges)
        #expect(try dump() == before)
    }

    @Test func aRejectedTipStaysAwayAndCanBeForgotten() async throws {
        let s = try services()
        try UITestSupport.addSample(s.container.mainContext)
        s.workouts.rebuildHistory()
        await s.agent.refresh()
        let report = try #require(s.agent.report)
        guard let tip = s.agent.tip() else {
            #expect(report.candidates.isEmpty)
            return
        }
        s.agent.markShown(tip)
        s.agent.markShown(tip)
        #expect(s.settings.values.decisions.count == 1 && s.agent.tip()?.id == tip.id)
        s.agent.decide(tip, .rejected)
        #expect(s.agent.tip() == nil && s.agent.decision(for: tip)?.action == .rejected)
        s.agent.forget(Set(s.settings.values.decisions.map(\.id)))
        #expect(s.settings.values.decisions.isEmpty && s.agent.tip() != nil)
        s.workouts.start(name: "Test")
        #expect(s.agent.tip() == nil, "Never during a workout")
    }

    /// What was concluded from Apple Health stays on the phone, also when the settings go into a backup.
    @Test func healthConclusionsStayOutOfTheBackup() throws {
        let s = try services()
        func insight(_ id: String, _ source: DataSource) -> Insight {
            Insight(id: id, module: .recovery, kind: .sleepAverage, title: id, reason: "", evidence: [Evidence("Sen", 6, "h", period: "7 dni", samples: 7, nature: .calculated, inputs: [source])], confidence: .high, suggestion: "x")
        }
        s.agent.decide(insight("prywatne", .appleHealth), .accepted)
        s.agent.decide(insight("własne", .forge), .accepted)
        let text = String(decoding: try #require(s.settings.backupData()), as: UTF8.self)
        #expect(!text.contains("prywatne") && text.contains("własne"))
    }
}
