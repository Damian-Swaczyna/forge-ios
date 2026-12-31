import Foundation
import Testing
@testable import ForgeCore

@Suite struct HomeDayTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Warsaw")!
        return calendar
    }()
    /// Thursday, 31 December 2026, noon.
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 12))! }
    private func lift(_ daysAgo: Int, kind: ExerciseKind = .weighted) -> SessionRecord {
        let set = kind == .cardio ? SetRecord(weightKg: 0, reps: 0, seconds: 1200) : SetRecord(weightKg: 60, reps: 10)
        return SessionRecord(date: calendar.date(byAdding: .day, value: -daysAgo, to: now)!, exercises: [ExerciseRecord(exerciseID: "x", name: "x", kind: kind, muscles: [], sets: [set])])
    }
    private func day(_ sessions: [SessionRecord], in days: Int = 0) -> HomeDay { HomeDay(sessions: sessions, now: calendar.date(byAdding: .day, value: days, to: now)!, calendar: calendar) }

    @Test func threeThursdaysMakeAHabit() {
        #expect(day([]) == .unknown)
        #expect(day([7, 14].map { lift($0) }) == .unknown)
        #expect(day([7, 14, 21].map { lift($0) }) == .training)
        #expect(day([7, 14, 21].map { lift($0) }, in: 1) == .rest, "Friday")
    }
    @Test func aWorkoutTodayWins() {
        #expect(day([0, 7, 14, 21].map { lift($0) }) == .done)
        #expect(day([lift(0, kind: .cardio)]) == .done)
        #expect(day([0, 7, 14].map { lift($0) }, in: 7) == .training, "The next week it counts toward the habit")
    }
    @Test func oldOrCardioDaysAreNoHabit() {
        #expect(day([63, 70, 77].map { lift($0) }) == .unknown)
        #expect(day([7, 14, 21].map { lift($0, kind: .cardio) }) == .unknown)
        #expect(day([7, 7, 7].map { lift($0) }) == .unknown, "Three in one day are one day")
    }
}
