import Foundation
import Testing
import ForgeCore
@testable import Forge

/// The settings of light and motion, and the charts that compare two stretches of time.
@MainActor
struct LookTests {
    private func defaults() throws -> UserDefaults { try #require(UserDefaults(suiteName: "forge.look.\(UUID().uuidString)")) }

    @Test func oldSettingsKeepTheirSwitch() throws {
        let store = try defaults()
        store.set(Data(#"{"lightEffects":false,"defaultRest":150}"#.utf8), forKey: "forge.settings")
        let old = AppSettings(defaults: store)
        #expect(old.values.effectsLevel == .off && old.values.defaultRest == 150)
        #expect(old.values.growsCards && old.values.playsExercises && old.values.touches && old.values.scansMuscles && old.values.celebrates)
        #expect(try AppSettings(defaults: defaults()).values.effectsLevel == .full)
    }

    @Test func theLevelIsKept() throws {
        let store = try defaults(), settings = AppSettings(defaults: store)
        for level in EffectsLevel.allCases {
            settings.update { $0.effectsLevel = level }
            #expect(AppSettings(defaults: store).values.effectsLevel == level)
        }
        settings.update { $0.effectsLevel = .gentle }
        #expect(settings.values.lightEffects && settings.values.gentleEffects)
    }

    @Test func theStretchBeforeLiesOverThisOne() throws {
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000), start = try #require(TimeRange.month.start(from: now)), length = now.timeIntervalSince(start)
        let samples = [-length * 1.5, -length / 2, length / 2].map { Sample(date: start.addingTimeInterval($0), value: $0) }
        let earlier = TimeRange.month.previous(of: samples, now: now)
        #expect(earlier.map(\.value) == [-length / 2])
        #expect(abs(try #require(earlier.first).date.timeIntervalSince(start) - length / 2) < 1)
        #expect(TimeRange.all.previous(of: samples, now: now).isEmpty)
    }
}
