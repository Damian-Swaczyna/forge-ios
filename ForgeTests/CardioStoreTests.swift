import Foundation
import SwiftData
import Testing
import UIKit
import ForgeCore
@testable import Forge

/// Minutes of cardio must never get lost, count twice or end up in the wrong week.
@MainActor
@Suite(.serialized)
final class CardioStoreTests {
    private var kept: [AppServices] = []
    private func services(_ name: String = "forge.cardio.\(UUID().uuidString)") throws -> AppServices {
        let s = try AppServices(container: Database.container(inMemory: true), settings: AppSettings(defaults: #require(UserDefaults(suiteName: name))), health: FakeHealth())
        kept.append(s)
        return s
    }
    private func exercise(_ slug: String, _ s: AppServices) throws -> Exercise {
        try #require(try s.container.mainContext.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.slug == slug })).first)
    }

    @Test func theStopwatchWritesItsTimeAndTicksTheSet() throws {
        let s = try services(), store = s.workouts, set = try #require(store.startCardio(try exercise("stationary-bike", s)))
        let started = try #require(store.cardioTimer?.resumedAt)
        #expect(store.active?.name == "Cardio" && store.cardioTimerSet?.id == set.id && store.cardioTimer?.goalSeconds == 1200)
        #expect(s.restActivity.countdown()?.isCardio == true)
        store.toggleTimer(now: started + 600)
        #expect(set.seconds == 600 && store.cardioTimer?.isRunning == false, "A pause already keeps the time")
        store.toggleTimer(now: started + 900)
        store.extendTimer(by: 60)
        #expect(store.cardioTimer?.goalSeconds == 1260)
        #expect(store.finishTimer(distanceMeters: 8500, now: started + 1500))
        #expect(set.isCompleted && set.seconds == 1200 && set.distanceMeters == 8500 && store.cardioTimer == nil && s.settings.values.cardioTimer == nil)
        #expect(s.restActivity.countdown()?.isCardio == false)
        store.finish()
        #expect(CardioWeek(sessions: store.sessions, goalMinutes: 90, now: .now).minutes == 20)
        #expect(store.sessions.towardGoal.isEmpty, "Cardio alone isn't a strength workout")
    }

    @Test func noWayOutLosesTheTime() throws {
        let s = try services(), store = s.workouts, set = try #require(store.startCardio(try exercise("treadmill-run", s)))
        store.parkTimer(now: Date.now + 300)
        let running = try #require(store.active)
        #expect(set.seconds >= 300 && WorkoutStore.unticked(running).count == 1, "The question about unticked sets catches it")
        store.finish(keepingUnticked: true)
        #expect((store.sessions.first?.exercises.first?.sets.first?.seconds ?? 0) >= 300 && s.settings.values.cardioTimer == nil)
    }

    @Test func aStopwatchWithoutItsSetIsGone() throws {
        let s = try services(), store = s.workouts, set = try #require(store.startCardio(try exercise("treadmill-run", s)))
        #expect(!store.finishTimer(distanceMeters: nil, now: .now.addingTimeInterval(-60)), "Not a single second")
        store.delete(set)
        #expect(store.cardioTimer == nil && !store.finishTimer(distanceMeters: 100))
        store.discardActive()
        #expect(s.settings.values.cardioTimer == nil)
    }

    @Test func theStopwatchSurvivesARestartButNoBackup() throws {
        let name = "forge.cardio.\(UUID().uuidString)", s = try services(name)
        do {
            _ = try #require(s.workouts.startCardio(try exercise("treadmill-run", s)))
            let defaults = try #require(UserDefaults(suiteName: name))
            #expect(AppSettings(defaults: defaults).values.cardioTimer == s.settings.values.cardioTimer)
        }
        let backup = try #require(s.settings.backupData()), other = try services()
        other.settings.restore(backup)
        #expect(other.settings.values.cardioTimer == nil)
        let timer = s.settings.values.cardioTimer
        s.settings.restore(backup)
        #expect(timer != nil && s.settings.values.cardioTimer == timer)
    }

    @Test func pastCardioIsAddedWithItsDateAndFoundAgain() throws {
        let s = try services(), store = s.workouts, start = Date.now.addingTimeInterval(-7200)
        let workout = try #require(store.addCardio(.init(exercise: try exercise("outdoor-run", s), start: start, seconds: 1694, distanceMeters: 4100, notes: "Z Apple Treningów, średnie tętno 148 ud./min")))
        #expect(workout.startedAt == start && workout.duration == 1694 && workout.notes.contains("148") && store.active == nil)
        #expect(store.sessions.count == 1 && StrengthAnalytics.totals(store.sessions[0]).cardioMeters == 4100)
        #expect(store.similarCardio(start: start + 300, seconds: 1700) != nil)
        #expect(store.similarCardio(start: start + 300, seconds: 900) == nil && store.similarCardio(start: start - 86_400, seconds: 1694) == nil)
        // It can't end in the future, and other exercises aren't cardio.
        let late = try #require(store.addCardio(.init(exercise: try exercise("outdoor-run", s), start: .now, seconds: 600)))
        let end = try #require(late.endedAt)
        #expect(end <= .now)
        #expect(store.addCardio(.init(exercise: try exercise("leg-press", s), start: start, seconds: 600)) == nil && store.sessions.count == 2)
    }

    @Test func theCardAppearsOnceForPeopleWhoUpdate() throws {
        let defaults = try #require(UserDefaults(suiteName: "forge.cardio.\(UUID().uuidString)"))
        AppSettings(defaults: defaults).update { $0.cards = [.muscles, .weight] }
        #expect(AppSettings(defaults: defaults).values.cards == [.muscles, .weight], "Hidden stays hidden")
        let saved = try #require(defaults.data(forKey: "forge.settings"))
        var stored = try #require(try JSONSerialization.jsonObject(with: saved) as? [String: Any])
        stored["weeklyCardioMinutes"] = nil
        defaults.set(try JSONSerialization.data(withJSONObject: stored), forKey: "forge.settings")
        let updated = AppSettings(defaults: defaults).values
        #expect(updated.cards == [.cardio, .muscles, .weight] && updated.weeklyCardioMinutes == 90)
    }

    @Test func allPicturesOfTheHeartAreThere() {
        for name in ["grey", "lime"] { for step in 0...HeartBeat.steps { #expect(HeartPictures.shared.image(name, step) != nil, "\(name) \(step)") } }
        #expect(Set(stride(from: 0, to: HeartBeat.period, by: 0.01).map { HeartBeat.step(at: Date(timeIntervalSinceReferenceDate: $0)) }) == Set(0...HeartBeat.steps))
        #expect(Array(HeartBeat.Schedule(isOn: false).entries(from: .now, mode: .normal)).count == 1)
        #expect(HeartFill(level: 0).path(in: CGRect(x: 0, y: 0, width: 100, height: 100)).isEmpty)
    }

    /// A drawn summary, read by the real text recognition. It shows that the way works, not how well it reads a real screenshot.
    @Test func readsADrawnSummary() async throws {
        let lines: [(String, CGFloat, CGFloat, CGFloat)] = [("30 gru 2026", 420, 90, 44), ("Bieg na zewnątrz", 330, 230, 60), ("18:05–18:35", 330, 320, 44), ("Czas treningu", 60, 600, 44), ("0:28:14", 60, 660, 80),
                                                             ("Dystans", 60, 820, 44), ("4,10KM", 60, 880, 80), ("Kalorie aktywne", 640, 820, 44), ("312KCAL", 640, 880, 80), ("Śr. tętno", 60, 1040, 44), ("148UD./MIN", 60, 1100, 80)]
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let data = UIGraphicsImageRenderer(size: CGSize(width: 1179, height: 1600), format: format).pngData { drawing in
            UIColor.black.setFill()
            drawing.fill(CGRect(x: 0, y: 0, width: 1179, height: 1600))
            for (text, x, y, size) in lines { (text as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: [.font: UIFont.systemFont(ofSize: size, weight: .semibold), .foregroundColor: UIColor.white]) }
        }
        let read = try await ScreenshotReader.lines(in: data)
        let now = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 12)))
        let found = WorkoutScreenshot(lines: read, now: now), seen = Comment(rawValue: read.map(\.text).joined(separator: " | "))
        #expect(found.exerciseID == "outdoor-run" && found.seconds == 1694 && found.meters == 4100, seen)
        #expect(found.activeKcal == 312 && found.heartRate == 148, seen)
        #expect(found.start == Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 18, minute: 5)), seen)
        await #expect(throws: (any Error).self) { try await ScreenshotReader.lines(in: Data("no picture".utf8)) }
    }
}
