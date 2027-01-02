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

    /// The equipment of every exercise: solid pieces from the file, stacks that go up with the weight, and a place for every load.
    @Test func equipmentFitsTheMovements() throws {
        guard let data = Self.shipped("Equipment"), let moves = Self.shipped("Motions") else { return }
        let models = try EquipmentModels(data: data), motions = try ExerciseMotions(data: moves)
        for name in EquipmentModels.StackPiece.allCases { #expect(!models.piece(models.stackPiece(name)).isEmpty) }
        #expect(models.piece(-1).isEmpty && models.piece(models.count).isEmpty)
        func length(_ v: SIMD3<Float>) -> Float { (v * v).sum().squareRoot() }
        for id in motions.ids {
            let motion = try #require(motions[id])
            #expect(motion.pieces.allSatisfy { $0.shape < models.count }, "\(id) misses a piece")
            #expect(motion.stacks.allSatisfy { $0.maxLift > 0.05 && $0.maxLift < 0.56 }, "\(id): the plates leave their rods")
            #expect(motion.loads.allSatisfy { motion.pieces.indices.contains($0.piece) && abs(length($0.axis) - 1) < 0.01 && $0.room > 0.05 && $0.share > 0 })
            var last = motion.pose(at: 0)
            #expect(last.pieces.count == motion.pieces.count && last.lifts.count == motion.stacks.count)
            for step in 1...40 {
                let now = motion.pose(at: Double(step) / 40)
                for (a, b) in zip(last.pieces, now.pieces) {
                    #expect(length(b.position - a.position) < 0.09 && (a.rotation * b.rotation).sum() > 0.98, "\(id): a piece jumps")
                }
                last = now
            }
        }
    }

    /// Everybody knows what is on the bar: the right equipment shows the weight, and body weight exercises have no invented plates.
    @Test func equipmentMatchesTheCatalog() throws {
        guard let moves = Self.shipped("Motions") else { return }
        let motions = try ExerciseMotions(data: moves)
        for exercise in ExerciseCatalog.all where ExerciseCatalog.hasMotion(exercise.id) {
            let motion = try #require(motions[exercise.id])
            switch exercise.equipment {
            case .barbell: #expect(motion.loads.filter { $0.kind == .plates }.count == (exercise.id == "t-bar-row" ? 1 : 2), "\(exercise.id)")
            case .dumbbell: #expect(motion.loads.contains { $0.kind == .dumbbell }, "\(exercise.id)")
            case .cable: #expect(!motion.stacks.isEmpty, "\(exercise.id)")
            case .machine where exercise.kind == .weighted: #expect(motion.showsLoad, "\(exercise.id)")
            case .bodyweight: #expect(!motion.showsLoad, "\(exercise.id)")
            default: break
            }
        }
    }

    @Test func platesFollowTheWeight() {
        func iron(_ kg: Double?, bar: Double = 20, share: Double = 0.5, bumper: Bool = false, room: Float = 0.33) -> [Double] {
            LoadLook.plates(weightKg: kg, barKg: bar, sizesKg: Plates.standardKg, share: share, isBumper: bumper, room: room).map(\.weightKg)
        }
        #expect(iron(20) == [] && iron(nil) == [] && iron(15) == [] && iron(.nan) == [])
        #expect(iron(60) == [20] && iron(100) == [25, 15] && iron(62.5) == [20, 1.25])
        #expect(iron(40, bar: 0) == [20] && iron(40, bar: 0, share: 1).reduce(0, +) == 40)
        #expect(iron(nil, bumper: true) == [10] && iron(30, bumper: true) == [10, 5])
        var last = 0.0
        for kg in stride(from: 20.0, through: 400, by: 2.5) {
            let now = iron(kg).reduce(0, +)
            #expect(now >= last)
            last = now
        }
        #expect(LoadLook.plate(20).radius == LoadLook.plate(25).radius && LoadLook.plate(10, isBumper: true).radius == 0.225 && LoadLook.plate(11.34).radius > LoadLook.plate(10).radius)
        #expect(LoadLook.dumbbell(weightKg: 20).radius > LoadLook.dumbbell(weightKg: 10).radius && LoadLook.dumbbell(weightKg: nil).radius > 0.03)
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
