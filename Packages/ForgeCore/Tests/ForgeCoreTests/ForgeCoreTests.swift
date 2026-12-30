import Foundation
import Testing
@testable import ForgeCore

private var calendar: Calendar {
    var c = Calendar(identifier: .iso8601)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}
private func day(_ n: Int) -> Date { Date(timeIntervalSince1970: 1_780_272_000 + Double(n) * 86_400) }
private func record(_ id: String, _ sets: [SetRecord]) -> ExerciseRecord {
    let d = ExerciseCatalog.definition(id)!
    return ExerciseRecord(exerciseID: id, name: d.name, kind: d.kind, isPerSide: d.isPerSide,
                          bodyweightFraction: d.bodyweightFraction, muscles: d.muscles, sets: sets)
}

@Suite struct StrengthTests {
    @Test func volumeCountsOnlyCompletedWorkingSets() {
        let bench = record("barbell-bench-press", [
            SetRecord(weightKg: 20, reps: 15, isWarmup: true),
            SetRecord(weightKg: 60, reps: 12), SetRecord(weightKg: 55, reps: 12), SetRecord(weightKg: 55, reps: 12),
            SetRecord(weightKg: 100, reps: 5, isCompleted: false),
        ])
        let totals = StrengthAnalytics.totals(SessionRecord(date: day(0), exercises: [bench]))
        #expect(totals == SessionTotals(volumeKg: 2040, sets: 3, reps: 36))
    }

    @Test func dumbbellVolumeCountsBothSides() {
        let curls = record("dumbbell-curl", [SetRecord(weightKg: 10, reps: 10)])
        #expect(StrengthAnalytics.totals(curls, bodyweightKg: nil).volumeKg == 200)
        #expect(StrengthAnalytics.best(.heaviestSet, curls, bodyweightKg: nil) == 10)
    }

    @Test func epley() {
        #expect(StrengthAnalytics.estimatedOneRepMax(loadKg: 100, reps: 1) == 100)
        #expect(abs(StrengthAnalytics.estimatedOneRepMax(loadKg: 90, reps: 10)! - 120) < 0.001)
        #expect(StrengthAnalytics.estimatedOneRepMax(loadKg: 50, reps: 13) == nil)
        #expect(StrengthAnalytics.estimatedOneRepMax(loadKg: 0, reps: 5) == nil)
    }

    @Test func bodyweightAndAssistedLoads() {
        let pull = record("pull-up", [SetRecord(weightKg: 10, reps: 5)])
        #expect(StrengthAnalytics.totals(pull, bodyweightKg: 80).volumeKg == 450)
        #expect(StrengthAnalytics.totals(pull, bodyweightKg: nil).volumeKg == 0)
        let assisted = record("assisted-pull-up", [SetRecord(weightKg: 30, reps: 10)])
        #expect(StrengthAnalytics.totals(assisted, bodyweightKg: 80).volumeKg == 500)
        let crunch = record("crunch", [SetRecord(reps: 20)])
        #expect(StrengthAnalytics.totals(crunch, bodyweightKg: 80).volumeKg == 0)
    }

    @Test func timedSetsHaveNoRepsOrVolume() {
        let plank = record("plank", [SetRecord(reps: 3, seconds: 60)])
        #expect(StrengthAnalytics.totals(plank, bodyweightKg: 80) == SessionTotals(volumeKg: 0, sets: 1, reps: 0))
        #expect(StrengthAnalytics.best(.longestHold, plank, bodyweightKg: nil) == 60)
        #expect(StrengthAnalytics.best(.heaviestSet, plank, bodyweightKg: nil) == nil)
    }

    @Test func recordsNeedABaselineAndMustBeBeaten() {
        let sessions = [60.0, 60, 65].enumerated().map { i, w in
            SessionRecord(date: day(i), exercises: [record("barbell-bench-press", [SetRecord(weightKg: w, reps: 5)])])
        }
        let records = StrengthAnalytics.records(sessions: sessions.shuffled())
        #expect(records.count == 2)
        #expect(records.allSatisfy { $0.sessionID == sessions[2].id })
        #expect(records.first { $0.metric == .heaviestSet }?.previousValue == 60)
    }

