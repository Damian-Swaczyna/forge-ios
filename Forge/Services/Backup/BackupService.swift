import CryptoKit
import Foundation
import SwiftData
import ForgeCore

/// Everything the user entered, as it is stored inside a backup.
/// Version 1 was readable JSON (up to FORGE 0.5.0). Version 2 is encrypted by `BackupFile` and adds the optional fields.
/// A new field must be optional, so that older backups can still be read.
struct Backup: Codable, Sendable {
    static let currentVersion = 2

    struct Profile: Codable {
        var name: String, birthDate: Date?, heightCm: Double, sex: String, goal: String, activity: String
        var weeklyWorkoutGoal: Int, targets: Macros
    }
    struct CustomExercise: Codable {
        var slug: String, name: String, category: String, equipment: String, kind: String, difficulty: String
        var isPerSide: Bool, bodyweightFraction: Double, isArchived: Bool, instructions: [String], muscles: [MuscleInvolvement]
        var createdAt: Date?, imagePart: Int?
    }
    struct SetItem: Codable {
        var weightKg: Double, reps: Int, seconds: Int, rpe: Double?, isWarmup: Bool, completedAt: Date?, restedSeconds: Int?
        /// Only written for the running workout.
        var isCompleted: Bool?
        /// Metres of cardio. Missing in backups from before 0.7.1.
        var distance: Double?
    }
    struct Item: Codable {
        var slug: String, name: String, kind: String, isPerSide: Bool, bodyweightFraction: Double, notes: String, restSeconds: Int, sets: [SetItem]
        /// See `MuscleInvolvement.encode`. Missing in backups from before 0.5.0 (build 7).
        var muscles: String?, variant: String?
    }
    /// Without an end it was still running.
    struct Session: Codable { var id: UUID, name: String, startedAt: Date, endedAt: Date?, notes: String, source: String, bodyweightKg: Double?, items: [Item] }
    struct Measurement: Codable { var id: UUID, kind: String, value: Double, date: Date }
    struct Intake: Codable { var takenAt: Date, dose: Double }
    struct SupplementItem: Codable {
        var id: UUID, name: String, dose: Double, unit: String, remindersOn: Bool, reminderMinute: Int, isArchived: Bool, createdAt: Date, logs: [Intake]
    }
    struct Product: Codable {
        var id: UUID, name: String, brand: String, barcode: String?, isLiquid: Bool, per100: Macros, isFavorite: Bool, lastAmount: Double
        var source: String?, useCount: Int?, lastUsedAt: Date?, unknown: String?
        var serving: Double?, servingName: String?
    }
    struct Entry: Codable { var name: String, amount: Double, unit: String, macros: Macros, loggedAt: Date, productID: UUID?, id: UUID?, unknown: String? }
    struct MealItem: Codable { var id: UUID, name: String, order: Int, day: Date, entries: [Entry], dayKey: Int? }
    /// `part` is the number of the picture in the file. Nil when FORGE had no picture for it.
    struct Photo: Codable { var id: UUID, date: Date, pose: String, note: String, part: Int? }

    struct PlanDayItem: Codable { var id: UUID, name: String, order: Int, createdAt: Date, targets: [PlanTarget] }
    struct PlannedWorkout: Codable { var workoutID: UUID, dayID: UUID, dayName: String, targets: [PlanTarget] }

    var version = Backup.currentVersion
    var exportedAt = Date.now
    var profile: Profile?
    var exercises: [CustomExercise] = []
    var workouts: [Session] = []
    var measurements: [Measurement] = []
    var supplements: [SupplementItem] = []
    var products: [Product] = []
    var meals: [MealItem] = []
    var favoriteExercises: [String]?
    var photos: [Photo]?
    var plan: [PlanDayItem]?
    var plannedWorkouts: [PlannedWorkout]?
    /// JSON of `AppSettings.Values`, read as tolerantly as the settings themselves.
    var settings: Data?
}

/// A backup that was decrypted and checked, but not restored yet.
struct OpenedBackup: Sendable {
    let content: Backup
    /// Nil for the readable backups of older versions.
    fileprivate let reader: BackupReader?

    fileprivate func image(_ part: Int?) throws -> Data? {
        guard let part, let reader else { return nil }
        let data = try reader.part(part)
        return data.isEmpty ? nil : data
    }
}

