import Foundation
import Testing
@testable import ForgeCore

private let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Europe/Warsaw")!
    c.firstWeekday = 2
    return c
}()
private let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 20))!
private func ago(_ days: Double) -> Date { now.addingTimeInterval(-days * 86_400) }
private func lift(_ sets: [SetRecord], variant: String = "") -> ExerciseRecord { lift("machine-chest-press", sets, variant: variant) }
private func lift(_ id: String, _ sets: [SetRecord], variant: String = "") -> ExerciseRecord {
    let e = ExerciseCatalog.definition(id)!
    return ExerciseRecord(exerciseID: id, name: e.name, kind: e.kind, isPerSide: e.isPerSide, bodyweightFraction: e.bodyweightFraction, muscles: e.muscles, sets: sets, variant: variant)
}
private func session(_ days: Double, _ exercises: ExerciseRecord...) -> SessionRecord { SessionRecord(date: ago(days), exercises: exercises) }
private func three(_ kg: Double, _ reps: [Int], rest: Int? = nil) -> [SetRecord] { reps.enumerated().map { SetRecord(weightKg: kg, reps: $1, restedSeconds: $0 == 0 ? nil : rest) } }

@Suite struct StallCheckTests {
    private func snapshot(every days: Double, _ sets: [SetRecord], food: [AgentSnapshot.FoodDay] = [], sleep: [TracedSample] = [], target: Double = 10) -> AgentSnapshot {
        AgentSnapshot(now: now, calendar: calendar, sessions: (0..<10).map { session(Double($0) * days + 1, lift(sets)) }, weeklySetTarget: target, food: food, target: Macros(kcal: 2000, protein: 150), sleep: sleep)
    }
    private func check(_ s: AgentSnapshot) throws -> StallCheck {
        let trend = try #require(StrengthTrend("machine-chest-press", in: s))
        return try #require(StallCheck(trend, in: s))
    }
    private func state(_ c: StallCheck, _ f: StallCheck.Factor) -> StallCheck.State? { c.items.first { $0.factor == f }?.state }

    @Test func shortRestsAreFound() throws {
        let c = try check(snapshot(every: 3, three(60, [10, 8, 6], rest: 65), target: 5))
        #expect(c.main?.factor == .rest && c.suggestedRest == 105 && c.title == "Za krótkie przerwy")
        #expect(state(c, .sets) == .fine && state(c, .gap) == .fine && state(c, .protein) == .unknown && state(c, .sleep) == .unknown && c.items.count == StallCheck.Factor.allCases.count)
    }
    @Test func longOrUntimedRestsAreNotBlamed() throws {
        #expect(state(try check(snapshot(every: 3, three(60, [10, 8, 6], rest: 180), target: 5)), .rest) == .fine)
        let untimed = try check(snapshot(every: 3, three(60, [10, 8, 6]), target: 5))
        #expect(state(untimed, .rest) == .unknown && untimed.main == nil && untimed.suggestedRest == nil && untimed.title == "Nie widzę powodu w danych")
    }
    @Test func fewSetsAndLongGaps() throws {
        #expect(try check(snapshot(every: 3, three(60, [10]), target: 12)).main?.factor == .sets)
        let rare = try check(snapshot(every: 10, three(60, [10, 10, 10]), target: 2))
        #expect(rare.main?.factor == .gap && rare.suggestedRest == nil)
    }
    @Test func proteinAndSleepNeedEnoughDays() throws {
        func food(_ days: Int) -> [AgentSnapshot.FoodDay] { (1...days).map { .init(date: calendar.startOfDay(for: ago(Double($0))), meals: [Macros(kcal: 1000, protein: 40), Macros(kcal: 900, protein: 40)]) } }
        func nights(_ count: Int) -> [TracedSample] { (0..<count).map { TracedSample(date: ago(Double($0) + 0.5), value: 5.5, source: .appleHealth) } }
        let full = three(60, [10, 10, 10], rest: 120)
        let little = try check(snapshot(every: 3, full, food: food(3), sleep: nights(3), target: 5))
        #expect(state(little, .protein) == .unknown && state(little, .sleep) == .unknown)
        let enough = try check(snapshot(every: 3, full, food: food(8), sleep: nights(8), target: 5))
        #expect(state(enough, .protein) == .reason && state(enough, .sleep) == .reason && enough.main?.factor == .sleep || enough.main?.factor == .protein)
    }
    @Test func aGrowingResultNeedsNoReason() throws {
        let s = AgentSnapshot(now: now, calendar: calendar, sessions: (0..<8).map { session(Double($0) * 3 + 1, lift(three(80 - Double($0) * 2.5, [8, 8]))) })
        #expect(StallCheck(try #require(StrengthTrend("machine-chest-press", in: s)), in: s) == nil)
    }
}

