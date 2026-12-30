import Foundation
import Testing
@testable import ForgeCore

@Suite struct RestCountdownTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)

    @Test func itSaysTheSameAsTheWatch() throws {
        #expect(RestCountdown(WatchState(), restStartedAt: nil) == nil)
        let next = WatchState.NextSet(id: UUID(), exercise: "Suwnica", number: 2, count: 3, weight: "120 kg", isTimed: false, amount: 12)
        let state = try #require(RestCountdown(WatchState(workoutName: "Nogi", next: next, restEndsAt: now.addingTimeInterval(90)), restStartedAt: now))
        #expect(state.exercise == "Suwnica" && state.detail == "Seria 2 z 3 · 120 kg")
        #expect(state.interval == now...now.addingTimeInterval(90) && state.isResting(now: now) && !state.isResting(now: now.addingTimeInterval(90)))
        let done = try #require(RestCountdown(WatchState(workoutName: "Nogi"), restStartedAt: nil))
        #expect(done.interval == nil && done.exercise.isEmpty && !done.isResting(now: now))
    }

    /// A break cut to nothing must not crash the countdown.
    @Test func theSpanIsNeverUpsideDown() {
        #expect(RestCountdown(startedAt: now, endsAt: now.addingTimeInterval(-5)).interval == now.addingTimeInterval(-5)...now.addingTimeInterval(-5))
        #expect(RestCountdown(endsAt: now).interval == now...now)
    }
}