struct RestoreSummary: Equatable, Sendable {
    var workouts = 0, photos = 0, measurements = 0, meals = 0, supplements = 0, products = 0, exercises = 0
    /// Photos whose picture was already missing when the backup was made.
    var photosWithoutPicture = 0

    var text: String {
        let parts = [
            workouts > 0 ? Plural.workouts(workouts) : nil,
            photos > 0 ? Plural.text(photos, "zdjęcie", "zdjęcia", "zdjęć") : nil,
            measurements > 0 ? Plural.text(measurements, "pomiar", "pomiary", "pomiarów") : nil,
            meals > 0 ? Plural.text(meals, "posiłek", "posiłki", "posiłków") : nil,
            supplements > 0 ? Plural.text(supplements, "suplement", "suplementy", "suplementów") : nil,
            products > 0 ? Plural.text(products, "produkt", "produkty", "produktów") : nil,
            exercises > 0 ? Plural.text(exercises, "własne ćwiczenie", "własne ćwiczenia", "własnych ćwiczeń") : nil,
        ].compactMap { $0 }
        let added = parts.isEmpty ? "Gotowe. Wszystko z tej kopii już tu było." : "Gotowe. Dodano: \(parts.joined(separator: ", "))."
        return photosWithoutPicture == 0 ? added : added + " \(Plural.text(photosWithoutPicture, "zdjęcie nie miało", "zdjęcia nie miały", "zdjęć nie miało")) obrazu już w kopii."
    }
}

/// Files prepared for saving or sharing. The folder is emptied after use and at every launch.
enum ExportFolder {
    static let url = URL.temporaryDirectory.appending(path: "forge-export", directoryHint: .isDirectory)
    static func file(_ name: String) throws -> URL {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url.appending(path: name)
    }
    static func empty() { try? FileManager.default.removeItem(at: url) }
}

/// Works with any context, so that a large backup can be prepared away from the main thread.
struct BackupService {
    let context: ModelContext

    static let fileExtension = "forgebackup"
    static var stamp: String { Date.now.formatted(.iso8601.year().month().day()) }

    /// Compares the file at its destination with the prepared one. Nil when the destination can't be read.
    static func isSame(_ saved: URL, as prepared: URL) -> Bool? {
        let isScoped = saved.startAccessingSecurityScopedResource()
        defer { if isScoped { saved.stopAccessingSecurityScopedResource() } }
        guard let a = try? digest(saved), let b = try? digest(prepared) else { return nil }
        return a == b
    }
    private static func digest(_ url: URL) throws -> SHA256.Digest {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = SHA256()
        while let data = try autoreleasepool(invoking: { try handle.read(upToCount: 1 << 20) }), !data.isEmpty { hash.update(data: data) }
        return hash.finalize()
    }

    // MARK: Creating

