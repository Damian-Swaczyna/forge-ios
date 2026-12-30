import Foundation
import Testing
@testable import ForgeCore

private func calendar(_ zone: String) -> Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: zone)!
    return c
}

@Suite struct DayKeyTests {
    @Test func aDayStaysTheSameInEveryTimeZone() throws {
        let warsaw = calendar("Europe/Warsaw")
        let midnight = try #require(DayKey.date(from: 20261229, calendar: warsaw))
        #expect(DayKey.key(for: midnight, calendar: warsaw) == 20261229)
        #expect(DayKey.key(for: midnight.addingTimeInterval(86_399), calendar: warsaw) == 20261229)
        // Old meals only have the moment of midnight. It has to give the right day after a journey too.
        for zone in ["Europe/Warsaw", "Europe/London", "America/New_York", "Asia/Tokyo", "America/Los_Angeles"] {
            #expect(DayKey.key(forStoredMidnight: midnight, calendar: calendar(zone)) == 20261229, "\(zone)")
        }
    }

    @Test func clockChangesAndBadNumbers() throws {
        let warsaw = calendar("Europe/Warsaw")
        for key in [20260329, 20261025, 20240229, 20261231, 20270101] {
            let date = try #require(DayKey.date(from: key, calendar: warsaw))
            #expect(DayKey.key(for: date, calendar: warsaw) == key && DayKey.key(forStoredMidnight: date, calendar: warsaw) == key)
        }
        #expect(DayKey.date(from: 0) == nil && DayKey.date(from: 20261301) == nil && DayKey.date(from: 20250229) == nil && DayKey.date(from: -5) == nil)
        // The user's calendar may count years differently. Stored days must not.
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = warsaw.timeZone
        #expect(DayKey.key(for: try #require(DayKey.date(from: 20261229, calendar: warsaw)), calendar: buddhist) == 20261229)
    }
}

@Suite struct NutritionValueTests {
    @Test func portionsAndUnknownValues() {
        #expect(Macros(protein: 20).scaled(toAmount: 150).protein == 30)
        #expect(Macros(kcal: 100).scaled(toAmount: 0) == Macros())
        #expect(Nutrient.list("protein,fiber,nonsense") == [.protein, .fiber] && Nutrient.list("").isEmpty)
        #expect(Nutrient.text([.fiber, .protein]) == "protein,fiber")
    }

    @Test func incompleteProteinGivesNoAdvice() {
        var c = Coach.Context(now: Calendar.current.date(bySettingHour: 21, minute: 0, second: 0, of: .now)!, history: [], eaten: Macros(kcal: 2600, protein: 60), target: Macros(kcal: 2700, protein: 160))
        #expect(Coach.advice(c).map(\.id) == ["protein"])
        c.isProteinIncomplete = true
        #expect(Coach.advice(c).isEmpty)
    }
}

