import CoreTransferable
import Foundation
import SwiftData
import UniformTypeIdentifiers
import ForgeCore

/// The user's data as a readable JSON file. Restoring only adds what is missing, so it can't create duplicates.
struct Backup: Codable {
    struct Profile: Codable {
        var name: String, birthDate: Date?, heightCm: Double, sex: String, goal: String, activity: String
        var weeklyWorkoutGoal: Int, targets: Macros
    }
    struct CustomExercise: Codable {
        var slug: String, name: String, category: String, equipment: String, kind: String, difficulty: String
        var isPerSide: Bool, bodyweightFraction: Double, isArchived: Bool, instructions: [String], muscles: [MuscleInvolvement]
    }
    struct SetItem: Codable { var weightKg: Double, reps: Int, seconds: Int, rpe: Double?, isWarmup: Bool, completedAt: Date?, restedSeconds: Int? }
    struct Item: Codable {
        var slug: String, name: String, kind: String, isPerSide: Bool, bodyweightFraction: Double, notes: String, restSeconds: Int, sets: [SetItem]
    }
    struct Session: Codable { var id: UUID, name: String, startedAt: Date, endedAt: Date, notes: String, source: String, bodyweightKg: Double?, items: [Item] }
    struct Measurement: Codable { var id: UUID, kind: String, value: Double, date: Date }
    struct Intake: Codable { var takenAt: Date, dose: Double }
    struct SupplementItem: Codable {
        var id: UUID, name: String, dose: Double, unit: String, remindersOn: Bool, reminderMinute: Int, isArchived: Bool, createdAt: Date, logs: [Intake]
    }
    struct Product: Codable { var id: UUID, name: String, brand: String, barcode: String?, isLiquid: Bool, per100: Macros, isFavorite: Bool, lastAmount: Double }
    struct Entry: Codable { var name: String, amount: Double, unit: String, macros: Macros, loggedAt: Date, productID: UUID? }
    struct MealItem: Codable { var id: UUID, name: String, order: Int, day: Date, entries: [Entry] }

    var version = 1
    var exportedAt = Date.now
    var profile: Profile?
    var exercises: [CustomExercise] = []
    var workouts: [Session] = []
    var measurements: [Measurement] = []
    var supplements: [SupplementItem] = []
    var products: [Product] = []
    var meals: [MealItem] = []
}

/// Wraps generated file contents for the share sheet.
struct ExportFile: Transferable {
    let name: String
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .data) { file in
            let url = FileManager.default.temporaryDirectory.appending(path: file.name)
            try file.data.write(to: url, options: [.atomic, .completeFileProtection])
            return SentTransferredFile(url)
        }
    }
}

enum BackupError: LocalizedError {
    case unreadable, newerVersion
    var errorDescription: String? {
        switch self {
        case .unreadable: "To nie jest kopia danych FORGE albo plik jest uszkodzony."
        case .newerVersion: "Ta kopia pochodzi z nowszej wersji FORGE. Zaktualizuj aplikację."
        }
    }
}

@MainActor
struct BackupService {
    let context: ModelContext

    func json() throws -> ExportFile {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return ExportFile(name: "FORGE \(stamp).json", data: try encoder.encode(export()))
    }

    func csv() throws -> ExportFile {
        var lines = ["data,trening,cwiczenie,seria,rozgrzewka,ciezar_kg,powtorzenia,sekundy,rpe"]
        for workout in try finishedWorkouts() {
            for item in workout.orderedItems {
                for (n, set) in item.orderedSets.enumerated() {
                    lines.append([workout.startedAt.ISO8601Format(), quoted(workout.name), quoted(item.exerciseName), "\(n + 1)", set.isWarmup ? "tak" : "nie",
                                  "\(set.weightKg)", "\(set.reps)", "\(set.seconds)", set.rpe.map { "\($0)" } ?? ""].joined(separator: ","))
                }
            }
        }
        return ExportFile(name: "FORGE treningi \(stamp).csv", data: Data(("\u{FEFF}" + lines.joined(separator: "\n")).utf8))
    }

