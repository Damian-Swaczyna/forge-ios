import Foundation
import Testing
@testable import ForgeCore

private let calendar: Calendar = {
    var c = Calendar(identifier: .iso8601)
    c.timeZone = TimeZone(identifier: "Europe/Warsaw")!
    return c
}()
private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: "\(text)T17:00:00Z")! }
private let now = date("2027-01-05")
private func target(_ id: String, _ sets: Int = 3) -> PlanTarget {
    let d = ExerciseCatalog.definition(id)!
    return PlanTarget(exerciseID: id, name: d.name, kind: d.kind, sets: sets, low: d.kind == .cardio ? 1200 : 8, high: d.kind == .cardio ? 1200 : 12)
}
private func done(_ id: String, _ sets: Int, _ day: String, rest: Int? = nil) -> SessionRecord {
    let d = ExerciseCatalog.definition(id)!
    return SessionRecord(date: date(day), exercises: [ExerciseRecord(exerciseID: id, name: d.name, kind: d.kind, muscles: d.muscles, sets: (0..<sets).map { _ in SetRecord(weightKg: 50, reps: 10, restedSeconds: rest) })])
}
/// Accessories stand first on purpose: cutting from the end would keep the wrong ones.
private let day = [target("triceps-pushdown", 4), target("lateral-raise", 4), target("barbell-curl"), target("pec-fly-machine", 4), target("machine-chest-press", 4), target("lat-pulldown", 4), target("leg-press", 4)]
private func short(_ minutes: Int, _ targets: [PlanTarget] = day, sessions: [SessionRecord] = [], wanted: Set<String> = []) -> ShortWorkout {
    ShortWorkout(targets, minutes: minutes, context: .init(sessions: sessions, now: now, calendar: calendar, clock: WorkoutClock(sessions: sessions), wanted: wanted))
}