    @Test func progressionMergesRepeatedExerciseAndSorts() {
        let a = SessionRecord(date: day(3), exercises: [
            record("leg-press", [SetRecord(weightKg: 100, reps: 10)]), record("leg-press", [SetRecord(weightKg: 120, reps: 8)]),
        ])
        let b = SessionRecord(date: day(1), exercises: [record("leg-press", [SetRecord(weightKg: 90, reps: 10)])])
        #expect(StrengthAnalytics.progression(.heaviestSet, exerciseID: "leg-press", sessions: [a, b]).map(\.value) == [90, 120])
    }
}

@Suite struct MuscleTests {
    @Test func primaryAndSecondaryWeights() {
        let session = SessionRecord(date: day(0), exercises: [
            record("machine-chest-press", Array(repeating: SetRecord(weightKg: 50, reps: 10), count: 4)),
            record("triceps-pushdown", Array(repeating: SetRecord(weightKg: 20, reps: 10), count: 3)),
        ])
        let loads = MuscleAnalytics.loads([session])
        #expect(loads[.chest]?.effectiveSets == 4)
        #expect(loads[.triceps]?.effectiveSets == 5)
        #expect(loads[.triceps]?.rawSets == 7)
        #expect(loads[.triceps]?.strongestRole == .primary)
        #expect(loads[.frontDelts]?.strongestRole == .secondary)
        #expect(loads[.quads] == nil)
        #expect(MuscleAnalytics.loads([session], weighting: .init(primary: 1, secondary: 0))[.frontDelts]?.effectiveSets == 0)
    }

    @Test func highlightsFollowRoleAndVolume() {
        let session = SessionRecord(date: day(0), exercises: [record("lat-pulldown", [SetRecord(weightKg: 50, reps: 10)])])
        let loads = MuscleAnalytics.loads([session])
        let map = MuscleHighlighter(primaryIntensity: 0.9, secondaryIntensity: 0.3).byRole(loads)
        #expect(map[.lats] == 0.9 && map[.biceps] == 0.3 && map[.chest] == nil)
        let weekly = MuscleHighlighter().byVolume(loads, weeklyTarget: 1)
        #expect(weekly[.lats] == 1 && weekly[.biceps]! < 1)
    }

    @Test func unfinishedExerciseLightsNothing() {
        let session = SessionRecord(date: day(0), exercises: [record("leg-press", [SetRecord(weightKg: 50, reps: 10, isCompleted: false)])])
        #expect(MuscleAnalytics.loads([session]).isEmpty)
    }

    @Test func frequencyCountsSessions() {
        let s = (0..<2).map { SessionRecord(date: day($0), exercises: [record("leg-press", [SetRecord(weightKg: 50, reps: 10)])]) }
        #expect(MuscleAnalytics.loads(s)[.quads]?.frequency == 2)
        #expect(!MuscleAnalytics.undertrained(MuscleAnalytics.loads(s), weeklyTarget: 5).contains(.quads))
        #expect(MuscleAnalytics.undertrained([:], weeklyTarget: 10).contains(.chest))
    }
}

@Suite struct CatalogTests {
    @Test func isConsistent() {
        #expect(Set(ExerciseCatalog.all.map(\.id)).count == ExerciseCatalog.all.count)
        for e in ExerciseCatalog.all {
            #expect(e.muscles.contains { $0.role == .primary }, "\(e.id)")
            #expect(Set(e.muscles.map(\.muscle)).count == e.muscles.count, "\(e.id)")
            #expect(e.instructions.count == 3, "\(e.id)")
            if e.kind == .assisted { #expect(e.bodyweightFraction > 0) }
        }
        #expect(Set(ExerciseCatalog.all.flatMap(\.muscles).filter { $0.role == .primary }.map(\.muscle))
            .isSuperset(of: Set(MuscleGroup.allCases).subtracting([.rotatorCuff])))
    }
}

@Suite struct AnatomyTests {
    @Test func everyMuscleIsVisibleAndTappable() {
        #expect(Set(AnatomyData.layers.map(\.muscle)) == Set(MuscleGroup.allCases))
        for side in BodySide.allCases {
            let map = side == .front ? Anatomy.frontHits : Anatomy.backHits
            #expect(map.cells.count == map.width * map.height)
            for layer in Anatomy.layers(side) {
                let code = Int8(AnatomyData.groups.firstIndex(of: layer.muscle)! + 1)
                #expect(map.cells.contains(code), "\(layer.id)")
            }
        }
    }