@Suite struct MachineTranslatorTests {
    private let sessions = [session(1, lift(three(60, [10]), variant: "Technogym")), session(5, lift(three(60, [10]), variant: "Technogym")),
                            session(8, lift(three(45, [12]), variant: "Hammer")), session(12, lift(three(45, [12]), variant: "Hammer")), session(15, lift(three(30, [10]), variant: "Raz"))]

    @Test func usesOwnResultsOnBothMachines() throws {
        let t = MachineTranslator(exerciseID: "machine-chest-press", sessions: sessions)
        #expect(t.machines.map(\.variant) == ["Technogym", "Hammer", "Raz"] && t.usable.count == 2)
        // 80 against 63 estimated: 60 there is 47.25 here, which the machine has as 45.
        #expect(t.weight(60, from: "Technogym", to: "Hammer", stepKg: 5) == 45 && t.weight(60, from: "Technogym", to: "Hammer", stepKg: 1) == 47)
        #expect(t.weight(45, from: "Hammer", to: "Technogym", stepKg: 5) == 55)
    }
    @Test func saysNothingWithoutEnoughData() {
        let t = MachineTranslator(exerciseID: "machine-chest-press", sessions: sessions)
        #expect(t.weight(60, from: "Technogym", to: "Raz", stepKg: 5) == nil && t.weight(60, from: "Technogym", to: "Technogym", stepKg: 5) == nil && t.weight(0, from: "Technogym", to: "Hammer", stepKg: 5) == nil)
        #expect(t.weight(1, from: "Technogym", to: "Hammer", stepKg: 5) == nil)
        let old = MachineTranslator(exerciseID: "machine-chest-press", sessions: [session(1, lift(three(60, [10]), variant: "A")), session(3, lift(three(60, [10]), variant: "A")), session(200, lift(three(45, [10]), variant: "B")), session(203, lift(three(45, [10]), variant: "B"))])
        #expect(old.usable.count == 2 && old.weight(60, from: "A", to: "B", stepKg: 5) == nil)
        #expect(MachineTranslator(exerciseID: "machine-chest-press", sessions: [session(1, lift(three(60, [20]), variant: "A"))]).machines.isEmpty)
    }
}

