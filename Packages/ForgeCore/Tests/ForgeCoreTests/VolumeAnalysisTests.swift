import Foundation
import Testing
@testable import ForgeCore

@Suite struct VolumeAnalysisTests {
    @Test func finishedWeeksOnly() throws {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        let monday = try #require(calendar.dateInterval(of: .weekOfYear, for: Date(timeIntervalSince1970: 1_780_000_000))).start
        func session(_ week: Int, sets: Int) -> SessionRecord {
            let press = ExerciseRecord(exerciseID: "x", name: "X", kind: .weighted, muscles: [.init(.chest, .primary), .init(.triceps, .secondary)],
                                       sets: Array(repeating: SetRecord(weightKg: 50, reps: 10), count: sets))
            return SessionRecord(date: monday.addingTimeInterval(Double(week) * 7 * 86_400 + 3600), exercises: [press])
        }
        let a = VolumeAnalysis(sessions: [session(-3, sets: 6), session(-1, sets: 3), session(0, sets: 9)], weeks: 8, now: monday + 86_400, calendar: calendar)
        #expect(a.trend(.chest).map(\.value) == [6, 0, 3] && a.average(.chest) == 3 && a.average(.triceps) == 1.5)
        #expect(a.balances[0].share == 1 && a.balances[1].share == nil)
        #expect(VolumeAnalysis(sessions: [], weeks: 8, now: monday).weeks.isEmpty)
        #expect(VolumeAnalysis(sessions: [session(0, sets: 3)], weeks: 8, now: monday + 86_400, calendar: calendar).weeks.isEmpty)
    }
}
