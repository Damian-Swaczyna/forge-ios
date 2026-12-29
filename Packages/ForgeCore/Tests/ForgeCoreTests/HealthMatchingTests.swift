import Foundation
import Testing
@testable import ForgeCore

@Suite struct HealthMatchingTests {
    private let base = Date(timeIntervalSince1970: 1_780_000_000)
    private func at(_ minutes: Double) -> Date { base.addingTimeInterval(minutes * 60) }
    private func item(_ id: String, _ activity: HealthActivity = .strength, _ from: Double, _ to: Double, watch: Bool = true) -> HealthMatcher.Imported {
        .init(id: id, activity: activity, start: at(from), end: at(to), isFromWatch: watch)
    }
    private func session(_ from: Double, _ to: Double) -> HealthMatcher.Session { .init(id: UUID(), start: at(from), end: at(to)) }

    @Test func watchWorkoutIsLinkedToTheSessionItOverlaps() {
        let s = session(0, 60)
        let r = HealthMatcher.match(sessions: [s, session(300, 360)], imported: [item("w", .strength, 4, 66)])
        #expect(r == .init(links: [s.id: "w"], duplicates: []))
    }

    @Test func barelyTouchingOrDifferentActivitiesStaySeparate() {
        let s = session(0, 60)
        let r = HealthMatcher.match(sessions: [s], imported: [item("late", .strength, 50, 110), item("run", .running, 5, 20)])
        #expect(r == .init())
    }

    @Test func secondRecordingOfTheSameSessionIsADuplicate() {
        let s = session(0, 60)
        let r = HealthMatcher.match(sessions: [s], imported: [item("app", .strength, 0, 60, watch: false), item("watch", .strength, 0, 60)])
        #expect(r == .init(links: [s.id: "watch"], duplicates: ["app"]))
    }

    @Test func oneRunFromTwoAppsIsKeptOnceAndTheWatchWins() {
        let r = HealthMatcher.match(sessions: [], imported: [item("strava", .running, 0, 31, watch: false), item("watch", .running, 0, 30), item("next", .running, 60, 90)])
        #expect(r == .init(links: [:], duplicates: ["strava"]))
    }

    @Test func oneHealthWorkoutIsNeverLinkedTwice() {
        let r = HealthMatcher.match(sessions: [session(0, 30), session(30, 60)], imported: [item("w", .strength, 0, 60)])
        #expect(r.links.count == 1)
    }

    @Test func weeklyAveragesSkipDaysWithoutData() {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        let monday = calendar.dateInterval(of: .weekOfYear, for: base)!.start
        let out = Trends.weeklyAverages([.init(date: monday, value: 4000), .init(date: monday + 86_400 * 3, value: 8000), .init(date: monday + 86_400 * 7, value: 5000)], calendar: calendar)
        #expect(out == [.init(date: monday, value: 6000), .init(date: monday + 86_400 * 7, value: 5000)])
    }

    @Test func downsamplingKeepsTheAverageAndTheLimit() {
        let raw = (0..<1008).map { Sample(date: at(Double($0)), value: $0 % 2 == 0 ? 100 : 140) }
        let out = Trends.downsampled(raw, to: 120)
        #expect(out.count <= 120 && out.allSatisfy { abs($0.value - 120) < 5 })
        #expect(Trends.downsampled(Array(raw.prefix(50)), to: 120).count == 50)
    }

    @Test func emptyWorkoutsAreIgnored() {
        #expect(HealthMatcher.match(sessions: [session(0, 0)], imported: [item("z", .strength, 0, 0)]).links.isEmpty)
    }
}