/// The reviewed main muscles of every built-in exercise. A change here has to be a decision, not an accident.
@Suite struct MappingTests {
    private let mains: [String: Set<MuscleGroup>] = [
        "machine-chest-press": [.chest], "barbell-bench-press": [.chest], "incline-bench-press": [.chest], "dumbbell-bench-press": [.chest],
        "incline-dumbbell-press": [.chest], "pec-fly-machine": [.chest], "cable-fly": [.chest], "push-up": [.chest],
        "chest-dip": [.chest, .triceps], "assisted-dip": [.chest, .triceps],
        "lat-pulldown": [.lats], "seated-cable-row": [.lats, .rhomboids], "barbell-row": [.lats, .rhomboids], "dumbbell-row": [.lats],
        "pull-up": [.lats], "assisted-pull-up": [.lats], "chin-up": [.lats, .biceps], "face-pull": [.rearDelts], "back-extension": [.lowerBack],
        "deadlift": [.glutes, .hamstrings, .lowerBack],
        "overhead-press": [.frontDelts], "shoulder-press-machine": [.frontDelts], "dumbbell-shoulder-press": [.frontDelts],
        "lateral-raise": [.sideDelts], "cable-lateral-raise": [.sideDelts], "rear-delt-fly": [.rearDelts], "shrug": [.traps],
        "barbell-curl": [.biceps], "dumbbell-curl": [.biceps], "hammer-curl": [.biceps, .forearms], "cable-curl": [.biceps],
        "triceps-pushdown": [.triceps], "overhead-triceps-extension": [.triceps], "skull-crusher": [.triceps], "wrist-curl": [.forearms],
        "back-squat": [.quads, .glutes], "goblet-squat": [.quads, .glutes], "leg-press": [.quads, .glutes], "hack-squat": [.quads],
        "leg-extension": [.quads], "leg-curl": [.hamstrings], "romanian-deadlift": [.hamstrings, .glutes], "hip-thrust": [.glutes],
        "walking-lunge": [.quads, .glutes], "hip-adduction": [.adductors], "hip-abduction": [.glutes],
        "standing-calf-raise": [.calves], "seated-calf-raise": [.calves], "tibialis-raise": [.tibialis],
        "iso-lateral-pulldown": [.lats], "straight-arm-pulldown": [.lats], "rear-delt-machine": [.rearDelts], "machine-biceps-curl": [.biceps], "machine-triceps-press": [.triceps],
        "crunch": [.abs], "cable-crunch": [.abs], "hanging-leg-raise": [.abs], "russian-twist": [.obliques], "plank": [.abs], "side-plank": [.obliques],
        // Added in 0.7.1.
        "incline-chest-press-machine": [.chest], "decline-chest-press-machine": [.chest], "decline-bench-press": [.chest], "smith-bench-press": [.chest],
        "dumbbell-fly": [.chest], "dumbbell-pullover": [.chest, .lats], "low-cable-fly": [.chest], "close-grip-pulldown": [.lats],
        "pullover-machine": [.lats], "seated-row-machine": [.lats, .rhomboids], "one-arm-cable-row": [.lats], "t-bar-row": [.lats, .rhomboids],
        "incline-dumbbell-row": [.lats, .rhomboids], "back-extension-machine": [.lowerBack], "smith-shoulder-press": [.frontDelts], "arnold-press": [.frontDelts],
        "front-raise": [.frontDelts], "lateral-raise-machine": [.sideDelts], "cable-rear-delt-fly": [.rearDelts], "barbell-shrug": [.traps],
        "upright-row": [.sideDelts, .traps], "cable-external-rotation": [.rotatorCuff], "preacher-curl": [.biceps], "reverse-curl": [.forearms, .biceps],
        "incline-dumbbell-curl": [.biceps], "concentration-curl": [.biceps], "rope-hammer-curl": [.biceps, .forearms], "machine-triceps-extension": [.triceps],
        "dumbbell-triceps-extension": [.triceps], "triceps-kickback": [.triceps], "close-grip-bench-press": [.triceps], "bench-dip": [.triceps],
        "front-squat": [.quads, .glutes], "smith-squat": [.quads, .glutes], "horizontal-leg-press": [.quads, .glutes], "lying-leg-curl": [.hamstrings],
        "dumbbell-romanian-deadlift": [.hamstrings, .glutes], "sumo-deadlift": [.glutes, .quads, .adductors], "hip-thrust-machine": [.glutes], "glute-kickback-machine": [.glutes],
        "cable-glute-kickback": [.glutes], "bulgarian-split-squat": [.quads, .glutes], "step-up": [.quads, .glutes], "kettlebell-swing": [.glutes, .hamstrings],
        "leg-press-calf-raise": [.calves], "ab-crunch-machine": [.abs], "captains-chair-leg-raise": [.abs], "lying-leg-raise": [.abs],
        "ab-wheel": [.abs], "rotary-torso-machine": [.obliques], "cable-woodchop": [.obliques], "treadmill-run": [.quads, .hamstrings, .calves],
        "treadmill-walk": [.glutes, .calves], "elliptical": [.quads, .glutes], "stationary-bike": [.quads], "recumbent-bike": [.quads],
        "air-bike": [.quads, .glutes], "rowing-ergometer": [.quads, .lats, .glutes], "stair-climber": [.glutes, .quads], "ski-ergometer": [.lats, .triceps, .abs],
        "jump-rope": [.calves], "outdoor-run": [.quads, .hamstrings, .calves], "outdoor-walk": [.glutes, .calves], "outdoor-cycling": [.quads],
        "swimming": [.lats, .frontDelts],
    ]

    @Test func everyMappingIsReviewed() {
        #expect(Set(mains.keys) == Set(ExerciseCatalog.all.map(\.id)))
        for e in ExerciseCatalog.all {
            #expect(Set(e.muscles.filter { $0.role == .primary }.map(\.muscle)) == mains[e.id], "\(e.id)")
            #expect(e.muscles.allSatisfy { $0.contribution > 0 && $0.contribution <= 1 }, "\(e.id)")
            // A main muscle always counts in full.
            #expect(e.muscles.allSatisfy { $0.role == .secondary || $0.contribution == 1 }, "\(e.id)")
            // Every muscle can be drawn on at least one side.
            #expect(e.muscles.allSatisfy { m in BodySide.allCases.contains { side in Anatomy.layers(side).contains { $0.muscle == m.muscle } } }, "\(e.id)")
        }
    }