    private var stamp: String { Date.now.formatted(.iso8601.year().month().day()) }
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
                  isPerSide: $0.isPerSide, bodyweightFraction: $0.bodyweightFraction, isArchived: $0.isArchived, instructions: $0.instructions, muscles: $0.involvements)
        }
        backup.workouts = try finishedWorkouts().map { w in
            .init(id: w.id, name: w.name, startedAt: w.startedAt, endedAt: w.endedAt ?? w.startedAt, notes: w.notes, source: w.sourceRaw, bodyweightKg: w.bodyweightKg,
                  items: w.orderedItems.map { i in
                      .init(slug: i.exerciseSlug, name: i.exerciseName, kind: i.kindRaw, isPerSide: i.isPerSide, bodyweightFraction: i.bodyweightFraction, notes: i.notes,
                            restSeconds: i.restSeconds, sets: i.orderedSets.map {
                                .init(weightKg: $0.weightKg, reps: $0.reps, seconds: $0.seconds, rpe: $0.rpe, isWarmup: $0.isWarmup, completedAt: $0.completedAt, restedSeconds: $0.restedSeconds)
                            })
                  })
        }
        backup.measurements = try context.fetch(FetchDescriptor<BodyMeasurement>(predicate: #Predicate { $0.healthUUID == nil }, sortBy: [SortDescriptor(\.date)])).map { .init(id: $0.id, kind: $0.kindRaw, value: $0.value, date: $0.date) }
        backup.supplements = try context.fetch(FetchDescriptor<Supplement>()).map { s in
            .init(id: s.id, name: s.name, dose: s.dose, unit: s.unit, remindersOn: s.remindersOn, reminderMinute: s.reminderMinute, isArchived: s.isArchived,
                  createdAt: s.createdAt, logs: (s.logs ?? []).map { .init(takenAt: $0.takenAt, dose: $0.dose) })
        }
        backup.products = try context.fetch(FetchDescriptor<FoodProduct>()).map {
            .init(id: $0.id, name: $0.name, brand: $0.brand, barcode: $0.barcode, isLiquid: $0.isLiquid, per100: $0.per100, isFavorite: $0.isFavorite, lastAmount: $0.lastAmount)
        }
        backup.meals = try context.fetch(FetchDescriptor<Meal>(sortBy: [SortDescriptor(\.day)])).map { m in
            .init(id: m.id, name: m.name, order: m.order, day: m.day, entries: m.orderedEntries.map {
                .init(name: $0.name, amount: $0.amount, unit: $0.unit, macros: $0.macros, loggedAt: $0.loggedAt, productID: $0.product?.id)
            })
        }
        return backup
    }

    /// Returns how many workouts were added.
    @discardableResult
    func restore(_ data: Data) throws -> Int {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let backup = try? decoder.decode(Backup.self, from: data) else { throw BackupError.unreadable }
        guard backup.version <= 1 else { throw BackupError.newerVersion }
        do {
            let added = try merge(backup)
            try context.save()
            return added
        } catch {
            context.rollback()
            throw error
        }
    }

    private func merge(_ backup: Backup) throws -> Int {
        if let p = backup.profile, let profile = try context.fetch(FetchDescriptor<UserProfile>()).first, profile.heightCm == 0 {
            profile.name = p.name
            profile.birthDate = p.birthDate
            profile.heightCm = p.heightCm
            profile.sexRaw = p.sex
            profile.goalRaw = p.goal
            profile.activityRaw = p.activity
            profile.weeklyWorkoutGoal = p.weeklyWorkoutGoal
            profile.targets = p.targets
        }
        var exercises = Dictionary(try context.fetch(FetchDescriptor<Exercise>()).map { ($0.slug, $0) }, uniquingKeysWith: { a, _ in a })
        for e in backup.exercises where exercises[e.slug] == nil {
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
            exercise.setInvolvements(e.muscles, in: context)
            exercises[e.slug] = exercise
        }
        let known = Set(try context.fetch(FetchDescriptor<Workout>()).map(\.id))
        let newWorkouts = backup.workouts.filter { !known.contains($0.id) }
        for w in newWorkouts {
            let workout = Workout(name: w.name, startedAt: w.startedAt)
            context.insert(workout)
            workout.id = w.id
            workout.endedAt = w.endedAt
            workout.notes = w.notes
            workout.sourceRaw = w.source
            workout.bodyweightKg = w.bodyweightKg
            for (order, i) in w.items.enumerated() {
                let item = WorkoutExercise(exercise: exercises[i.slug] ?? Exercise(slug: i.slug, name: i.name), order: order, restSeconds: i.restSeconds)
                context.insert(item)
                item.workout = workout
                item.exerciseName = i.name
                item.kindRaw = i.kind
                item.isPerSide = i.isPerSide
                item.bodyweightFraction = i.bodyweightFraction
                item.notes = i.notes
                for (n, s) in i.sets.enumerated() {
                    let set = WorkoutSet(order: n, weightKg: s.weightKg, reps: s.reps, seconds: s.seconds, isWarmup: s.isWarmup)
                    context.insert(set)
                    set.item = item
                    set.rpe = s.rpe
                    set.isCompleted = true
                    set.completedAt = s.completedAt
                    set.restedSeconds = s.restedSeconds
                }
            }
        }
        let measured = Set(try context.fetch(FetchDescriptor<BodyMeasurement>()).map(\.id))
        for m in backup.measurements where !measured.contains(m.id) {
            guard let kind = MeasurementKind(rawValue: m.kind) else { continue }
            let item = BodyMeasurement(kind: kind, value: m.value, date: m.date)
            item.id = m.id
            context.insert(item)
        }
        let supplements = Set(try context.fetch(FetchDescriptor<Supplement>()).map(\.id))
        for s in backup.supplements where !supplements.contains(s.id) {
            let item = Supplement(name: s.name, dose: s.dose, unit: s.unit)
            context.insert(item)
            item.id = s.id
            item.remindersOn = s.remindersOn
            item.reminderMinute = s.reminderMinute
            item.isArchived = s.isArchived
            item.createdAt = s.createdAt
            for l in s.logs {
                let log = SupplementLog(takenAt: l.takenAt, dose: l.dose)
                context.insert(log)
                log.supplement = item
            }
        }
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
            products[p.id] = item
        }
        let meals = Set(try context.fetch(FetchDescriptor<Meal>()).map(\.id))
        for m in backup.meals where !meals.contains(m.id) {
            let meal = Meal(name: m.name, order: m.order, day: Calendar.current.startOfDay(for: m.day))
            context.insert(meal)
            meal.id = m.id
            for e in m.entries {
                let entry = FoodEntry(name: e.name, amount: e.amount, unit: e.unit, macros: e.macros)
                context.insert(entry)
                entry.loggedAt = e.loggedAt
                entry.meal = meal
                entry.product = e.productID.flatMap { products[$0] }
            }
        }
        return newWorkouts.count
    }
}
