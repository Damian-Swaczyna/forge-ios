import Foundation
import SwiftData
import Testing
import UIKit
import ForgeCore
@testable import Forge

/// Writes a database and a backup with the code of version 0.5.0, to test later versions with real old files.
@MainActor
@Suite(.serialized)
struct FixtureTests {
    @Test func write() throws {
        let folder = URL(filePath: "/tmp/forge-fixture")
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let container = try Database.container(url: folder.appending(path: "v050.store"))
        let context = container.mainContext
        let settings = AppSettings(defaults: UserDefaults(suiteName: "fixture.\(UUID().uuidString)")!)
        let s = try AppServices(container: container, settings: settings)
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 30, height: 40)).jpegData(withCompressionQuality: 0.8) { c in UIColor.red.setFill(); c.fill(CGRect(x: 0, y: 0, width: 30, height: 40)) }
        let profile = try #require(try context.fetch(FetchDescriptor<UserProfile>()).first)
        profile.name = "Fixture"
        profile.heightCm = 181
        profile.targets = Macros(kcal: 2700, protein: 160, carbs: 330, fat: 80, fiber: 35)

        let custom = Exercise(slug: "0F0F0F0F-0000-4000-8000-000000000001", name: "Maszyna testowa")
        context.insert(custom)
        custom.isCustom = true
        custom.imageData = picture
        custom.setInvolvements([.init(.quads, .primary), .init(.glutes, .secondary, contribution: 0.7)], in: context)
        let press = try #require(try context.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.slug == "machine-chest-press" })).first)
        press.isFavorite = true
        for back in [10, 3] {
            let w = s.workouts.start(name: "Stary \(back)", exercises: [press, custom])
            w.startedAt = Date(timeIntervalSince1970: 1_798_000_000 - Double(back) * 86_400)
            w.notes = "Notatka"
            for item in w.orderedItems {
                item.notes = "Do ćwiczenia"
                for (n, set) in item.orderedSets.enumerated() {
                    set.weightKg = 60 + Double(20 - back)
                    set.reps = 10 - n
                    set.isWarmup = n == 0
                    set.rpe = 8
                    s.workouts.toggle(set)
                }
            }
            s.workouts.finish()
            w.endedAt = w.startedAt.addingTimeInterval(3600)
        }
        let running = s.workouts.start(name: "Trwający", exercises: [press])
        running.orderedItems[0].orderedSets[0].reps = 9
        s.workouts.toggle(running.orderedItems[0].orderedSets[0])

        for back in 0..<5 { context.insert(BodyMeasurement(kind: .weight, value: 80 + Double(back) / 10, date: Date(timeIntervalSince1970: 1_798_000_000 - Double(back) * 86_400))) }
        let imported = BodyMeasurement(kind: .weight, value: 85, date: Date(timeIntervalSince1970: 1_797_000_000))
        imported.healthUUID = "health-weight"
        context.insert(imported)
        let photo = ProgressPhoto(date: Date(timeIntervalSince1970: 1_798_000_000), imageData: picture)
        photo.poseRaw = "side"
        photo.note = "Bok"
        context.insert(photo)
        let creatine = Supplement(name: "Kreatyna", dose: 5, unit: "g")
        context.insert(creatine)
        creatine.remindersOn = true
        for back in 1...3 {
            let log = SupplementLog(takenAt: Date(timeIntervalSince1970: 1_798_000_000 - Double(back) * 86_400), dose: 5)
            context.insert(log)
            log.supplement = creatine
        }
        let store = NutritionStore(context: context)
        let skyr = FoodProduct(name: "Skyr", per100: Macros(kcal: 64, protein: 12, carbs: 4.1, fat: 0))
        context.insert(skyr)
        skyr.barcode = "5900000000015"
        skyr.isFavorite = true
        let oats = FoodProduct(name: "Płatki", per100: Macros(kcal: 372, protein: 13.5, carbs: 58.7, fat: 7, fiber: 10))
        context.insert(oats)
        for back in 0..<3 {
            let day = Date(timeIntervalSince1970: 1_798_000_000 - Double(back) * 86_400)
            store.log(skyr, amount: 150, in: store.meal(named: "Śniadanie", order: 0, on: day))
            store.log(oats, amount: 80, in: store.meal(named: "Śniadanie", order: 0, on: day))
            store.logQuick(name: "Szybki wpis", macros: Macros(kcal: 200), in: store.meal(named: "Obiad", order: 2, on: day))
        }
        let run = HealthWorkout(healthUUID: "run")
        run.activityRaw = "running"
        context.insert(run)
        context.insert(HealthMetric(type: "steps", value: 9000, unit: "kroków", start: Date(timeIntervalSince1970: 1_797_980_400), end: Date(timeIntervalSince1970: 1_798_066_800)))
        s.workouts.rebuildHistory()
        try context.save()
        try BackupService(context: context).json().data.write(to: folder.appending(path: "v050-backup.json"))
        withExtendedLifetime(container) {}
    }
}