    @Test func helpersFollowTheMovement() {
        func helpers(_ id: String) -> Set<MuscleGroup> { Set(ExerciseCatalog.definition(id)!.muscles.filter { $0.role == .secondary }.map(\.muscle)) }
        for id in ["machine-chest-press", "barbell-bench-press", "incline-bench-press", "dumbbell-bench-press", "incline-dumbbell-press"] { #expect(helpers(id) == [.frontDelts, .triceps], "\(id)") }
        for id in ["lat-pulldown", "pull-up", "assisted-pull-up", "chin-up"] { #expect(helpers(id).isSuperset(of: [.rhomboids, .rearDelts]), "\(id)") }
        for id in ["lat-pulldown", "pull-up", "barbell-row", "seated-cable-row", "dumbbell-row"] { #expect(helpers(id).contains(.biceps), "\(id)") }
        #expect(helpers("leg-press").contains(.hamstrings) && helpers("overhead-press").isSuperset(of: [.sideDelts, .triceps]))
    }
}

@Suite struct MuscleMapTests {
    private func record(_ id: String, sets: Int, warmups: Int = 0) -> ExerciseRecord {
        let d = ExerciseCatalog.definition(id)!
        return ExerciseRecord(exerciseID: id, name: d.name, kind: d.kind, isPerSide: d.isPerSide, bodyweightFraction: d.bodyweightFraction, muscles: d.muscles,
                              sets: (0..<warmups).map { _ in SetRecord(weightKg: 20, reps: 10, isWarmup: true) } + (0..<sets).map { _ in SetRecord(weightKg: 50, reps: 10) })
    }
    private func session(_ exercises: ExerciseRecord...) -> SessionRecord { SessionRecord(date: .now, exercises: exercises) }

    @Test func aHelperIsNeverWorthAMainMuscle() throws {
        let loads = MuscleAnalytics.loads([session(record("machine-chest-press", sets: 4, warmups: 2))])
        #expect(loads[.chest]?.effectiveSets == 4 && loads[.triceps]?.effectiveSets == 2 && loads[.triceps]?.rawSets == 4)
        let week = MuscleHighlighter().byVolume(loads, weeklyTarget: 10)
        #expect(try #require(week[.chest]) > #require(week[.triceps]))
    }

    @Test func aWeekAddsUpWithoutCountingTwice() {
        let a = session(record("machine-chest-press", sets: 3), record("triceps-pushdown", sets: 3)), b = session(record("machine-chest-press", sets: 3))
        let week = MuscleAnalytics.loads([a, b])
        #expect(week[.chest]?.effectiveSets == 6 && week[.chest]?.frequency == 2)
        // 3 sets of its own and half of 6 presses.
        #expect(week[.triceps]?.effectiveSets == 6 && week[.triceps]?.frequency == 2)
        // The same exercise twice in one workout is one visit.
        let twice = MuscleAnalytics.loads([session(record("leg-press", sets: 2), record("leg-press", sets: 2))])
        #expect(twice[.quads]?.effectiveSets == 4 && twice[.quads]?.frequency == 1)
    }

    @Test func emptyWorkoutsAndUnmappedExercisesLightNothing() {
        #expect(MuscleAnalytics.loads([]).isEmpty && MuscleAnalytics.loads([session()]).isEmpty)
        let unmapped = ExerciseRecord(exerciseID: "x", name: "Bez mięśni", kind: .weighted, muscles: [], sets: [SetRecord(weightKg: 50, reps: 10)])
        #expect(MuscleAnalytics.loads([session(unmapped)]).isEmpty)
        // It still counts as training.
        #expect(StrengthAnalytics.totals(session(unmapped)).volumeKg == 500)
        #expect(MuscleHighlighter().byVolume([:], weeklyTarget: 0).isEmpty)
    }

    @Test func suggestionsKeepTheirWeights() {
        let known: [MuscleInvolvement] = [.init(.chest, .primary), .init(.triceps, .secondary, contribution: 0.6), .init(.frontDelts, .secondary, contribution: 0.8)]
        // Unchanged, changed role, removed and added.
        let saved = MuscleInvolvement.list([.chest: .primary, .triceps: .secondary, .frontDelts: .primary, .abs: .secondary], keeping: known)
        #expect(Dictionary(uniqueKeysWithValues: saved.map { ($0.muscle, $0.contribution) }) == [.chest: 1, .triceps: 0.6, .frontDelts: 1, .abs: 1])
        #expect(MuscleInvolvement.list([.chest: .primary], keeping: known) == [known[0]])
    }

    @Test func ownExercisesUseTheirOwnShares() {
        let own = ExerciseRecord(exerciseID: "own", name: "Moja maszyna", kind: .weighted, muscles: [.init(.quads, .primary), .init(.glutes, .secondary, contribution: 0.6)],
                                 sets: [SetRecord(weightKg: 50, reps: 10), SetRecord(weightKg: 50, reps: 10)])
        let loads = MuscleAnalytics.loads([session(own)])
        #expect(loads[.quads]?.effectiveSets == 2 && abs((loads[.glutes]?.effectiveSets ?? 0) - 0.6) < 1e-9)
    }
}
