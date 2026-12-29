import Foundation
import Testing
@testable import ForgeCore

@Suite struct AppSupportTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)
    private var calendar: Calendar { var c = Calendar(identifier: .iso8601); c.timeZone = .gmt; return c }

    @Test func musclesSurviveTheDatabaseText() {
        for d in ExerciseCatalog.all { #expect(MuscleInvolvement.decode(MuscleInvolvement.encode(d.muscles)) == d.muscles) }
        #expect(MuscleInvolvement.decode("") == [] && MuscleInvolvement.decode("wing:primary:1,chest:primary:0.5,x") == [MuscleInvolvement(.chest, .primary, contribution: 0.5)])
    }

    private func beats(every seconds: Double, count: Int, endedAgo: Double = 5) -> [Sample] { (0..<count).map { Sample(date: now.addingTimeInterval(-endedAgo - Double($0) * seconds), value: 120) } }

    @Test func aRunningAppleWorkoutIsConcludedFromDenseSamples() {
        #expect(AppleLiveData(heartRate: beats(every: 5, count: 30)).status(now: now) == .detected)
        // Everyday measurements, one every five minutes, are no workout, although the last one is fresh.
        let everyday = AppleLiveData(heartRate: beats(every: 300, count: 12))
        #expect(everyday.status(now: now) == .notDetected && everyday.currentHeartRate(now: now)?.value == 120)
        // It stopped ten minutes ago.
        let old = AppleLiveData(heartRate: beats(every: 5, count: 30, endedAgo: 600))
        #expect(old.status(now: now) == .notDetected && old.currentHeartRate(now: now) == nil)
        #expect(AppleLiveData(heartRate: beats(every: 5, count: 30), finishedDuration: 3000).status(now: now) == .finished)
        #expect(AppleLiveData().status(now: now) == .notDetected)
    }

    @Test func nightsAreSplitAndGapsStayUnknown() {
        let midnight = calendar.startOfDay(for: now)
        func sleep(_ day: Double, _ from: Double, _ to: Double) -> DateInterval { DateInterval(start: midnight.addingTimeInterval(day * 86_400 + from * 3600), end: midnight.addingTimeInterval(day * 86_400 + to * 3600)) }
        let nights = Coach.nights([sleep(0, -1, 6), sleep(0, 0, 3), sleep(-2, 1, 7)], days: 4, now: now, calendar: calendar)
        #expect(nights.map(\.value) == [6, 7] && nights.map(\.date) == [midnight.addingTimeInterval(-2 * 86_400), midnight])
    }

    @Test func mealsAreFoundByName() {
        let usual = ["Śniadanie", "Drugie śniadanie", "Obiad", "Kolacja", "Przekąski"]
        #expect([8, 11, 14, 19, 23].map { MealSuggestion.name(from: usual, hour: $0) } == usual)
        #expect(MealSuggestion.name(from: ["Kolacja", "Drugie śniadanie", "Obiad", "Śniadanie"], hour: 8) == "Śniadanie")
        #expect(MealSuggestion.name(from: ["Obiad", "Kolacja"], hour: 14) == "Obiad")
        #expect([7, 12, 21].map { MealSuggestion.name(from: ["Posiłek 1", "Posiłek 2", "Posiłek 3"], hour: $0) } == ["Posiłek 1", "Posiłek 2", "Posiłek 3"])
        #expect(MealSuggestion.name(from: [], hour: 8) == nil)
    }

    @Test func recencyAndFourWeeks() throws {
        let map = MuscleHighlighter().byRecency([.chest: 0, .lats: 3, .quads: 6, .biceps: 13, .calves: 14])
        #expect(map == [.chest: 1, .lats: 0.7, .quads: 0.45, .biceps: 0.2])
        func session(_ ago: Double, _ sets: Int) -> SessionRecord {
            let d = ExerciseCatalog.definition("leg-extension") ?? ExerciseCatalog.definition("leg-press")!
            return SessionRecord(date: now.addingTimeInterval(-ago * 86_400), exercises: [ExerciseRecord(exerciseID: d.id, name: d.name, kind: d.kind, muscles: [.init(.quads, .primary)], sets: Array(repeating: SetRecord(weightKg: 50, reps: 10), count: sets))])
        }
        #expect(MuscleComparison.fourWeeks([session(3, 8)], now: now, calendar: calendar) == nil)
        let both = try #require(MuscleComparison.fourWeeks([session(3, 8), session(27, 4), session(28, 4), session(56, 40)], now: now, calendar: calendar))
        #expect(both.count == 1 && both[0].now == 3 && both[0].before == 1 && both[0].change == 2)
        let report = PeriodComparison(AgentSnapshot(now: now, calendar: calendar, sessions: [session(0, 3), session(6, 3), session(7, 5)]), days: 7)
        #expect(report.now.workouts == 2 && report.now.sets == 6 && report.before.workouts == 1 && report.before.sets == 5 && report.now.volumeKg == 3000)
    }

    @Test func backupReminders() {
        func isDue(_ n: Int, _ last: Double?, snoozed: Double? = nil) -> Bool {
            BackupReminder.isDue(workouts: n, last: last.map { now.addingTimeInterval(-$0 * 86_400) }, snoozedUntil: snoozed.map { now.addingTimeInterval($0 * 86_400) }, now: now)
        }
        #expect(!isDue(2, nil) && isDue(3, nil) && !isDue(9, 29) && isDue(9, 30) && !isDue(9, nil, snoozed: 1) && isDue(9, nil, snoozed: -1))
    }

    @Test func olderWatchMessagesStillWork() throws {
        let old = Data(#"{"completedSets":3,"workoutName":"A"}"#.utf8)
        let state = try #require(WatchCoding.decode(WatchState.self, old))
        #expect(state.completedSets == 3 && state.totalSets == nil && state.usesAppleWorkout == nil)
    }

    /// The watch measures for a few minutes after the end. Only samples after that mean a new recording.
    @Test func aNewRecordingAfterAFinishedOne() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let heart = (0..<20).map { Sample(date: now.addingTimeInterval(Double($0) * -5), value: 120) }
        #expect(AppleLiveData(heartRate: heart, finishedDuration: 1800, finishedAt: now.addingTimeInterval(-120)).status(now: now) == .finished)
        #expect(AppleLiveData(heartRate: heart, finishedDuration: 1800, finishedAt: now.addingTimeInterval(-900)).status(now: now) == .detected)
    }
}
