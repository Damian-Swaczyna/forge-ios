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
        #expect(r == .init(links: [s.id: ["w"]], duplicates: []))
    }

    @Test func barelyTouchingOrDifferentActivitiesStaySeparate() {
        let s = session(0, 60)
        let r = HealthMatcher.match(sessions: [s], imported: [item("late", .strength, 50, 110), item("run", .running, 5, 20)])
        #expect(r.links.isEmpty && r.duplicates.isEmpty)
        // It touches the workout for ten minutes, so the user is asked. A run never is.
        #expect(r.ambiguous == ["late"])
    }

    @Test func secondRecordingOfTheSameSessionIsADuplicate() {
        let s = session(0, 60)
        let r = HealthMatcher.match(sessions: [s], imported: [item("app", .strength, 0, 60, watch: false), item("watch", .strength, 0, 60)])
        #expect(r == .init(links: [s.id: ["watch"]], duplicates: ["app"]))
    }

    @Test func oneRunFromTwoAppsIsKeptOnceAndTheWatchWins() {
        let r = HealthMatcher.match(sessions: [], imported: [item("strava", .running, 0, 31, watch: false), item("watch", .running, 0, 30), item("next", .running, 60, 90)])
        #expect(r == .init(links: [:], duplicates: ["strava"]))
    }

    @Test func oneHealthWorkoutIsNeverLinkedTwice() {
        let r = HealthMatcher.match(sessions: [session(0, 30), session(30, 60)], imported: [item("w", .strength, 0, 60)])
        #expect(r.links.count == 1 && r.ambiguous == ["w"])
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

    @Test func aRestartedRecordingKeepsAllItsParts() {
        let s = session(0, 70)
        let imported = [item("b", .strength, 32, 70), item("a", .strength, 0, 30), item("strava", .strength, 0, 30, watch: false)]
        let r = HealthMatcher.match(sessions: [s], imported: imported)
        #expect(r == .init(links: [s.id: ["a", "b"]], duplicates: ["strava"]))
        // The same data again, in another order, gives the same answer.
        #expect(HealthMatcher.match(sessions: [s], imported: imported.reversed()) == r)
        let totals = HealthTotals([.init(duration: 1800, activeKcal: 150, averageHeartRate: 120, maxHeartRate: 150), .init(duration: 600, activeKcal: 40, averageHeartRate: 100, maxHeartRate: 160)])
        #expect(totals.activeKcal == 190 && totals.averageHeartRate == 115 && totals.maxHeartRate == 160 && totals.duration == 2400 && !totals.isKcalIncomplete)
        #expect(HealthTotals([.init(duration: 60), .init(duration: 60, activeKcal: 5)]).isKcalIncomplete)
        #expect(HealthTotals([]).activeKcal == nil)
    }

    @Test func theUsersChoiceWins() {
        let a = session(0, 60), b = session(100, 160)
        let imported = [item("w", .strength, 0, 60), item("walk", .walking, 0, 60)]
        func match(_ choices: [String: HealthMatcher.Choice]) -> HealthMatcher.Result { HealthMatcher.match(sessions: [a, b], imported: imported, choices: choices) }
        #expect(match(["w": .separate]).links.isEmpty && match(["w": .separate]).ambiguous.isEmpty)
        #expect(match(["w": .session(b.id)]).links == [b.id: ["w"]])
        // An activity that is never linked on its own.
        #expect(match(["w": .separate, "walk": .session(a.id)]).links == [a.id: ["walk"]])
        // The chosen workout was deleted, so the rules decide again.
        #expect(match(["w": .session(UUID())]).links == [a.id: ["w"]])
    }

    @Test func choicesCanBeSaved() throws {
        let choices: [String: HealthMatcher.Choice] = ["a": .separate, "b": .session(UUID())]
        #expect(try JSONDecoder().decode([String: HealthMatcher.Choice].self, from: JSONEncoder().encode(choices)) == choices)
    }
}
