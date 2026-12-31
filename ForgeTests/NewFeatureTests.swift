import Foundation
import SwiftData
import SwiftUI
import Testing
import ForgeCore
@testable import Forge

/// 0.8: imports, plans, gyms and the crew must never lose, repeat or invent anything.
@MainActor
@Suite(.serialized)
final class NewFeatureTests {
    private var kept: [AppServices] = []
    private func services() throws -> AppServices {
        let s = try AppServices(container: Database.container(inMemory: true), settings: AppSettings(defaults: #require(UserDefaults(suiteName: "forge.new.\(UUID().uuidString)"))), health: FakeHealth())
        kept.append(s)
        return s
    }
    private func exercise(_ slug: String, _ s: AppServices) throws -> Exercise {
        try #require(try s.container.mainContext.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.slug == slug })).first)
    }
    private func count<T: PersistentModel>(_ type: T.Type, _ s: AppServices) throws -> Int { try s.container.mainContext.fetchCount(FetchDescriptor<T>()) }

    private let hevy = """
    title,start_time,end_time,description,exercise_title,superset_id,exercise_notes,set_index,set_type,weight_kg,reps,distance_km,duration_seconds,rpe
    "Push","2 Mar 2026, 17:30","2 Mar 2026, 18:20","","Bench Press (Barbell)",,"szeroko",0,"warmup",40,10,,,
    "Push","2 Mar 2026, 17:30","2 Mar 2026, 18:20","","Bench Press (Barbell)",,"szeroko",1,"normal",60,8,,,8.5
    "Push","2 Mar 2026, 17:30","2 Mar 2026, 18:20","","My Curl Thing",,"",0,"normal",12.5,12,,,
    "Pull","5 Mar 2026, 18:00","5 Mar 2026, 18:50","","My Curl Thing",,"",0,"normal",15,10,,,
    """

    @Test func anImportAddsEverythingOnceAndCanBeTakenBack() throws {
        let s = try services(), store = s.workouts, library = try count(Exercise.self, s)
        let file = try WorkoutFile(hevy)
        let choices = store.importChoices(for: file)
        #expect(choices["Bench Press (Barbell)"] == .existing("barbell-bench-press") && choices["My Curl Thing"] == .create)
        let result = try store.importHistory(store.newSessions(in: file, choices: choices), from: file, choices: choices)
        #expect(result.workouts.count == 2 && result.sets == 4 && result.exercises.count == 1)
        #expect(store.sessions.count == 2)
        #expect(try count(Exercise.self, s) == library + 1)
        let push = try #require(store.sessions.last), bench = try #require(push.exercises.first)
        #expect(bench.sets.map(\.weightKg) == [40, 60] && bench.sets.map(\.isWarmup) == [true, false] && bench.sets[1].rpe == 8.5 && bench.sets.allSatisfy(\.isCompleted))
        let again = store.importChoices(for: file)
        #expect(again["My Curl Thing"]?.slug == result.exercises[0], "The own exercise of the first import is found by its name")
        #expect(store.newSessions(in: file, choices: again).isEmpty, "The same file adds nothing the second time")

        try store.undoImport(result)
        #expect(store.sessions.isEmpty)
        #expect(try count(Workout.self, s) == 0)
        #expect(try count(WorkoutSet.self, s) == 0)
        #expect(try count(Exercise.self, s) == library)
        #expect(try count(PersonalRecord.self, s) == 0)
    }

    @Test func anImportLeavesTheHistoryAlone() throws {
        let s = try services(), store = s.workouts, workout = store.start()
        store.add([try exercise("leg-press", s)], to: workout)
        let set = workout.orderedItems[0].orderedSets[0]
        (set.weightKg, set.reps) = (100, 10)
        _ = store.toggle(set)
        _ = store.finish()
        let before = store.sessions, file = try WorkoutFile(hevy), choices = store.importChoices(for: file)
        let result = try store.importHistory(store.newSessions(in: file, choices: choices), from: file, choices: choices)
        #expect(store.sessions.count == 3 && store.sessions.contains(before[0]))
        try store.undoImport(result)
        #expect(store.sessions == before)
    }

    @Test func aSecondsExerciseNeverTakesRepetitions() {
        #expect(WorkoutStore.fits(.weighted, .bodyweight) && WorkoutStore.fits(.cardio, .timed) && WorkoutStore.fits(.timed, .timed))
        #expect(!WorkoutStore.fits(.timed, .weighted) && !WorkoutStore.fits(.weighted, .timed) && !WorkoutStore.fits(.timed, .cardio))
    }

    @Test func aReadyPlanKeepsOrReplacesTheOwnOne() throws {
        let s = try services(), context = s.container.mainContext, plan = try #require(ReadyPlan.all.first)
        context.insert(PlanDay(name: "Mój", order: 0))
        s.workouts.add(plan)
        var days = try context.fetch(FetchDescriptor<PlanDay>(sortBy: [SortDescriptor(\.order)]))
        #expect(days.map(\.name) == ["Mój"] + plan.days.map(\.name))
        #expect(days[1].record.targets == plan.days[0].targets)
        s.workouts.add(plan, replacing: true)
        days = try context.fetch(FetchDescriptor<PlanDay>(sortBy: [SortDescriptor(\.order)]))
        #expect(days.map(\.name) == plan.days.map(\.name) && days.map(\.order) == Array(days.indices))
        #expect(try count(PlanItem.self, s) == plan.days.map(\.targets.count).reduce(0, +))
        let workout = s.workouts.start(days[0])
        #expect(workout.orderedItems.count == plan.days[0].targets.count, "Every exercise of the plan is in the library")
    }

    @Test func gymsBarsAndCrewSurviveABackup() throws {
        let s = try services(), settings = s.settings
        #expect(settings.gym == nil && settings.platesKg == Plates.standardKg && settings.barKg(for: "back-squat") == 20)
        settings.updateGym { $0.equipment.remove(.cable) }
        settings.update { $0.barByExercise["back-squat"] = 15 }
        let me = UUID(), friend = CrewWeek(person: UUID(), name: "Ola", sessions: [], goal: 2, weeklyTarget: 10, now: .now)
        settings.update { ($0.crewID, $0.crewName) = (me, "Ja") }
        #expect(settings.addCrew(friend).contains("dodany") && settings.addCrew(friend).contains("masz już"))
        let other = try services().settings
        other.updateGym { $0.name = "Dom" }
        other.restore(try #require(settings.backupData()))
        #expect(other.values.gyms.map(\.name) == ["Dom", "Moja siłownia"] && other.gym?.name == "Dom", "What this phone had stays")
        #expect(other.barKg(for: "back-squat") == 15 && other.values.crewID == me && other.values.crew == [friend])
    }

    @Test func aCrewFileIsReadBackAndTheOwnOneIsRefused() throws {
        let settings = try services().settings, id = UUID()
        settings.update { ($0.crewID, $0.crewName) = (id, "Ja/../x") }
        let own = try #require(settings.ownCrewWeek([], goal: 2)), url = try #require(CrewView.write(own))
        #expect(url.pathExtension == "forgeekipa" && url.deletingLastPathComponent().lastPathComponent == ExportFolder.url.lastPathComponent)
        #expect(settings.addCrew(file: url).contains("własny plik") && settings.values.crew.isEmpty)
        let other = try services().settings
        #expect(other.addCrew(file: url).contains("dodany") && other.values.crew == [own])
    }

    @Test func theTranslationFillsOnlyOpenSets() throws {
        let s = try services(), store = s.workouts, workout = store.start()
        store.add([try exercise("leg-press", s)], to: workout)
        let item = workout.orderedItems[0], sets = item.orderedSets
        (sets[0].weightKg, sets[0].reps) = (80, 10)
        _ = store.toggle(sets[0])
        store.setOpenSets(of: item, to: 47.5)
        #expect(sets.map(\.weightKg) == [80, 47.5, 47.5])
        store.setRest(120, slug: "leg-press")
        #expect(item.restSeconds == 120 && s.settings.values.restByExercise["leg-press"] == 120)
    }

    @Test func thePictureIsDrawnWithAndWithoutWeights() throws {
        let plain = WorkoutPicture(name: "Trening", date: "31 grudnia", intensities: [.chest: 1], numbers: [.init(name: "czas", value: "52 min")], lines: [])
        let full = WorkoutPicture(name: "Trening", date: "31 grudnia", intensities: [.chest: 1], numbers: [.init(name: "czas", value: "52 min")], lines: [.init(name: "Objętość", value: "5000 kg")])
        let a = try #require(SharePictureView.render(plain)), b = try #require(SharePictureView.render(full))
        #expect(a.size.width * a.scale == 1080 && b.size.height > a.size.height)
    }
}

@MainActor
struct ScannerFrameTests {
    @Test func theFrameStaysInsideThePicture() {
        let size = CGSize(width: 360, height: 400), whole = CGRect(origin: .zero, size: size)
        for code in [CGRect(x: 0, y: 0, width: 30, height: 1), CGRect(x: 340, y: 395, width: 60, height: 2), CGRect(x: -500, y: 900, width: 2000, height: 2000)] { #expect(whole.contains(ScannerFrame.around(code, in: size))) }
        #expect(ScannerFrame.around(.null, in: size) == ScannerFrame.resting(in: size))
        #expect(ScannerFrame.around(CGRect(x: 100, y: 200, width: 160, height: 4), in: size).midX == 180)
    }
}

@MainActor
struct HomeOrderTests {
    @Test func theDayComesFirstAndNothingHiddenComesBack() {
        let own: [DashboardCard] = [.weight, .muscles, .cardio, .nutrition]
        #expect(HomeDay.unknown.arranged(own) == own)
        #expect(HomeDay.training.arranged(own) == [.muscles, .weight, .cardio, .nutrition])
        #expect(HomeDay.done.arranged(own) == [.nutrition, .muscles, .weight, .cardio], "The hidden last workout stays hidden")
        #expect(HomeDay.rest.arranged(own) == [.cardio, .nutrition, .weight, .muscles])
    }
}
