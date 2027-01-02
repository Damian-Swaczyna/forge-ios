#if DEBUG
import Foundation
import SwiftData
import UIKit
import ForgeCore

/// Test-only launch modes. Compiled out of release builds, so sample data can never reach a real user.
///   -forgeTest           separate database and settings
///   -forgeTestReset      start from an empty database
///   -forgeTestSample     fill it with ten weeks of sample training
///   -forgeTestFood       answer product lookups from the phone instead of the internet
///   -forgeTestActivity   show the countdown on the lock screen
///   -forgeTestGoal       set the weekly goal so that the next workout reaches it
///   -forgeTestLock       a stand-in for Face ID: refuses every first try, accepts the second
///   -forgeTestMore       a lift that stands still, a second machine and two friends in the crew
///   -forgeTestHeavy      one more workout with the big barbell lifts
///   -forgeTestLighter    a lighter week that has just started
///   -forgeTestCamera     a grey picture instead of the camera; a tap on it reads a code
///   -forgeTestImport     a Strong file instead of the file picker
///   -forgeTestScreenshots  three read screenshots instead of the photo picker
///   -forgeTestHealth     write sample data to the simulator's Apple Health when it is connected
@MainActor
enum UITestSupport {
    static func services() throws -> AppServices? {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("-forgeTest") else { return nil }
        let folder = URL.temporaryDirectory.appending(path: "forge-test")
        let suite = "forge.test"
        if arguments.contains("-forgeTestReset") {
            try? FileManager.default.removeItem(at: folder)
            UserDefaults.standard.removePersistentDomain(forName: suite)
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let settings = AppSettings(defaults: UserDefaults(suiteName: suite) ?? .standard)
        let container = try Database.container(url: folder.appending(path: "forge.store"))
        if arguments.contains("-forgeTestSample") {
            try SeedService.syncCatalog(container.mainContext)
            // The extra workouts end today, so the sample ones must not come after them.
            try addSample(container.mainContext, before: arguments.contains("-forgeTestMore") ? Calendar.current.startOfDay(for: .now) : .now)
        }
        var reader = HealthKitReader()
        if arguments.contains("-forgeTestHealth") {
            let last = try container.mainContext.fetch(FetchDescriptor<Workout>(sortBy: [SortDescriptor(\.startedAt, order: .reverse)])).first
            reader = HealthTestData.reader(session: last.flatMap { w in w.endedAt.map { DateInterval(start: w.startedAt, end: $0) } })
        }
        var services = try AppServices(container: container, settings: settings, health: reader, inbox: HealthInbox(file: folder.appending(path: "zdrowie.json")), owner: arguments.contains("-forgeTestLock") ? TestOwner() : SystemOwnerCheck())
        if arguments.contains("-forgeTestActivity") { services.restActivity.start() }
        if arguments.contains("-forgeTestShortcut") { answerLikeShortcut(services.health) }
        if arguments.contains("-forgeTestFood") { services.foodCatalog = TestCatalog() }
        if arguments.contains("-forgeTestSample") {
            settings.update {
                $0.didOnboard = true
                $0.lastBackup = .now
                $0.theme = arguments.contains("-forgeTestLight") ? .light : .dark
            }
            if arguments.contains("-forgeTestLighter") { settings.update { $0.lighterWeek = .now } }
            if arguments.contains("-forgeTestHeavy") { try addHeavy(container.mainContext) }
            if arguments.contains("-forgeTestMore") { try addMore(container.mainContext, settings) }
            services.workouts.rebuildHistory()
        }
        if arguments.contains("-forgeTestGoal"), let profile = try container.mainContext.fetch(FetchDescriptor<UserProfile>()).first,
           let week = Calendar.current.dateInterval(of: .weekOfYear, for: .now) {
            profile.weeklyWorkoutGoal = services.workouts.sessions.filter { week.contains($0.date) }.count + 1
            try container.mainContext.save()
        }
        return services
    }

    /// Stands in for the Shortcuts app: sends back the code with two weeks of numbers.
    private static func answerLikeShortcut(_ health: HealthSync) {
        health.open = { [weak health] link in
            let code = URLComponents(url: link, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "text" }?.value
            let calendar = Calendar.current, dates = ISO8601DateFormatter()
            var lines: [String] = []
            for back in 0..<14 {
                guard let day = calendar.date(byAdding: .day, value: -back, to: calendar.startOfDay(for: .now)) else { continue }
                let start = dates.string(from: day), wave = Double((back * 37) % 11)
                lines.append("steps|\(start)|\(start)|\(6200 + wave * 510)|count")
                lines.append("activeEnergy|\(start)|\(start)|\(320 + wave * 31)|kcal")
                lines.append("distance|\(start)|\(start)|\(4.3 + wave * 0.36)|km")
            }
            var answer = URLComponents(string: "forge://zdrowie")
            answer?.queryItems = [.init(name: "k", value: code), .init(name: "d", value: lines.joined(separator: "\n"))]
            if let url = answer?.url { Task { await health?.receive(url) } }
            return true
        }
    }

    /// Three screenshots: a run, the same run from another app, and a ride without an hour.
    static var screenshots: [WorkoutScreenshot]? {
        guard ProcessInfo.processInfo.arguments.contains("-forgeTestScreenshots") else { return nil }
        let day = Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now, text = day.formatted(.dateTime.day(.twoDigits).month(.twoDigits).year().locale(Locale(identifier: "pl_PL")))
        func read(_ lines: [(String, Double, Double)]) -> WorkoutScreenshot { WorkoutScreenshot(lines: lines.map { .init($0.0, x: $0.1, y: $0.2) }, now: .now) }
        return [
            read([(text, 0.4, 0.06), ("Bieg na zewnątrz", 0.3, 0.14), ("7:05-7:35", 0.3, 0.17), ("Czas treningu", 0.05, 0.3), ("0:28:14", 0.05, 0.33), ("Dystans", 0.05, 0.38), ("4,10KM", 0.05, 0.41),
                  ("Kalorie aktywne", 0.55, 0.38), ("312KCAL", 0.55, 0.41)]),
            read([("Poranny bieg", 0.1, 0.1), ("\(text) 7:06", 0.1, 0.13), ("Dystans", 0.1, 0.2), ("4,12 km", 0.1, 0.23), ("Czas ruchu", 0.1, 0.3), ("28:10", 0.1, 0.33), ("Śr. tętno", 0.5, 0.4), ("148 bpm", 0.5, 0.43)]),
            read([("Rower stacjonarny", 0.1, 0.1), (text, 0.1, 0.13), ("32 min", 0.1, 0.3), ("210 kcal", 0.1, 0.4)])
        ]
    }
    static let showsTestCamera = ProcessInfo.processInfo.arguments.contains("-forgeTestCamera")
    static let importFile: String? = ProcessInfo.processInfo.arguments.contains("-forgeTestImport") ? """
    Date,Workout Name,Duration,Exercise Name,Set Order,Weight,Reps,Distance,Seconds,Notes,Workout Notes,RPE
    2026-03-02 17:30:00,"Push",52m,"Bench Press (Barbell)",1,60,8,0,0,"","",
    2026-03-02 17:30:00,"Push",52m,"Bench Press (Barbell)",2,60,7,0,0,"","",
    2026-03-02 17:30:00,"Push",52m,"My Curl Thing",1,12.5,12,0,0,"","",
    2026-03-05 18:00:00,"Pull",48m,"Lat Pulldown (Cable)",1,50,10,0,0,"","",8
    2026-03-05 18:00:00,"Pull",48m,"Lat Pulldown (Cable)",2,50,9,0,0,"","",
    2026-03-09 17:45:00,"Nogi",61m,"Leg Press",1,120,10,0,0,"","",
    """ : nil

    static func addHeavy(_ context: ModelContext) throws {
        let workout = Workout(name: "Sztanga", startedAt: .now.addingTimeInterval(-9000))
        context.insert(workout)
        workout.endedAt = .now.addingTimeInterval(-6000)
        let exercises = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Exercise>()).map { ($0.slug, $0) })
        for (order, line) in [("barbell-bench-press", 80.0), ("back-squat", 100), ("deadlift", 140)].enumerated() {
            guard let exercise = exercises[line.0] else { continue }
            let item = WorkoutExercise(exercise: exercise, order: order, restSeconds: 120)
            context.insert(item)
            item.workout = workout
            let set = WorkoutSet(order: 0, weightKg: line.1, reps: 6)
            context.insert(set)
            (set.item, set.isCompleted) = (item, true)
        }
        try context.save()
    }

    /// Bench press that stands still with short rests, a second leg extension, and two friends.
    static func addMore(_ context: ModelContext, _ settings: AppSettings) throws {
        let calendar = Calendar.current
        let exercises = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Exercise>()).map { ($0.slug, $0) })
        for (n, back) in [28, 24, 20, 16, 12, 8, 4, 0].enumerated() {
            guard let start = calendar.date(byAdding: .day, value: -back, to: .now.addingTimeInterval(-10_800)), let bench = exercises["barbell-bench-press"], let press = exercises["leg-extension"] else { continue }
            let workout = Workout(name: "Rano", startedAt: start)
            context.insert(workout)
            workout.endedAt = start.addingTimeInterval(2400)
            // The older half on one machine, the newer half on the other.
            for (order, plan) in [(bench, 60.0, [10, 8, 6], ""), (press, n < 4 ? 30 : 45, [10, 10, 10], n < 4 ? "Hammer Strength" : "Technogym")].enumerated() {
                let item = WorkoutExercise(exercise: plan.0, order: order, restSeconds: 60)
                context.insert(item)
                item.variant = plan.3
                for (s, reps) in plan.2.enumerated() {
                    let set = WorkoutSet(order: s, weightKg: plan.1, reps: reps)
                    context.insert(set)
                    (set.isCompleted, set.restedSeconds) = (true, s == 0 ? nil : 65)
                    set.item = item
                }
                item.workout = workout
            }
        }
        try context.save()
        let week = CrewWeek.key(calendar.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now, calendar)
        for (name, done, goal, muscles) in [("Ola", 2, 2, ["chest": 1.0, "lats": 1, "quads": 0.6, "glutes": 1, "hamstrings": 0.6, "biceps": 0.6, "triceps": 0.6]), ("Kuba", 1, 3, ["chest": 1.0, "biceps": 1, "triceps": 0.6])] {
            var friend = CrewWeek(person: UUID(), name: name, sessions: [], goal: goal, weeklyTarget: 10, now: .now)
            (friend.week, friend.done, friend.muscles) = (week, done, muscles)
            _ = settings.addCrew(friend)
        }
    }

    static func addSample(_ context: ModelContext, before end: Date = .now) throws {
        let calendar = Calendar.current
        let exercises = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Exercise>()).map { ($0.slug, $0) })
        let plans: [(String, [(String, Double, Int)])] = [
            ("Push", [("machine-chest-press", 50, 10), ("dumbbell-shoulder-press", 16, 10), ("lateral-raise", 8, 12), ("triceps-pushdown", 22.5, 12)]),
            ("Pull", [("lat-pulldown", 52.5, 10), ("seated-cable-row", 47.5, 10), ("face-pull", 17.5, 12), ("hammer-curl", 12, 10)]),
            ("Nogi", [("leg-press", 120, 10), ("leg-curl", 40, 12), ("standing-calf-raise", 60, 12), ("crunch", 0, 15)]),
        ]
        let monday = calendar.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        for week in 0..<10 {
            for (n, plan) in plans.enumerated() {
                guard let day = calendar.date(byAdding: .day, value: -7 * (9 - week) + n * 2, to: monday),
                      let start = calendar.date(bySettingHour: 17, minute: 30, second: 0, of: day), start < end else { continue }
                let workout = Workout(name: plan.0, startedAt: start)
                context.insert(workout)
                workout.endedAt = start.addingTimeInterval(3480)
                for (order, line) in plan.1.enumerated() {
                    guard let exercise = exercises[line.0] else { continue }
                    let item = WorkoutExercise(exercise: exercise, order: order, restSeconds: 90)
                    context.insert(item)
                    item.workout = workout
                    for s in 0..<3 {
                        let weight = line.1 == 0 ? 0 : line.1 + Double(week / 2) * 2.5
                        let set = WorkoutSet(order: s, weightKg: weight, reps: line.2 + (week % 2) - (s == 2 ? 1 : 0))
                        context.insert(set)
                        set.item = item
                        set.isCompleted = true
                    }
                }
            }
        }
        for day in stride(from: 70, through: 0, by: -2) {
            guard let date = calendar.date(byAdding: .day, value: -day, to: .now) else { continue }
            let wave = Double((day * 7) % 5) * 0.15 - 0.3
            context.insert(BodyMeasurement(kind: .weight, value: ((84 - Double(70 - day) * 0.03 + wave) * 10).rounded() / 10, date: date))
            if day % 14 == 0 { context.insert(BodyMeasurement(kind: .bodyFat, value: 21 - Double(70 - day) * 0.03, date: date)) }
            if day % 14 == 0 { context.insert(BodyMeasurement(kind: .waist, value: 88 - Double(70 - day) * 0.04, date: date)) }
        }
        for (back, hue) in [(56, 0.55), (28, 0.3), (0, 0.1)] {
            // A plain drawn shape. No real person is used in tests.
            let picture = UIGraphicsImageRenderer(size: CGSize(width: 600, height: 800)).jpegData(withCompressionQuality: 0.8) { drawing in
                UIColor(hue: hue, saturation: 0.35, brightness: 0.35, alpha: 1).setFill()
                drawing.fill(CGRect(x: 0, y: 0, width: 600, height: 800))
                UIColor(white: 0.85, alpha: 1).setFill()
                drawing.cgContext.fillEllipse(in: CGRect(x: 250, y: 90, width: 100, height: 120))
                drawing.cgContext.fill(CGRect(x: 200 + back / 3, y: 220, width: 200 - back * 2 / 3, height: 480))
            }
            context.insert(ProgressPhoto(date: calendar.date(byAdding: .day, value: -back, to: .now) ?? .now, imageData: picture))
        }
        let creatine = Supplement(name: "Kreatyna", dose: 5, unit: "g")
        creatine.createdAt = calendar.date(byAdding: .day, value: -40, to: .now) ?? .now
        context.insert(creatine)
        for day in 1..<30 where day % 9 != 0 {
            let log = SupplementLog(takenAt: calendar.date(byAdding: .day, value: -day, to: .now) ?? .now, dose: 5)
            context.insert(log)
            log.supplement = creatine
        }
        let store = NutritionStore(context: context)
        let oats = FoodProduct(name: "Płatki owsiane", per100: Macros(kcal: 372, protein: 13.5, carbs: 58.7, fat: 7, fiber: 10))
        let skyr = FoodProduct(name: "Skyr naturalny", per100: Macros(kcal: 64, protein: 12, carbs: 4.1, fat: 0))
        let chicken = FoodProduct(name: "Pierś z kurczaka", per100: Macros(kcal: 121, protein: 22.5, carbs: 0, fat: 3.4))
        let rice = FoodProduct(name: "Ryż biały, suchy", per100: Macros(kcal: 349, protein: 6.7, carbs: 78.9, fat: 0.7, fiber: 1.4))
        for p in [oats, skyr, chicken, rice] { context.insert(p) }
        for back in 0..<7 {
            let day = calendar.date(byAdding: .day, value: -back, to: .now) ?? .now
            let breakfast = store.meal(named: "Śniadanie", order: 0, on: day)
            store.log(oats, amount: 80, in: breakfast)
            store.log(skyr, amount: 200, in: breakfast)
            let lunch = store.meal(named: "Obiad", order: 2, on: day)
            store.log(chicken, amount: 220 + Double(back * 15), in: lunch)
            store.log(rice, amount: 120, in: lunch)
        }
        if let profile = try context.fetch(FetchDescriptor<UserProfile>()).first {
            profile.name = "Test"
            profile.targets = Macros(kcal: 2700, protein: 160, carbs: 330, fat: 80, fiber: 35)
        }
        try context.save()
    }
}

/// Fixed answers for UI tests, one for each case the screens have to handle.
private struct TestCatalog: FoodCatalog {
    private let skyr = RemoteProduct(barcode: "5900000000015", name: "Skyr waniliowy", brand: "Test", per100: Macros(kcal: 78, protein: 9.5, carbs: 9.6, fat: 0.1), serving: 150)
    private let bar = RemoteProduct(barcode: "5900000000022", name: "Baton bez białka na etykiecie", per100: Macros(kcal: 380, carbs: 40, fat: 14), missing: [.protein])

    func product(barcode: String) async throws -> RemoteProduct? { [skyr, bar].first { $0.barcode == barcode } }
    func search(_ text: String) async throws -> [RemoteProduct] {
        if text == "offline" { throw FoodCatalogError.offline }
        return [skyr, bar].filter { $0.name.localizedStandardContains(text) }
    }
}
#endif