@Suite struct ShortWorkoutTests {
    @Test func compoundLiftsAreToldFromAccessories() {
        for id in ["machine-chest-press", "lat-pulldown", "leg-press", "back-squat", "deadlift", "overhead-press", "romanian-deadlift", "hip-thrust", "seated-cable-row", "push-up"] { #expect(ExerciseCatalog.definition(id)!.muscles.isCompound, "\(id)") }
        for id in ["pec-fly-machine", "lateral-raise", "leg-extension", "leg-curl", "barbell-curl", "triceps-pushdown", "standing-calf-raise", "crunch", "rear-delt-fly", "hip-abduction"] { #expect(!ExerciseCatalog.definition(id)!.muscles.isCompound, "\(id)") }
    }

    @Test(arguments: [30, 45, 60]) func itFitsTheTimeAndKeepsTheBigLifts(_ minutes: Int) {
        let s = short(minutes), ids = Set(s.kept.map(\.id))
        #expect(s.fullSeconds > 60 * 60 && s.fits && s.seconds > (minutes - 8) * 60, "\(s.seconds / 60) min")
        #expect(ids.isSuperset(of: ["machine-chest-press", "lat-pulldown", "leg-press"]))
        #expect(s.kept.map(\.target) == day.filter { ids.contains($0.exerciseID) }, "The order of the plan stays")
        #expect(s.items.allSatisfy { ($0.sets == $0.target.sets) == ($0.reason == nil) && $0.sets != 1 }, "Every change has its reason")
        #expect(s.targets.allSatisfy { t in day.contains { $0.exerciseID == t.exerciseID && $0.sets >= t.sets } })
    }
    @Test func moreTimeMeansMoreWork() {
        let sets = [30, 45, 60].map { short($0).targets.map(\.sets).reduce(0, +) }
        #expect(sets[0] < sets[1] && sets[1] < sets[2], "\(sets)")
        let all = short(200)
        #expect(all.targets == day && all.adjustment.changes.isEmpty)
    }
    @Test func musclesOfYesterdayAndFinishedGoalsWait() {
        // Two equal exercises: the legs had their work yesterday, so they wait.
        let two = [target("machine-chest-press", 4), target("leg-press", 4), target("lat-pulldown", 4)]
        let s = ShortWorkout(two, minutes: 22, context: .init(sessions: [done("leg-press", 8, "2027-01-04")], now: now, calendar: calendar))
        #expect(s.items[1].sets < s.items[0].sets && s.items[1].sets <= s.items[2].sets, "\(s.items.map(\.sets))")
        let curl = short(45, sessions: [done("barbell-curl", 10, "2027-01-01")]).items.first { $0.id == "barbell-curl" }!
        #expect(curl.isRemoved && curl.reason!.contains("10 z 10"), "\(curl.reason ?? "")")
    }
    @Test func aWantedWeightAndCardio() {
        let plain = short(45).items.first { $0.id == "pec-fly-machine" }!.sets, wanted = short(45, wanted: ["pec-fly-machine"]).items.first { $0.id == "pec-fly-machine" }!.sets
        #expect(wanted >= max(2, plain))
        let run = short(45, [target("leg-press"), target("treadmill-run", 1), target("lat-pulldown"), target("machine-chest-press")])
        #expect(run.items[1].isRemoved && run.items[1].reason!.hasPrefix("Cardio"))
    }
    @Test func theClockCountsRestsWarmUpsAndKinds() {
        let muscles: (String) -> [MuscleInvolvement] = { ExerciseCatalog.definition($0)!.muscles }
        let press = target("machine-chest-press"), fly = target("pec-fly-machine")
        let usual = WorkoutClock(defaultRest: 90)
        #expect(usual.seconds([(press, 3)], muscles: muscles) - usual.seconds([(fly, 3)], muscles: muscles) == WorkoutClock.warmUp)
        #expect(usual.seconds([(press, 3), (target("incline-bench-press"), 3)], muscles: muscles) < 2 * usual.seconds([(press, 3)], muscles: muscles), "One warm-up for the upper body")
        #expect(WorkoutClock(defaultRest: 90, restByExercise: [press.exerciseID: 180]).seconds([(press, 3)], muscles: muscles) == usual.seconds([(press, 3)], muscles: muscles) + 180)
        let measured = WorkoutClock(sessions: [done(press.exerciseID, 4, "2027-01-01", rest: 200)], defaultRest: 90)
        #expect(measured.isMeasured(press.exerciseID) && measured.seconds([(press, 3)], muscles: muscles) == WorkoutClock.start + WorkoutClock.warmUp + 45 + 400)
        #expect(!WorkoutClock(sessions: [done(press.exerciseID, 3, "2027-01-01", rest: 200)]).isMeasured(press.exerciseID), "Two rests are too few")
        #expect(usual.seconds([], muscles: muscles) == 0)
    }
    @Test func theUserHasTheLastWord() {
        var s = short(30)
        let gone = s.items.first(where: \.isRemoved)!.id, before = s.seconds
        s.set(s.items.first { $0.id == gone }!.target.sets, for: gone)
        #expect(s.seconds > before && s.items.first { $0.id == gone }?.reason == nil && !s.adjustment.changes.contains { $0.exerciseID == gone })
        s.set(0, for: "leg-press")
        #expect(s.adjustment.changes.first { $0.exerciseID == "leg-press" }?.reason == "Twoja zmiana" && !s.targets.contains { $0.exerciseID == "leg-press" })
    }
    @Test func unknownAndEmptyDays() {
        #expect(short(30, []).targets.isEmpty)
        let own = [PlanTarget(exerciseID: "own-1", name: "Własne", sets: 20), target("leg-press", 4)]
        #expect(short(30, own).fits && !short(30, own).targets.isEmpty)
        #expect(short(30, [PlanTarget(exerciseID: "own-1", name: "Własne", sets: 20)]).targets.first?.sets ?? 0 >= 2, "One long exercise only gets shorter")
    }
    @Test func adjustmentsSurviveSaving() throws {
        let a = short(30).adjustment
        #expect(try JSONDecoder().decode(WorkoutAdjustment.self, from: JSONEncoder().encode(a)) == a && a.title == "Krótszy trening, 30 min")
    }
}

@Suite struct AvoidMuscleTests {
    private let all = ExerciseCatalog.all.map { Swap.Option(id: $0.id, kind: $0.kind, muscles: $0.muscles) }
    private func avoid(_ muscles: [MuscleGroup], _ level: AvoidMuscle.Level = .skip, _ targets: [PlanTarget] = day, available: [Swap.Option]? = nil) -> AvoidMuscle {
        AvoidMuscle(targets, avoiding: muscles, level: level, available: available ?? all, sessions: [done("pullover-machine", 3, "2026-12-20")])
    }
    private func targets(_ a: AvoidMuscle) -> [PlanTarget] { a.targets(name: { ExerciseCatalog.definition($0)!.name }, kind: { ExerciseCatalog.definition($0)!.kind }) }

    @Test(arguments: MuscleGroup.allCases) func nothingLoadsASkippedMuscle(_ muscle: MuscleGroup) {
        let a = avoid([muscle])
        for t in targets(a) { #expect(ExerciseCatalog.definition(t.exerciseID)!.muscles.involvement(of: muscle) == nil, "\(t.name)") }
        for item in a.items { for id in item.alternatives { #expect(AvoidMuscle.load(ExerciseCatalog.definition(id)!.muscles, on: [muscle]) == .none) } }
        #expect(Set(targets(a).map(\.exerciseID)).count == targets(a).count)
    }
    @Test func helpingMusclesCountAndAlternativesMakeSense() {
        let a = avoid([.biceps])
        // A pulldown needs the biceps, a pullover trains the same back without it. It was done before, so it comes first.
        let pull = a.items.first { $0.id == "lat-pulldown" }!
        #expect(pull.load == .clear && pull.choice == .swap("pullover-machine"))
        // Another curl would hurt the same place.
        let curl = a.items.first { $0.id == "barbell-curl" }!
        #expect(curl.load == .main)
        if case .swap(let id) = curl.choice { Issue.record("A curl became \(id)") }
        #expect(a.items.first { $0.id == "leg-press" }?.isTouched == false)
        #expect(a.adjustment(note: " od wczoraj ", name: { $0 }).changes.count == 2 && a.adjustment(note: " od wczoraj ", name: { $0 }).note == "od wczoraj")
    }
    @Test func limitingKeepsMoreThanSkipping() {
        let limit = avoid([.triceps], .limit), skip = avoid([.triceps])
        #expect(limit.items.first { $0.id == "machine-chest-press" }?.choice == .fewer(2))
        #expect(targets(limit).count >= targets(skip).count)
        for t in targets(limit) { #expect(AvoidMuscle.load(ExerciseCatalog.definition(t.exerciseID)!.muscles, on: [.triceps]) != .main) }
        #expect(avoid([.forearms], .limit, [target("triceps-pushdown")]).items[0].choice == .keep, "A slight part stays")
    }
    @Test func withoutARealAlternativeItIsSkipped() {
        #expect(avoid([.chest], available: [all.first { $0.id == "barbell-bench-press" }!]).items.first { $0.id == "machine-chest-press" }?.choice == .skip)
        #expect(avoid([.quads, .glutes], .skip, [target("leg-press")]).items[0].choice == .skip)
        let own = AvoidMuscle([PlanTarget(exerciseID: "own-1", name: "Własne")], avoiding: [.chest], level: .skip, available: all, sessions: [])
        #expect(own.items[0].load == nil && own.items[0].choice == .keep && own.items[0].isTouched, "Unknown muscles are said, not guessed")
    }
    @Test func theUserDecidesAndTwoNeverBecomeOne() {
        var a = avoid([.biceps], .skip, [target("lat-pulldown"), target("close-grip-pulldown"), target("leg-press")])
        let swaps = a.items.compactMap { item in if case .swap(let id) = item.choice { id } else { nil } }
        #expect(Set(swaps).count == swaps.count)
        a.choose(.keep, for: "lat-pulldown")
        #expect(targets(a).contains { $0.exerciseID == "lat-pulldown" })
    }
}
