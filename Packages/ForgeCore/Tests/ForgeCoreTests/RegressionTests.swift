import Foundation
import Testing
@testable import ForgeCore

/// One test for each calculation bug found by the audit of 0.4.2.
@Suite struct RegressionTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)
    private var calendar: Calendar { var c = Calendar(identifier: .iso8601); c.timeZone = .gmt; return c }
    private func record(_ id: String, _ sets: [(Double, Int)], variant: String = "") -> ExerciseRecord {
        let d = ExerciseCatalog.definition(id)!
        return ExerciseRecord(exerciseID: id, name: d.name, kind: d.kind, isPerSide: d.isPerSide, bodyweightFraction: d.bodyweightFraction, muscles: d.muscles,
                              sets: sets.map { SetRecord(weightKg: $0.0, reps: $0.1) }, variant: variant)
    }
    private func session(_ daysAgo: Double, body: Double? = nil, _ exercises: ExerciseRecord...) -> SessionRecord {
        SessionRecord(date: now.addingTimeInterval(-86_400 * daysAgo), bodyweightKg: body, exercises: exercises)
    }

    @Test("B3: equal bench and row sets are an equal balance") func balance() throws {
        let sets = Array(repeating: (50.0, 10), count: 4)
        let history = (1...4).map { session(Double($0) * 7, record("barbell-bench-press", sets), record("barbell-row", sets)) }
        let a = VolumeAnalysis(sessions: history, weeks: 4, now: now, calendar: calendar)
        #expect(a.balances[0].share == 0.5 && a.balances[0].firstSets == 4)
        #expect(a.balances[2].share == 1)
    }

    @Test func everyExerciseHasOnePattern() {
        #expect(ExerciseCatalog.all.allSatisfy { MovementPattern($0.muscles) != nil })
        func pattern(_ id: String) -> MovementPattern? { MovementPattern(ExerciseCatalog.definition(id)!.muscles) }
        #expect(pattern("chest-dip") == .push && pattern("chin-up") == .pull && pattern("hammer-curl") == .pull && pattern("back-squat") == .quads)
        #expect(pattern("deadlift") == .hips && pattern("lateral-raise") == .upperOther && pattern("plank") == .core && pattern("hip-adduction") == .lowerOther)
        #expect(MovementPattern([]) == nil)
    }

    @Test("B4: a heavier body alone is no record") func bodyweightRecords() {
        #expect(StrengthAnalytics.records(sessions: [session(9, body: 80, record("pull-up", [(0, 8)])), session(2, body: 84, record("pull-up", [(0, 8)]))]).isEmpty)
        let better = StrengthAnalytics.records(sessions: [session(9, body: 80, record("pull-up", [(0, 8)])), session(2, body: 80, record("pull-up", [(0, 9)]))])
        #expect(Set(better.map(\.metric)) == [.mostReps, .estimatedOneRepMax])
        #expect(StrengthAnalytics.records(sessions: [session(9, body: 80, record("assisted-pull-up", [(20, 8)])), session(2, body: 84, record("assisted-pull-up", [(20, 8)]))]).isEmpty)
        #expect(StrengthAnalytics.records(sessions: [session(9, body: 80, record("assisted-pull-up", [(20, 8)])), session(2, body: 80, record("assisted-pull-up", [(15, 8)]))]).count == 1)
    }

    @Test func twoMachinesAreNotCompared() {
        let history = [session(9, record("leg-press", [(100, 10)], variant: "A")), session(2, record("leg-press", [(140, 10)], variant: "B"))]
        #expect(StrengthAnalytics.records(sessions: history).isEmpty)
        #expect(StrengthAnalytics.progression(.heaviestSet, exerciseID: "leg-press", variant: "A", sessions: history).map(\.value) == [100])
        #expect(history[1].performance(of: "leg-press", variant: "A") == nil)
    }

    @Test("B6: no progression after a long break") func longBreak() throws {
        let last = record("machine-chest-press", [(60, 12), (60, 12)])
        #expect(Coach.nextStep(for: last, previous: nil, daysSince: 7)?.action == .addWeight)
        let kept = try #require(Coach.nextStep(for: last, previous: nil, daysSince: 21))
        #expect(kept.action == .keep && kept.weightKg == 60 && kept.reps == 12)
        let lighter = try #require(Coach.nextStep(for: last, previous: nil, daysSince: 40))
        #expect(lighter.action == .lighter && lighter.weightKg == 52.5 && lighter.reason.contains("40 dni"))
        // Lighter means more help on an assisted machine, and never a heavier dumbbell.
        #expect(Coach.nextStep(for: record("assisted-pull-up", [(20, 8)]), previous: nil, daysSince: 40)?.weightKg == 25)
        #expect(Coach.nextStep(for: record("lateral-raise", [(1, 12)]), previous: nil, daysSince: 40)?.weightKg == 1)
        #expect(Coach.nextStep(for: record("plank", []), previous: nil, daysSince: 40) == nil)
        let plank = ExerciseRecord(exerciseID: "plank", name: "P", kind: .timed, muscles: [], sets: [SetRecord(seconds: 60)])
        #expect(Coach.nextStep(for: plank, previous: nil, daysSince: 40)?.seconds == 45)
    }

    @Test("B8: breakfast is not a protein shortage") func timeOfDay() {
        func ids(hour: Int, kcal: Double, protein: Double) -> [String] {
            let time = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: now)!
            return Coach.advice(.init(now: time, history: [], eaten: Macros(kcal: kcal, protein: protein), target: Macros(kcal: 2700, protein: 160)), calendar: calendar).map(\.id)
        }
        #expect(ids(hour: 9, kcal: 500, protein: 30).isEmpty)
        #expect(ids(hour: 21, kcal: 500, protein: 30) == ["protein", "calories"])
        #expect(ids(hour: 15, kcal: 300, protein: 10) == ["protein"] || ids(hour: 15, kcal: 300, protein: 10) == ["protein", "calories"])
    }

    @Test("B10: unknown load is said, not counted as zero") func missingBodyweight() {
        let s = session(1, record("pull-up", [(0, 8), (0, 6)]), record("crunch", [(0, 20)]))
        #expect(StrengthAnalytics.totals(s).setsWithoutLoad == 2)
        #expect(StrengthAnalytics.best(.sessionVolume, s.exercises[0], bodyweightKg: nil) == nil)
        #expect(StrengthAnalytics.best(.sessionVolume, s.exercises[0], bodyweightKg: 80) == 1120)
    }

    @Test("B17: fibre explains a difference in calories") func fibreAndCalories() {
        // Wheat bran as on an EU label, and the same carbohydrates counted with fibre.
        #expect(!Macros(kcal: 216, protein: 15.6, carbs: 21.7, fat: 4.3, fiber: 42.8).looksInconsistent)
        #expect(!Macros(kcal: 216, protein: 15.6, carbs: 64.5, fat: 4.3, fiber: 42.8).looksInconsistent)
        #expect(Macros(kcal: 640, protein: 12, carbs: 4).looksInconsistent && Macros(kcal: 64, protein: 12, carbs: 40, fat: 5).looksInconsistent)
    }
}