    /// Writes the encrypted file, then opens it again to be sure that it can be restored.
    func write(to url: URL, password: String, settings: Data?) throws {
        do {
            let photoIDs = try context.fetch(FetchDescriptor<ProgressPhoto>(sortBy: [SortDescriptor(\.date)])).map(\.persistentModelID)
            var backup = try export()
            backup.settings = settings
            let pictured = backup.exercises.indices
            var writer = try BackupWriter(url: url, password: password, parts: photoIDs.count + pictured.count + 1)
            var photos: [Backup.Photo] = []
            for id in photoIDs {
                try autoreleasepool {
                    // A context of its own lets go of the picture afterwards.
                    guard let photo = ModelContext(context.container).model(for: id) as? ProgressPhoto else { throw BackupError.encryption }
                    let part = try writer.add(photo.imageData ?? Data())
                    photos.append(.init(id: photo.id, date: photo.date, pose: photo.poseRaw, note: photo.note, part: photo.imageData == nil ? nil : part))
                }
            }
            let images = Dictionary(try context.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.isCustom })).map { ($0.slug, $0.imageData) }, uniquingKeysWith: { a, _ in a })
            for i in pictured {
                let image = images[backup.exercises[i].slug] ?? nil
                let part = try writer.add(image ?? Data())
                backup.exercises[i].imagePart = image == nil ? nil : part
            }
            backup.photos = photos
            try writer.add(JSONEncoder().encode(backup))
            try writer.finish()
            let written = try Self.open(Data(contentsOf: url, options: .mappedIfSafe), password: password)
            guard written.content.workouts.count == backup.workouts.count, written.content.photos?.count == photos.count else { throw BackupError.encryption }
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }

    /// Excel expects the separators of the region: with a decimal comma, columns are separated by semicolons.
    func csv(locale: Locale = .current) throws -> Data {
        let usesComma = locale.decimalSeparator == ","
        let separator = usesComma ? ";" : ","
        func number(_ value: Double) -> String { usesComma ? "\(value)".replacingOccurrences(of: ".", with: ",") : "\(value)" }
        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US_POSIX")
        day.dateFormat = "yyyy-MM-dd HH:mm"
        var lines = [["data", "trening", "cwiczenie", "rodzaj", "na_strone", "wariant", "miesnie_glowne", "seria", "rozgrzewka", "ciezar_kg", "powtorzenia", "sekundy", "rpe", "przerwa_s", "masa_ciala_kg", "dystans_m"].joined(separator: separator)]
        for workout in try finishedWorkouts() {
            for item in workout.orderedItems {
                let muscles = item.muscles.filter { $0.role == .primary }.map(\.muscle.name).joined(separator: ", ")
                for (n, set) in item.orderedSets.enumerated() {
                    lines.append([day.string(from: workout.startedAt), quoted(workout.name), quoted(item.exerciseName), quoted(item.kind.title), item.isPerSide ? "tak" : "nie", quoted(item.variant), quoted(muscles), "\(n + 1)", set.isWarmup ? "tak" : "nie",
                                  number(set.weightKg), "\(set.reps)", "\(set.seconds)", set.rpe.map(number) ?? "", set.restedSeconds.map { "\($0)" } ?? "", workout.bodyweightKg.map(number) ?? "", set.distanceMeters.map(number) ?? ""].joined(separator: separator))
                }
            }
        }
        return Data(("\u{FEFF}" + lines.joined(separator: "\n")).utf8)
    }

    private func quoted(_ text: String) -> String { "\"\(text.replacingOccurrences(of: "\"", with: "\"\""))\"" }
    private func finishedWorkouts() throws -> [Workout] {
        try context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.endedAt != nil }, sortBy: [SortDescriptor(\.startedAt)]))
    }

    func export() throws -> Backup {
        var backup = Backup()
        backup.profile = try context.fetch(FetchDescriptor<UserProfile>()).first.map {
            .init(name: $0.name, birthDate: $0.birthDate, heightCm: $0.heightCm, sex: $0.sexRaw, goal: $0.goalRaw, activity: $0.activityRaw,
                  weeklyWorkoutGoal: $0.weeklyWorkoutGoal, targets: $0.targets)
        }
        backup.exercises = try context.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.isCustom })).map {
            .init(slug: $0.slug, name: $0.name, category: $0.categoryRaw, equipment: $0.equipmentRaw, kind: $0.kindRaw, difficulty: $0.difficultyRaw,
                  isPerSide: $0.isPerSide, bodyweightFraction: $0.bodyweightFraction, isArchived: $0.isArchived, instructions: $0.instructions, muscles: $0.involvements,
                  createdAt: $0.createdAt)
        }
        backup.favoriteExercises = try context.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.isFavorite })).map(\.slug)
        backup.workouts = try context.fetch(FetchDescriptor<Workout>(sortBy: [SortDescriptor(\.startedAt)])).map { w in
            .init(id: w.id, name: w.name, startedAt: w.startedAt, endedAt: w.endedAt, notes: w.notes, source: w.sourceRaw, bodyweightKg: w.bodyweightKg,
                  items: w.orderedItems.map { i in
                      .init(slug: i.exerciseSlug, name: i.exerciseName, kind: i.kindRaw, isPerSide: i.isPerSide, bodyweightFraction: i.bodyweightFraction, notes: i.notes,
                            restSeconds: i.restSeconds, sets: i.orderedSets.map {
                                .init(weightKg: $0.weightKg, reps: $0.reps, seconds: $0.seconds, rpe: $0.rpe, isWarmup: $0.isWarmup, completedAt: $0.completedAt, restedSeconds: $0.restedSeconds,
                                      isCompleted: $0.isCompleted ? nil : false, distance: $0.distanceMeters)
                            }, muscles: i.musclesRaw.isEmpty ? nil : i.musclesRaw, variant: i.variant.isEmpty ? nil : i.variant)
                  })
        }
        backup.measurements = try context.fetch(FetchDescriptor<BodyMeasurement>(predicate: #Predicate { $0.healthUUID == nil }, sortBy: [SortDescriptor(\.date)])).map { .init(id: $0.id, kind: $0.kindRaw, value: $0.value, date: $0.date) }
        backup.supplements = try context.fetch(FetchDescriptor<Supplement>()).map { s in
            .init(id: s.id, name: s.name, dose: s.dose, unit: s.unit, remindersOn: s.remindersOn, reminderMinute: s.reminderMinute, isArchived: s.isArchived,
                  createdAt: s.createdAt, logs: (s.logs ?? []).map { .init(takenAt: $0.takenAt, dose: $0.dose) })
        }
        backup.products = try context.fetch(FetchDescriptor<FoodProduct>()).map {
            .init(id: $0.id, name: $0.name, brand: $0.brand, barcode: $0.barcode, isLiquid: $0.isLiquid, per100: $0.per100, isFavorite: $0.isFavorite, lastAmount: $0.lastAmount,
                  source: $0.sourceRaw, useCount: $0.useCount, lastUsedAt: $0.lastUsedAt, unknown: $0.unknownRaw,
                  serving: $0.serving > 0 ? $0.serving : nil, servingName: $0.servingName.isEmpty ? nil : $0.servingName)
        }
        backup.meals = try context.fetch(FetchDescriptor<Meal>(sortBy: [SortDescriptor(\.dayKey)])).map { m in
            .init(id: m.id, name: m.name, order: m.order, day: m.day, entries: m.orderedEntries.map {
                .init(name: $0.name, amount: $0.amount, unit: $0.unit, macros: $0.macros, loggedAt: $0.loggedAt, productID: $0.product?.id,
                      id: $0.id, unknown: $0.unknownRaw)
            }, dayKey: m.dayKey)
        }
        backup.plan = try context.fetch(FetchDescriptor<PlanDay>(sortBy: [SortDescriptor(\.order)])).map { .init(id: $0.id, name: $0.name, order: $0.order, createdAt: $0.createdAt, targets: $0.record.targets) }
        backup.plannedWorkouts = try context.fetch(FetchDescriptor<PlanSession>()).map { .init(workoutID: $0.workoutID, dayID: $0.dayID, dayName: $0.dayName, targets: $0.record.targets) }
        return backup
    }

    // MARK: Opening

    /// Decrypts and checks a whole backup without touching the database. Old readable backups need no password.
    static func open(_ data: Data, password: String) throws -> OpenedBackup {
        guard BackupFile.isEncrypted(data) else {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            struct Version: Decodable { var version: Int }
            guard let version = try? decoder.decode(Version.self, from: data) else { throw BackupError.unreadable }
            guard version.version <= 1 else { throw BackupError.newerVersion }
            guard let backup = try? decoder.decode(Backup.self, from: data) else { throw BackupError.damaged }
            try validate(backup, parts: 0)
            return OpenedBackup(content: backup, reader: nil)
        }
        let reader = try BackupReader(data: data, password: password)
        try reader.verify()
        guard let backup = try? JSONDecoder().decode(Backup.self, from: reader.part(reader.header.parts - 1)) else { throw BackupError.damaged }
        guard backup.version <= Backup.currentVersion else { throw BackupError.newerVersion }
        try validate(backup, parts: reader.header.parts)
        return OpenedBackup(content: backup, reader: reader)
    }

    /// Finds values that FORGE itself can't have written.
    private static func validate(_ backup: Backup, parts: Int) throws {
        func check(_ isRight: Bool, _ what: String) throws { if !isRight { throw BackupError.invalid(what) } }
        func isAmount(_ value: Double) -> Bool { value.isFinite && value >= 0 && value < 1e7 }
        func isMacros(_ m: Macros) -> Bool { [m.kcal, m.protein, m.carbs, m.fat, m.fiber].allSatisfy(isAmount) }
        for w in backup.workouts {
            try check(w.endedAt.map { $0 >= w.startedAt } ?? true, "czas treningu")
            for set in w.items.flatMap(\.sets) { try check(isAmount(set.weightKg) && (0...1_000_000).contains(set.reps) && (0...1_000_000).contains(set.seconds) && isAmount(set.distance ?? 0), "serie") }
        }
        for e in backup.exercises { try check(!e.slug.isEmpty && isAmount(e.bodyweightFraction), "ćwiczenia") }
        for m in backup.measurements { try check(isAmount(m.value), "pomiary") }
        for s in backup.supplements { try check(isAmount(s.dose) && (0..<1440).contains(s.reminderMinute) && s.logs.allSatisfy { isAmount($0.dose) }, "suplementy") }
        for p in backup.products { try check(isMacros(p.per100) && isAmount(p.lastAmount) && isAmount(p.serving ?? 0), "produkty") }
        for m in backup.meals {
            try check(m.dayKey.map { $0 == 0 || DayKey.date(from: $0) != nil } ?? true, "dni posiłków")
            try check(m.entries.allSatisfy { isAmount($0.amount) && isMacros($0.macros) }, "posiłki")
        }
        for t in (backup.plan ?? []).flatMap(\.targets) + (backup.plannedWorkouts ?? []).flatMap(\.targets) {
            try check((1...100).contains(t.sets) && (1...100_000).contains(t.low) && (t.low...100_000).contains(t.high), "plan treningowy")
        }
        for part in (backup.photos ?? []).compactMap(\.part) + backup.exercises.compactMap(\.imagePart) { try check((0..<parts).contains(part), "zdjęcia") }
    }

    // MARK: Restoring

    /// Adds what is missing. What is already on the phone wins and is never removed.
    /// Everything goes into one save: if anything fails, the database stays as it was.
    @discardableResult
    func restore(_ backup: OpenedBackup, replacingProfile: Bool) throws -> RestoreSummary {
        // Typing that isn't saved yet must survive a rollback.
        try context.save()
        do {
            let summary = try merge(backup, replacingProfile: replacingProfile)
            try context.save()
            return summary
        } catch {
            context.rollback()
            throw error
        }
    }

    private func merge(_ opened: OpenedBackup, replacingProfile: Bool) throws -> RestoreSummary {
        let backup = opened.content
        var summary = RestoreSummary()
        if replacingProfile, let p = backup.profile {
            let profile = try context.fetch(FetchDescriptor<UserProfile>()).first ?? UserProfile()
            if profile.modelContext == nil { context.insert(profile) }
            profile.name = p.name
            profile.birthDate = p.birthDate
            profile.heightCm = p.heightCm
            profile.sexRaw = p.sex
            profile.goalRaw = p.goal
            profile.activityRaw = p.activity
            profile.weeklyWorkoutGoal = p.weeklyWorkoutGoal
            profile.targets = p.targets
        }
        try mergeWorkouts(opened, &summary)
        try mergePlan(backup)
        try mergeMeasurements(backup, &summary)
        try mergeSupplements(backup, &summary)
        try mergeFood(backup, &summary)
        try mergePhotos(opened, &summary)
        return summary
    }

    private func mergeWorkouts(_ opened: OpenedBackup, _ summary: inout RestoreSummary) throws {
        let backup = opened.content
        var exercises = Dictionary(try context.fetch(FetchDescriptor<Exercise>()).map { ($0.slug, $0) }, uniquingKeysWith: { a, _ in a })
        for e in backup.exercises {
            if let existing = exercises[e.slug] {
                if existing.isCustom, existing.imageData == nil { existing.imageData = try opened.image(e.imagePart) }
                continue
            }
            let exercise = Exercise(slug: e.slug, name: e.name)
            context.insert(exercise)
            exercise.isCustom = true
            exercise.categoryRaw = e.category
            exercise.equipmentRaw = e.equipment
            exercise.kindRaw = e.kind
            exercise.difficultyRaw = e.difficulty
            exercise.isPerSide = e.isPerSide
            exercise.bodyweightFraction = e.bodyweightFraction
            exercise.isArchived = e.isArchived
            exercise.instructions = e.instructions
            exercise.createdAt = e.createdAt ?? .now
            exercise.imageData = try opened.image(e.imagePart)
            exercise.setInvolvements(e.muscles, in: context)
            exercises[e.slug] = exercise
            summary.exercises += 1
        }
        for slug in backup.favoriteExercises ?? [] { exercises[slug]?.isFavorite = true }

        let present = try context.fetch(FetchDescriptor<Workout>())
        var known = Set(present.map(\.id))
        let hasRunning = present.contains { $0.endedAt == nil }
        for w in backup.workouts where known.insert(w.id).inserted {
            let workout = Workout(name: w.name, startedAt: w.startedAt)
            // Only one workout can run. A second one ends at its last set.
            let end = w.endedAt ?? (hasRunning ? w.items.flatMap(\.sets).compactMap(\.completedAt).max() ?? w.startedAt : nil)
            let items = w.endedAt == nil && end != nil ? w.items.filter { $0.sets.contains { $0.isCompleted != false } } : w.items
            if end != nil, w.endedAt == nil, items.isEmpty { continue }
            context.insert(workout)
            workout.id = w.id
            workout.endedAt = end
            workout.notes = w.notes
            workout.sourceRaw = w.source
            workout.bodyweightKg = w.bodyweightKg
            for (order, i) in items.enumerated() {
                let exercise = exercises[i.slug] ?? unknownExercise(i)
                exercises[i.slug] = exercise
                let item = WorkoutExercise(exercise: exercise, order: order, restSeconds: i.restSeconds)
                context.insert(item)
                item.workout = workout
                item.exerciseSlug = i.slug
                item.exerciseName = i.name
                item.kindRaw = i.kind
                item.isPerSide = i.isPerSide
                item.bodyweightFraction = i.bodyweightFraction
                item.notes = i.notes
                // An old backup doesn't say, so the exercise as it is now has to do.
                if let muscles = i.muscles { item.musclesRaw = muscles }
                item.variant = i.variant ?? ""
                for (n, s) in i.sets.filter({ end == nil || $0.isCompleted != false }).enumerated() {
                    let set = WorkoutSet(order: n, weightKg: s.weightKg, reps: s.reps, seconds: s.seconds, isWarmup: s.isWarmup, distanceMeters: s.distance)
                    context.insert(set)
                    set.item = item
                    set.rpe = s.rpe
                    set.isCompleted = s.isCompleted ?? true
                    set.completedAt = s.completedAt
                    set.restedSeconds = s.restedSeconds
                }
            }
            summary.workouts += 1
        }
    }

    private func mergePlan(_ backup: Backup) throws {
        let present = try context.fetch(FetchDescriptor<PlanDay>()), known = Set(present.map(\.id))
        var order = (present.map(\.order).max() ?? -1) + 1
        for d in (backup.plan ?? []).sorted(by: { $0.order < $1.order }) where !known.contains(d.id) {
            let day = PlanDay(name: d.name, order: order)
            order += 1
            context.insert(day)
            (day.id, day.createdAt) = (d.id, d.createdAt)
            for (n, target) in d.targets.enumerated() {
                let item = PlanItem(target, order: n)
                context.insert(item)
                item.day = day
            }
        }
        var linked = Set(try context.fetch(FetchDescriptor<PlanSession>()).map(\.workoutID))
        let workouts = Set(try context.fetch(FetchDescriptor<Workout>()).map(\.id))
        for p in backup.plannedWorkouts ?? [] where workouts.contains(p.workoutID) && linked.insert(p.workoutID).inserted {
            context.insert(PlanSession(workoutID: p.workoutID, PlannedSession(dayID: p.dayID, dayName: p.dayName, targets: p.targets)))
        }
    }

    /// An exercise that this version doesn't have. Hidden in the library, but the history needs it.
    private func unknownExercise(_ item: Backup.Item) -> Exercise {
        let exercise = Exercise(slug: item.slug, name: item.name)
        context.insert(exercise)
        exercise.isCustom = true
        exercise.isArchived = true
        exercise.kindRaw = item.kind
        exercise.isPerSide = item.isPerSide
        exercise.bodyweightFraction = item.bodyweightFraction
        return exercise
    }

    private func mergeMeasurements(_ backup: Backup, _ summary: inout RestoreSummary) throws {
        let present = try context.fetch(FetchDescriptor<BodyMeasurement>(predicate: #Predicate { $0.healthUUID == nil }))
        let known = Set(present.map(\.id))
        // FORGE keeps one value per day and kind.
        let days = Set(present.map { "\($0.kindRaw) \(DayKey.key(for: $0.date))" })
        for m in backup.measurements where !known.contains(m.id) && !days.contains("\(m.kind) \(DayKey.key(for: m.date))") {
            guard let kind = MeasurementKind(rawValue: m.kind) else { continue }
            let item = BodyMeasurement(kind: kind, value: m.value, date: m.date)
            context.insert(item)
            item.id = m.id
            summary.measurements += 1
        }
    }

    private func mergeSupplements(_ backup: Backup, _ summary: inout RestoreSummary) throws {
        let present = Dictionary(try context.fetch(FetchDescriptor<Supplement>()).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for s in backup.supplements {
            let item = present[s.id] ?? Supplement(name: s.name, dose: s.dose, unit: s.unit)
            if present[s.id] == nil {
                context.insert(item)
                item.id = s.id
                item.remindersOn = s.remindersOn
                item.reminderMinute = s.reminderMinute
                item.isArchived = s.isArchived
                item.createdAt = s.createdAt
                summary.supplements += 1
            }
            // One dose per day.
            var days = Set((item.logs ?? []).map { DayKey.key(for: $0.takenAt) })
            for l in s.logs where days.insert(DayKey.key(for: l.takenAt)).inserted {
                let log = SupplementLog(takenAt: l.takenAt, dose: l.dose)
                context.insert(log)
                log.supplement = item
            }
        }
    }

    private func mergeFood(_ backup: Backup, _ summary: inout RestoreSummary) throws {
        var products = Dictionary(try context.fetch(FetchDescriptor<FoodProduct>()).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let codes = Dictionary(products.values.compactMap { p in p.barcode.map { ($0, p) } }, uniquingKeysWith: { a, _ in a })
        for p in backup.products where products[p.id] == nil {
            if let same = p.barcode.flatMap({ codes[$0] }) {
                products[p.id] = same
                continue
            }
            let item = FoodProduct(name: p.name, per100: p.per100, isLiquid: p.isLiquid)
            context.insert(item)
            item.id = p.id
            item.brand = p.brand
            item.barcode = p.barcode
            item.isFavorite = p.isFavorite
            item.lastAmount = p.lastAmount
            item.sourceRaw = p.source ?? item.sourceRaw
            item.useCount = p.useCount ?? 0
            item.lastUsedAt = p.lastUsedAt ?? backup.exportedAt
            item.unknownRaw = p.unknown ?? legacyUnknown
            item.serving = p.serving ?? 0
            item.servingName = p.servingName ?? ""
            products[p.id] = item
            summary.products += 1
        }

        let present = try context.fetch(FetchDescriptor<Meal>())
        var byID = Dictionary(present.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var byDay = Dictionary(present.map { ("\($0.dayKey) \($0.name)", $0) }, uniquingKeysWith: { a, _ in a })
        for m in backup.meals {
            let key = m.dayKey.flatMap { $0 > 0 ? $0 : nil } ?? DayKey.key(forStoredMidnight: m.day)
            let meal: Meal
            if let existing = byID[m.id] ?? byDay["\(key) \(m.name)"] { meal = existing } else {
                meal = Meal(name: m.name, order: m.order, day: DayKey.date(from: key) ?? m.day)
                context.insert(meal)
                meal.id = m.id
                meal.dayKey = key
                byID[m.id] = meal
                byDay["\(key) \(m.name)"] = meal
                summary.meals += 1
            }
            // Counted, because the same thing can be eaten twice within a second of an old, rounded time.
            var here = (meal.entries ?? []).map { ($0.id, $0.name, $0.amount, $0.loggedAt) }
            for e in m.entries {
                if let match = here.firstIndex(where: { $0.0 == e.id || (e.id == nil && $0.1 == e.name && $0.2 == e.amount && abs($0.3.timeIntervalSince(e.loggedAt)) < 1) }) {
                    here.remove(at: match)
                    continue
                }
                let entry = FoodEntry(name: e.name, amount: e.amount, unit: e.unit, macros: e.macros)
                context.insert(entry)
                entry.id = e.id ?? UUID()
                entry.unknownRaw = e.unknown ?? legacyUnknown
                entry.loggedAt = e.loggedAt
                entry.meal = meal
                entry.product = e.productID.flatMap { products[$0] }
            }
        }
    }

    private func mergePhotos(_ opened: OpenedBackup, _ summary: inout RestoreSummary) throws {
        let present = Dictionary(try context.fetch(FetchDescriptor<ProgressPhoto>()).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for p in opened.content.photos ?? [] {
            if let existing = present[p.id] {
                if existing.imageData == nil { existing.imageData = try opened.image(p.part) }
                continue
            }
            let image = try opened.image(p.part)
            let photo = ProgressPhoto(date: p.date, imageData: image)
            context.insert(photo)
            photo.id = p.id
            photo.poseRaw = p.pose
            photo.note = p.note
            summary.photos += 1
            if image == nil { summary.photosWithoutPicture += 1 }
        }
    }
}