    @Test func tapsHitTheRightMuscle() {
        #expect(Anatomy.muscle(atX: 0.38, y: 0.24, side: .front) == .chest)
        #expect(Anatomy.muscle(atX: 0.34, y: 0.62, side: .front) == .quads)
        #expect(Anatomy.muscle(atX: 0.35, y: 0.33, side: .back) == .lats)
        #expect(Anatomy.muscle(atX: 0.35, y: 0.80, side: .back) == .calves)
        #expect(Anatomy.muscle(atX: 0.02, y: 0.05, side: .front) == nil)
        #expect(Anatomy.muscle(atX: 1.4, y: 0.5, side: .front) == nil)
    }
}

@Suite struct TrendTests {
    @Test func smoothingAndChange() {
        let flat = (0..<10).map { Sample(date: day($0), value: 80) }
        #expect(Trends.smoothed(flat).allSatisfy { abs($0.value - 80) < 1e-9 })
        #expect(Trends.change(flat, since: nil) == 0)
        let spike = Trends.smoothed(flat + [Sample(date: day(10), value: 83)]).last!.value
        #expect(spike > 80 && spike < 81)
        #expect(Trends.change([flat[0]], since: nil) == nil)
    }

    @Test func weeksAndStreak() {
        // day(0) is Monday 1 June 2026.
        #expect(calendar.component(.weekday, from: day(0)) == 2)
        let dates = [0, 2, 4, 7, 9, 11, 14].map(day)
        #expect(Trends.weeklyCounts(dates, weeks: 3, now: day(14), calendar: calendar).map(\.count) == [3, 3, 1])
        #expect(Trends.weekStreak(dates, goal: 3, now: day(14), calendar: calendar) == 2)
        #expect(Trends.weekStreak(dates, goal: 1, now: day(14), calendar: calendar) == 3)
        #expect(Trends.weekStreak(dates, goal: 1, now: day(28), calendar: calendar) == 0)
        #expect(Trends.weekStreak([], goal: 3, now: day(0), calendar: calendar) == 0)
    }

    @Test func adherenceStartsWhenSupplementWasAdded() {
        let taken = [day(8), day(9), day(9)]
        #expect(Trends.adherence(takenOn: taken, since: day(8), now: day(9), days: 30, calendar: calendar) == 1)
        #expect(Trends.adherence(takenOn: taken, since: day(0), now: day(9), days: 30, calendar: calendar) == 0.2)
    }

    @Test func ranges() {
        #expect(TimeRange.week.start(from: day(6), calendar: calendar) == day(0))
        #expect(TimeRange.all.start(from: day(6), calendar: calendar) == nil)
    }
}

@Suite struct UnitAndNutritionTests {
    @Test func polishPlurals() {
        #expect([1, 2, 5, 12, 22, 25, 101].map(Plural.sets) == ["1 seria", "2 serie", "5 serii", "12 serii", "22 serie", "25 serii", "101 serii"])
        #expect([1, 2, 5].map(Plural.setsAsObject) == ["1 serię", "2 serie", "5 serii"])
    }

    @Test func numbers() {
        #expect(NumberText.parse("62,5") == 62.5 && NumberText.parse(" 60 ") == 60)
        #expect(NumberText.parse("-5") == nil && NumberText.parse("1.2.3") == nil && NumberText.parse("nan") == nil && NumberText.parse("") == nil)
        #expect(NumberText.duration(95) == "1:35" && NumberText.duration(3661) == "1:01:01")
        let kg = WeightUnit.lb.toKg(WeightUnit.lb.fromKg(100))
        #expect(abs(kg - 100) < 1e-9)
    }

    @Test func targets() throws {
        let t = try #require(NutritionPlanner.suggestedTargets(weightKg: 80, heightCm: 180, age: 30, sex: .male, activity: .moderate, goal: .maintenance))
        // Mifflin: 800 + 1125 - 150 + 5 = 1780; × 1.55 = 2759
        #expect(t.kcal == 2760 && t.protein == 128)
        #expect(abs(t.energyFromMacros - t.kcal) < 10)
        #expect(NutritionPlanner.suggestedTargets(weightKg: 0, heightCm: 180, age: 30, sex: .male, activity: .light, goal: .fatLoss) == nil)
    }

    @Test func portions() {
        let skyr = Macros(kcal: 64, protein: 12, carbs: 4, fat: 0)
        #expect(skyr.scaled(toAmount: 150).kcal == 96 && skyr.scaled(toAmount: 150).protein == 18)
        #expect(!skyr.looksInconsistent && Macros(kcal: 640, protein: 12, carbs: 4).looksInconsistent)
    }
}
