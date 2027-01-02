import Foundation
import Testing
@testable import ForgeCore

@Suite struct EquipmentTests {
    private static func shipped(_ name: String) -> Data? {
        try? Data(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../Forge/Resources/\(name).bin").standardizedFileURL)
    }

    @Test func moreWeightNeverShowsFewerPlates() {
        #expect(StackSetting(weightKg: 20, plates: 20).lifted == 4 && StackSetting(weightKg: 40, plates: 20).lifted == 8 && StackSetting(weightKg: 50, plates: 20).lifted == 10)
        #expect(StackSetting(weightKg: 60, plates: 20).lifted == 11 && StackSetting(weightKg: 150, plates: 20).lifted == 20 && StackSetting(weightKg: 900, plates: 20).lifted == 20)
        #expect(StackSetting(weightKg: 52.5, plates: 20).hasExtra && !StackSetting(weightKg: 50, plates: 20).hasExtra)
        #expect(StackSetting(weightKg: 0, plates: 20).isEmpty && StackSetting(weightKg: .nan, plates: 20).isEmpty && StackSetting(weightKg: 2.5, plates: 20).lifted == 1)
        var last = 0
        for kg in stride(from: 0.0, through: 200, by: 1.25) {
            let now = StackSetting(weightKg: kg, plates: 20).lifted
            #expect(now >= last)
            last = now
        }
    }

    @Test func showsTheSetThatComesNext() {
        let sets = [SetRecord(weightKg: 20, reps: 10, isCompleted: true, isWarmup: true), SetRecord(weightKg: 50, reps: 12, isCompleted: true), SetRecord(weightKg: 55, reps: 10, isCompleted: false), SetRecord(weightKg: 60, reps: 8, isCompleted: false)]
        #expect(ShownLoad.current(in: sets) == ShownLoad(weightKg: 55, reps: 10, source: .workout(number: 2, of: 3)))
        #expect(ShownLoad.current(in: [sets[1]]) == ShownLoad(weightKg: 50, reps: 12, source: .workout(number: 1, of: 1)))
        #expect(ShownLoad.current(in: []) == nil && ShownLoad.last(in: [sets[0]]) == nil)
        #expect(ShownLoad.last(in: sets)?.weightKg == 60)
    }

    @Test func refusesBrokenFiles() throws {
        #expect(throws: AnatomyModel.FormatError.self) { try EquipmentModels(data: Data()) }
        guard let data = Self.shipped("Equipment") else { return }
        #expect(throws: AnatomyModel.FormatError.self) { try EquipmentModels(data: data.dropLast(8)) }
    }

    /// The mechanism of every machine: rigid arms on fixed axles, hands on the handles and a cable that keeps its length.
    @Test func machinesAreRigid() throws {
        guard let data = Self.shipped("Equipment"), let moves = Self.shipped("Motions") else { return }
        let models = try EquipmentModels(data: data), motions = try ExerciseMotions(data: moves)
        #expect(models["stack"] != nil)
        for (id, motion) in motions.motions {
            guard let rig = motion.rig else { continue }
            let machine = try #require(models[rig.model], "\(id) has no machine")
            #expect(motion.pose(at: 0).lift == 0 && rig.maxLift > 0.1, "\(id) lifts nothing")
            let arms = try #require(machine.groups.first { $0.name == "arms" })
            func length(_ v: SIMD3<Float>) -> Float { (v * v).sum().squareRoot() }
            var cable: Float?, last: Float = -0.001
            for step in 0...40 {
                let pose = motion.pose(at: Double(step) / 40)
                let total = pose.gear.reduce(Float(0)) { $0 + length($1[1] - $1[0]) }
                #expect(abs(total - (cable ?? total)) < 0.002, "\(id): the cable changes its length")
                cable = cable ?? total
                #expect(pose.lift >= last - 0.0005, "\(id): the plates go back while the weight is lifted")
                last = pose.lift
                #expect(abs(try #require(pose.turns["arms"])) < 90)
            }
            #expect(!arms.parts.isEmpty)
        }
    }

    @Test func effortFollowsThePhase() {
        #expect(ExerciseMotions.phase(at: 0.8) == .lifting && ExerciseMotions.phase(at: 1.8) == .holding && ExerciseMotions.phase(at: 2.8) == .lowering && ExerciseMotions.phase(at: 3.8) == .resting)
        #expect(ExerciseMotions.effort(at: 1) == 1 && ExerciseMotions.effort(at: 2.8) < 0.7 && ExerciseMotions.effort(at: 0) < 0.4)
        var last = ExerciseMotions.effort(at: 0.001)
        for step in 1...400 {
            let now = ExerciseMotions.effort(at: Double(step) / 50)
            #expect(abs(now - last) < 0.08 && (0...1).contains(now))
            last = now
        }
    }
}