@Suite struct ChangeMapTests {
    @Test func countsSetsAndMeasurementsOfThePeriodOnly() throws {
        let map = ChangeMap(sessions: [session(5, lift(three(60, [10, 10, 10])), lift("lat-pulldown", three(50, [10, 10]))), session(200, lift("leg-press", three(100, [10])))], months: 3, now: now, calendar: calendar)
        #expect(map.workouts == 1 && map.parts.first?.part == .chest && map.parts.first?.sets == 3 && map.parts.first { $0.part == .back }?.sets == 2 && map.parts.last?.sets == 0 && map.parts.count == BodyPart.allCases.count)
        #expect(map.intensities()[.chest] == 1 && map.intensities()[.quads] == nil)
        let change = try #require(map.change("Talia", [Sample(date: ago(200), value: 95), Sample(date: ago(80), value: 88), Sample(date: ago(2), value: 86)], calendar: calendar))
        #expect(change.difference == -2 && map.change("Talia", [Sample(date: ago(2), value: 86)], calendar: calendar) == nil && map.change("Talia", [Sample(date: ago(2), value: 86), Sample(date: ago(2), value: 87)], calendar: calendar) == nil)
    }
    @Test func everyMuscleBelongsToOnePart() {
        for muscle in MuscleGroup.allCases { #expect(BodyPart.allCases.count { $0.muscles.contains(muscle) } == 1, "\(muscle)") }
    }
}

@Suite struct PartLevelTests {
    @Test func levelsCountFromTheOwnBeginning() throws {
        let sessions = (0..<8).map { session(Double(30 - $0 * 3), lift(three(50 + Double($0) * 2, [10])), lift("leg-press", three(100, [10]))) }
        let levels = PartLevel.all(sessions)
        // 52 at the start, 62 now: 19% more.
        let chest = try #require(levels.first)
        #expect(chest.part == .chest && abs(chest.gain - 10.0 / 52) < 0.0001 && chest.level == 7 && chest.progress > 0.4 && chest.progress < 0.5)
        #expect(levels.last?.part == .legs && levels.last?.level == 1 && levels.last?.progress == 0 && levels.count == 2)
    }
    @Test func aStepBackIsNeverBelowLevelOne() {
        let levels = PartLevel.all((0..<8).map { session(Double(30 - $0 * 3), lift(three(80 - Double($0) * 2, [10]))) })
        #expect(levels.first?.level == 1 && levels.first?.progress == 0)
    }
    @Test func longSetsUseTheWeightAndShortHistoryNothing() {
        #expect(PartLevel.all((0..<8).map { session(Double(30 - $0 * 3), lift(three(50 + Double($0) * 2, [15]))) }).first?.level == 7)
        #expect(PartLevel.all((0..<5).map { session(Double(30 - $0 * 3), lift(three(50 + Double($0), [10]))) }).isEmpty)
        // Two machines are two exercises.
        #expect(PartLevel.all((0..<8).map { session(Double(30 - $0 * 3), lift(three(50, [10]), variant: $0 < 4 ? "A" : "B")) }).isEmpty)
    }
}

@Suite struct GymTests {
    @Test func platesForTheBar() throws {
        let load = try #require(Plates.load(82.5, bar: 20, plates: Plates.standardKg))
        #expect(load.isExact && load.total == 82.5 && load.plates.map(\.weight) == [25, 5, 1.25] && load.plates.allSatisfy { $0.count == 1 })
        #expect(Plates.load(20, bar: 20, plates: Plates.standardKg)?.plates.isEmpty == true && Plates.load(15, bar: 20, plates: Plates.standardKg) == nil)
        #expect(Plates.load(225, bar: 45, plates: Plates.standardLb)?.plates == [.init(weight: 45, count: 2)])
    }
    @Test func theClosestWeightBelowWhenPlatesAreMissing() throws {
        let load = try #require(Plates.load(63, bar: 20, plates: [20, 10]))
        #expect(!load.isExact && load.total == 60 && load.plates.map(\.weight) == [20])
        // Taking the biggest plate first would stop at 25.
        #expect(Plates.load(80, bar: 20, plates: [25, 15])?.plates == [.init(weight: 15, count: 2)])
        #expect(Plates.load(60, bar: 20, plates: [])?.total == 20 && Plates.load(.nan, bar: 20, plates: [20]) == nil && Plates.load(60, bar: 20, plates: [0, -5, .infinity])?.total == 20)
    }
    @Test func everyUsualWeightAddsUp() throws {
        for step in 0...120 {
            let load = try #require(Plates.load(20 + Double(step) * 2.5, bar: 20, plates: Plates.standardKg))
            #expect(load.isExact && abs(20 + load.plates.map { $0.weight * Double($0.count) * 2 }.reduce(0, +) - load.total) < 0.001)
        }
    }
    @Test func aProfileHidesWhatIsMissing() {
        let gym = GymProfile(name: "Dom", equipment: [.dumbbell], missing: ["dumbbell-fly"])
        #expect(gym.has("dumbbell-curl", .dumbbell) && !gym.has("dumbbell-fly", .dumbbell) && !gym.has("leg-press", .machine) && gym.has("push-up", .bodyweight) && gym.has("jump-rope", .other))
    }
}

@Suite struct ReadyPlanTests {
    @Test func allPlansUseRealExercisesOnce() {
        #expect((5...8).contains(ReadyPlan.all.count) && Set(ReadyPlan.all.map(\.id)).count == ReadyPlan.all.count)
        for plan in ReadyPlan.all {
            #expect(!plan.summary.isEmpty && Set(plan.days.map(\.name)).count == plan.days.count)
            for day in plan.days {
                #expect(Set(day.targets.map(\.exerciseID)).count == day.targets.count && (5...6).contains(day.targets.count), "\(plan.id) \(day.name)")
                for target in day.targets { #expect(ExerciseCatalog.definition(target.exerciseID)?.name == target.name && ExerciseCatalog.definition(target.exerciseID)?.kind == target.kind, "\(target.exerciseID)") }
            }
            let trained = Set(plan.days.flatMap(\.targets).flatMap { ExerciseCatalog.definition($0.exerciseID)?.muscles ?? [] }.map(\.muscle))
            for part in [BodyPart.chest, .back, .shoulders, .legs] { #expect(!part.muscles.isDisjoint(with: trained), "\(plan.id) \(part)") }
        }
    }
    @Test func machinePlanNeedsNoFreeWeightsAndHomePlanNoMachines() {
        func equipment(_ id: String) -> Set<Equipment> { Set((ReadyPlan.all.first { $0.id == id }?.exerciseIDs ?? []).compactMap { ExerciseCatalog.definition($0)?.equipment }) }
        #expect(equipment("machines-ab").isSubset(of: [.machine, .cable]) && equipment("dumbbells-home").isSubset(of: [.dumbbell, .bodyweight]))
    }
    @Test func aPlanFitsTheGym() {
        let home = GymProfile(name: "Dom", equipment: [.dumbbell])
        for plan in ReadyPlan.all {
            let fitted = plan.fitted(to: home)
            for target in fitted.plan.days.flatMap(\.targets) {
                let e = ExerciseCatalog.definition(target.exerciseID)
                #expect(e.map { home.has($0.id, $0.equipment) } == true, "\(plan.id) \(target.exerciseID)")
            }
            for day in fitted.plan.days { #expect(Set(day.targets.map(\.exerciseID)).count == day.targets.count) }
            #expect(plan.fitted(to: nil).plan == plan && plan.fitted(to: GymProfile(name: "Wszystko")).plan == plan)
        }
        #expect(ReadyPlan.all.first { $0.id == "dumbbells-home" }?.fitted(to: home).replaced.isEmpty == true)
    }
}

@Suite struct CrewTests {
    private let me = UUID()
    private func week(_ sessions: [SessionRecord], person: UUID? = nil, name: String = "Ola", goal: Int = 2) -> CrewWeek {
        CrewWeek(person: person ?? me, name: name, sessions: sessions, goal: goal, weeklyTarget: 10, now: now, calendar: calendar)
    }
    @Test func aWeekHoldsNoWeightsAndSurvivesTheTrip() throws {
        let own = week([session(1, lift(three(61.37, [11, 9, 9]))), session(2, lift("leg-press", three(123.4, [10, 10, 10]))), session(12, lift("lat-pulldown", three(50, [10, 10, 10])))])
        #expect(own.week == "2026-12-28" && own.done == 2 && own.load[.lats] == nil && own.load[.chest] == 0.6)
        let data = try own.data(), text = String(decoding: data, as: UTF8.self)
        for secret in ["61", "123", "11", "Wyciskanie"] where !own.person.uuidString.contains(secret) { #expect(!text.contains(secret), "\(secret)") }
        #expect(try CrewWeek(file: data) == own && data.count < CrewWeek.sizeLimit)
    }
    @Test func pointsRewardThePlanAndBalance() {
        var a = week([])
        #expect(a.points == 0)
        a.done = 5
        #expect(a.points == 50)
        a.muscles = Dictionary(uniqueKeysWithValues: MuscleGroup.allCases.map { ($0.rawValue, 1) })
        #expect(a.points == 100 && a.balance == 1)
    }
    @Test func strangeFilesAreRefusedOrCut() throws {
        for text in ["", "{}", "{\"format\":\"forge\",\"version\":1}", "{\"format\":\"forge-ekipa\",\"version\":1}"] { #expect(throws: CrewWeek.Failure.notCrew) { try CrewWeek(file: Data(text.utf8)) } }
        #expect(throws: CrewWeek.Failure.newer) { try CrewWeek(file: Data("{\"format\":\"forge-ekipa\",\"version\":9}".utf8)) }
        #expect(throws: CrewWeek.Failure.tooBig) { try CrewWeek(file: Data(count: 30_000)) }
        var bad = week([])
        (bad.done, bad.goal, bad.name) = (9999, -3, "  Kuba\n" + String(repeating: "x", count: 100))
        bad.muscles = ["chest": 50, "skrzydła": 1, "lats": -2]
        let read = try CrewWeek(file: bad.data())
        #expect(read.done == 21 && read.goal == 1 && read.name.count == CrewWeek.nameLimit && read.muscles == ["chest": 1] && read.points <= 100)
        bad.week = "../../etc!"
        let file = try bad.data()
        #expect(throws: CrewWeek.Failure.notCrew) { try CrewWeek(file: file) }
    }
    @Test func onePersonIsNeverTwiceAndOldFilesDontWin() {
        var crew: [CrewWeek] = []
        let new = week([session(1, lift(three(60, [10, 10])))])
        var old = new
        old.week = "2026-12-21"
        #expect(Crew.add(new, to: &crew) && !Crew.add(old, to: &crew) && !Crew.add(new, to: &crew) && crew == [new])
        for n in 1..<CrewWeek.crewLimit { #expect(Crew.add(week([], person: UUID(), name: "\(n)"), to: &crew)) }
        #expect(!Crew.add(week([], person: UUID(), name: "za dużo"), to: &crew) && crew.count == CrewWeek.crewLimit)
        #expect(Crew.table(crew, week: "2026-12-28").first?.person == me && Crew.table(crew, week: "2026-12-21").isEmpty)
        #expect(Crew.skippedByAll(crew).contains(.calves) && !Crew.skippedByAll(crew).contains(.chest) && Crew.skippedByAll([new]).isEmpty)
    }
}
