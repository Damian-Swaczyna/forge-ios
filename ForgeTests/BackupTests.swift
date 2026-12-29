import CryptoKit
import Foundation
import SwiftData
import Testing
import ForgeCore
@testable import Forge

let testPassword = "Zażółć gęślą jaźń 7"

/// Files written by the real code of version 0.5.0.
let fixtures = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Fixtures")

@MainActor
func backupFile(_ context: ModelContext, settings: Data? = nil) throws -> Data {
    try context.save()
    let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).forgebackup")
    defer { try? FileManager.default.removeItem(at: url) }
    try BackupService(context: context).write(to: url, password: testPassword, settings: settings)
    return try Data(contentsOf: url)
}

@MainActor
@Suite(.serialized)
final class BackupTests {
    /// A context doesn't keep its database alive.
    private var kept: [AppServices] = []
    private func services(_ url: URL? = nil) throws -> AppServices {
        let s = try AppServices(container: Database.container(inMemory: url == nil, url: url), settings: AppSettings(defaults: #require(UserDefaults(suiteName: "forge.backup.\(UUID().uuidString)"))))
        kept.append(s)
        return s
    }
    /// The database of 0.5.0, opened and migrated by this version.
    private func old() throws -> AppServices {
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).store")
        try FileManager.default.copyItem(at: fixtures.appending(path: "v050.store"), to: url)
        return try services(url)
    }
    private func text(_ context: ModelContext) throws -> String {
        var b = try BackupService(context: context).export()
        b.exportedAt = .distantPast
        b.favoriteExercises?.sort()
        b.exercises.sort { $0.slug < $1.slug }
        b.supplements.sort { $0.name < $1.name }
        for i in b.supplements.indices { b.supplements[i].logs.sort { $0.takenAt < $1.takenAt } }
        b.products.sort { $0.name < $1.name }
        b.meals.sort { ($0.dayKey ?? 0, $0.name) < ($1.dayKey ?? 0, $1.name) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        return String(decoding: try encoder.encode(b), as: UTF8.self)
    }
    private func count<T: PersistentModel>(_ type: T.Type, _ s: AppServices) throws -> Int { try s.container.mainContext.fetchCount(FetchDescriptor<T>()) }

    @Test func theFileShowsNothingWithoutThePassword() throws {
        let s = try old()
        let file = try backupFile(s.container.mainContext), again = try backupFile(s.container.mainContext)
        #expect(BackupFile.isEncrypted(file))
        for secret in ["Notatka", "Fixture", "Maszyna testowa", "Skyr", "workouts", testPassword] { #expect(file.range(of: Data(secret.utf8)) == nil, "\(secret)") }
        let a = try BackupReader(data: file, password: testPassword).header, b = try BackupReader(data: again, password: testPassword).header
        #expect(a.salt != b.salt)
        #expect(a.salt.count == 16)
        #expect(a.iterations >= 600_000)
        #expect(a.version == 2)
        #expect(file.suffix(200) != again.suffix(200))
    }

    @Test func everythingComesBack() throws {
        let source = try old()
        source.settings.update { $0.weightUnit = .lb; $0.mealNames = ["Jedzenie"]; $0.healthConnected = true }
        let opened = try BackupService.open(try backupFile(source.container.mainContext, settings: source.settings.backupData()), password: testPassword)

        let target = try services()
        let summary = try BackupService(context: target.container.mainContext).restore(opened, replacingProfile: true)
        #expect(summary == RestoreSummary(workouts: 3, photos: 1, measurements: 5, meals: 6, supplements: 1, products: 2, exercises: 1))
        #expect(try text(source.container.mainContext) == text(target.container.mainContext))

        target.settings.restore(try #require(opened.content.settings))
        #expect(target.settings.values.weightUnit == .lb)
        #expect(target.settings.values.mealNames == ["Jedzenie"])
        #expect(!target.settings.values.healthConnected)
        target.workouts.rebuildHistory()
        #expect(target.workouts.sessions.count == 2)
        #expect(target.workouts.active?.name == "Trwający")
        #expect(target.workouts.sessions[0].exercises[1].muscles.map(\.contribution) == [1, 0.7])
        #expect(try count(PersonalRecord.self, target) == count(PersonalRecord.self, source))

        // A second time changes nothing.
        #expect(try BackupService(context: target.container.mainContext).restore(opened, replacingProfile: true) == RestoreSummary())
        #expect(try text(source.container.mainContext) == text(target.container.mainContext))
    }

    @Test func photosComeBackUnchanged() throws {
        let source = try services()
        let picture = Data((0..<50_000).map { _ in UInt8.random(in: 0...255) })
        let photo = ProgressPhoto(date: Date(timeIntervalSince1970: 1_780_000_000.25), imageData: picture)
        photo.poseRaw = "back"
        photo.note = "Po urlopie"
        source.container.mainContext.insert(photo)
        // Its picture is gone, for example after a damaged disk.
        source.container.mainContext.insert(ProgressPhoto(date: .now, imageData: nil))
        let file = try backupFile(source.container.mainContext)

        let target = try services(), context = target.container.mainContext
        let summary = try BackupService(context: context).restore(BackupService.open(file, password: testPassword), replacingProfile: false)
        #expect(summary.photos == 2)
        #expect(summary.photosWithoutPicture == 1)
        let back = try context.fetch(FetchDescriptor<ProgressPhoto>(sortBy: [SortDescriptor(\.date)]))
        #expect(back.count == 2)
        #expect(back[0].imageData == picture)
        #expect(back[0].id == photo.id)
        #expect(back[0].date == photo.date)
        #expect(back[0].poseRaw == "back")
        #expect(back[0].note == "Po urlopie")
        #expect(back[1].imageData == nil)

        // A photo that lost its picture gets it back.
        back[0].imageData = nil
        try BackupService(context: context).restore(BackupService.open(file, password: testPassword), replacingProfile: false)
        #expect(back[0].imageData == picture)
        #expect(try count(ProgressPhoto.self, target) == 2)
    }

    @Test func aWrongPasswordOpensNothing() throws {
        let file = try backupFile(try old().container.mainContext)
        for wrong in ["", "zażółć gęślą jaźń 7", testPassword + " "] { #expect(throws: BackupError.wrongPassword) { try BackupService.open(file, password: wrong) } }
        // The same password typed with separate accents.
        #expect(try BackupService.open(file, password: testPassword.decomposedStringWithCanonicalMapping).content.workouts.count == 3)
    }

    @Test func aDamagedFileChangesNothing() throws {
        let file = try backupFile(try old().container.mainContext)
        let target = try services()
        let before = try text(target.container.mainContext)
        var broken: [Data] = [file.prefix(file.count - 1), file.prefix(file.count / 2), file.prefix(20), file.prefix(8), file + Data([0])].map { Data($0) }
        for position in [file.count - 5, file.count - 600, file.count / 2, 9, 30, 200] {
            var copy = file
            copy[position] ^= 1
            broken.append(copy)
        }
        for (n, data) in broken.enumerated() {
            #expect(throws: BackupError.self, "\(n)") { try BackupService(context: target.container.mainContext).restore(BackupService.open(data, password: testPassword), replacingProfile: true) }
        }
        #expect(try text(target.container.mainContext) == before)
    }

    /// Right password, intact encryption, but nonsense inside.
    @Test func wrongContentIsRefusedBeforeTheDatabase() throws {
        func file(_ change: (inout Backup) -> Void) throws -> Data {
            var backup = Backup()
            backup.measurements = [.init(id: UUID(), kind: "weight", value: 80, date: .now)]
            change(&backup)
            let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).forgebackup")
            defer { try? FileManager.default.removeItem(at: url) }
            var writer = try BackupWriter(url: url, password: testPassword, parts: 1)
            try writer.add(JSONEncoder().encode(backup))
            try writer.finish()
            return try Data(contentsOf: url)
        }
        #expect(try BackupService.open(try file { _ in }, password: testPassword).content.measurements.count == 1)
        #expect(throws: BackupError.newerVersion) { try BackupService.open(try file { $0.version = 3 }, password: testPassword) }
        #expect(throws: BackupError.invalid("zdjęcia")) { try BackupService.open(try file { $0.photos = [.init(id: UUID(), date: .now, pose: "front", note: "", part: 9)] }, password: testPassword) }
        #expect(throws: BackupError.invalid("pomiary")) { try BackupService.open(try file { $0.measurements[0].value = -1 }, password: testPassword) }
        #expect(throws: BackupError.invalid("czas treningu")) {
            try BackupService.open(try file { $0.workouts = [.init(id: UUID(), name: "", startedAt: .now, endedAt: .distantPast, notes: "", source: "forge", bodyweightKg: nil, items: [])] }, password: testPassword)
        }
    }

    @Test func anEmptyDatabaseCanBeSavedAndRestored() throws {
        let file = try backupFile(try services().container.mainContext)
        let target = try services()
        #expect(try BackupService(context: target.container.mainContext).restore(BackupService.open(file, password: testPassword), replacingProfile: true) == RestoreSummary())
        #expect(try count(Exercise.self, target) == ExerciseCatalog.all.count)
        #expect(try count(UserProfile.self, target) == 1)
    }

    @Test func aLargeBackup() throws {
        let source = try services(), context = source.container.mainContext
        let press = try #require(try context.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.slug == "leg-press" })).first)
        for n in 0..<400 {
            let w = Workout(name: "Trening \(n)", startedAt: Date.now.addingTimeInterval(-86_400 * Double(n + 1)))
            context.insert(w)
            w.endedAt = w.startedAt.addingTimeInterval(3600)
            let item = WorkoutExercise(exercise: press, order: 0, restSeconds: 90)
            context.insert(item)
            item.workout = w
            for k in 0..<5 {
                let set = WorkoutSet(order: k, weightKg: 100, reps: 10)
                context.insert(set)
                set.item = item
                set.isCompleted = true
            }
        }
        var sum = 0
        for n in 0..<40 {
            let picture = Data(repeating: UInt8(n), count: 1_000_000)
            sum += picture.count
            context.insert(ProgressPhoto(date: Date.now.addingTimeInterval(-86_400 * Double(n)), imageData: picture))
        }
        let file = try backupFile(context)
        #expect(file.count > sum)
        let target = try services()
        let summary = try BackupService(context: target.container.mainContext).restore(BackupService.open(file, password: testPassword), replacingProfile: true)
        #expect(summary.workouts == 400)
        #expect(summary.photos == 40)
        #expect(try count(WorkoutSet.self, target) == 2000)
        #expect(try target.container.mainContext.fetch(FetchDescriptor<ProgressPhoto>()).allSatisfy { $0.imageData?.count == 1_000_000 })
    }

    @Test func aReadableBackupOfAnOlderVersion() throws {
        let data = try Data(contentsOf: fixtures.appending(path: "v050-backup.json"))
        let target = try services(), context = target.container.mainContext
        let summary = try BackupService(context: context).restore(BackupService.open(data, password: ""), replacingProfile: true)
        #expect(summary.workouts == 2)
        #expect(summary.measurements == 5)
        #expect(summary.supplements == 1)
        #expect(summary.products == 2)
        #expect(summary.meals == 6)
        #expect(summary.exercises == 1)
        let meals = try context.fetch(FetchDescriptor<Meal>())
        #expect(meals.allSatisfy { DayKey.date(from: $0.dayKey) != nil })
        #expect(meals.flatMap { $0.entries ?? [] }.count == 9)
        #expect(try context.fetch(FetchDescriptor<UserProfile>()).first?.heightCm == 181)
        #expect(try BackupService(context: context).restore(BackupService.open(data, password: ""), replacingProfile: true) == RestoreSummary())
        #expect(try count(FoodEntry.self, target) == 9)
        #expect(throws: BackupError.newerVersion) { try BackupService.open(Data(#"{"version":7}"#.utf8), password: "") }
        #expect(throws: BackupError.damaged) { try BackupService.open(Data(#"{"version":1}"#.utf8), password: "") }
    }

    @Test func restoreAddsWhatIsMissingInsideExistingItems() throws {
        let s = try old(), context = s.container.mainContext
        let opened = try BackupService.open(try backupFile(context), password: testPassword)
        let log = try #require(try context.fetch(FetchDescriptor<SupplementLog>()).first)
        context.delete(log)
        let entry = try #require(try context.fetch(FetchDescriptor<FoodEntry>()).first)
        context.delete(entry)
        try context.save()
        // Written on this phone after the backup. It has to stay.
        let mine = Supplement(name: "Magnez", dose: 1, unit: "tabl.")
        context.insert(mine)
        try BackupService(context: context).restore(opened, replacingProfile: false)
        #expect(try count(SupplementLog.self, s) == 3)
        #expect(try count(FoodEntry.self, s) == 9)
        #expect(try count(Supplement.self, s) == 2)
        #expect(try count(Workout.self, s) == 3)
    }

    @Test func unknownExercisesAreCreatedOnce() throws {
        var backup = Backup()
        let item = Backup.Item(slug: "future-machine", name: "Maszyna przyszłości", kind: "weighted", isPerSide: false, bodyweightFraction: 0, notes: "", restSeconds: 60,
                               sets: [.init(weightKg: 50, reps: 10, seconds: 0, rpe: nil, isWarmup: false, completedAt: nil, restedSeconds: nil)])
        backup.workouts = (1...3).map { .init(id: UUID(), name: "T", startedAt: .now.addingTimeInterval(Double(-$0) * 86_400), endedAt: .now.addingTimeInterval(Double(-$0) * 86_400 + 60), notes: "", source: "forge", bodyweightKg: nil, items: [item, item]) }
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).forgebackup")
        var writer = try BackupWriter(url: url, password: testPassword, parts: 1)
        try writer.add(JSONEncoder().encode(backup))
        try writer.finish()
        let s = try services()
        try BackupService(context: s.container.mainContext).restore(BackupService.open(Data(contentsOf: url), password: testPassword), replacingProfile: false)
        let made = try s.container.mainContext.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.slug == "future-machine" }))
        #expect(made.count == 1)
        #expect(made[0].isArchived)
        #expect(made[0].uses?.count == 6)
        #expect(try count(Exercise.self, s) == ExerciseCatalog.all.count + 1)
    }

    /// The most important promise of an update: nothing gets lost.
    @Test func theDatabaseOf050OpensWithEverythingInIt() throws {
        let s = try old(), context = s.container.mainContext
        #expect(s.workouts.sessions.count == 2)
        #expect(s.workouts.active?.name == "Trwający")
        let last = s.workouts.sessions[0]
        #expect(last.exercises.map(\.name) == ["Wyciskanie na maszynie", "Maszyna testowa"])
        #expect(last.exercises[0].sets.map(\.weightKg) == [77, 77, 77])
        #expect(last.exercises[0].workingSets.count == 2)
        #expect(try count(BodyMeasurement.self, s) == 6)
        #expect(try count(ProgressPhoto.self, s) == 1)
        #expect(try count(HealthWorkout.self, s) == 1)
        #expect(try count(HealthMetric.self, s) == 1)
        #expect(try context.fetch(FetchDescriptor<ProgressPhoto>()).first?.imageData != nil)
        #expect(try context.fetch(FetchDescriptor<Supplement>()).first?.logs?.count == 3)
        let meals = try context.fetch(FetchDescriptor<Meal>())
        #expect(meals.count == 6)
        #expect(Set(meals.map(\.dayKey)).count == 3)
        #expect(meals.allSatisfy { DayKey.date(from: $0.dayKey) != nil })
        #expect(meals.flatMap { $0.entries ?? [] }.allSatisfy { $0.meal != nil })
        #expect(meals.map(\.total.kcal).reduce(0, +) > 1700)
        let products = try context.fetch(FetchDescriptor<FoodProduct>(sortBy: [SortDescriptor(\.name)]))
        #expect(products.map(\.name) == ["Płatki", "Skyr"])
        #expect(products[0].unknown.isEmpty)
        #expect(products[1].unknown == [.fiber])
        #expect(products[1].isFavorite)
        #expect(products[1].entries?.count == 3)
        #expect(try context.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.isFavorite })).map(\.slug) == ["machine-chest-press"])
        #expect(try context.fetch(FetchDescriptor<UserProfile>()).first?.targets.protein == 160)
    }
}
