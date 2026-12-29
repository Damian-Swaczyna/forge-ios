import Foundation
import Testing
@testable import ForgeCore

@Test func watchMessagesSurviveTheTrip() {
    let state = WatchState(workoutName: "Trening", completedSets: 2, next: .init(id: UUID(), exercise: "Plank", number: 1, count: 3, weight: "", isTimed: true, amount: 45), restEndsAt: Date(timeIntervalSince1970: 1_780_000_000))
    #expect(WatchCoding.decode(WatchState.self, WatchCoding.encode(state)) == state)
    #expect(WatchCoding.decode(WatchState.self, Data([1])) == nil && WatchCoding.decode(WatchState.self, "x") == nil && WatchCoding.decode(WatchState.self, nil) == nil)
}
