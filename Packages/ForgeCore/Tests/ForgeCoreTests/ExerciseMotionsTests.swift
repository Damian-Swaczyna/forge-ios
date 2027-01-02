import Foundation
import Testing
@testable import ForgeCore

@Suite struct ExerciseMotionsTests {
    /// The file that ships in the app, found next to the package.
    private static let shipped: Data? = try? Data(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../Forge/Resources/Motions.bin").standardizedFileURL)

    private func file(points: [Int16] = [0, 0, 0, 0, 0, 10_000, 5000, 0, 0, 5000, 0, 10_000]) -> Data {
        var head = Array(#"{"samples":2,"bones":1,"motions":[{"id":"x","yaw":30,"pitch":5,"hold":false,"center":[0,0,1],"half":[0.5,1],"gear":[{"shape":"cyl","look":"steel","still":false,"radius":0.02}]}]}"#.utf8)
        while head.count % 4 != 0 { head.append(32) }
        var out = Data("FORGEMO2".utf8)
        out.append(contentsOf: [UInt8(head.count % 256), UInt8(head.count / 256), 0, 0])
        out.append(contentsOf: head)
        // Two samples of one joint: no turn, then a half turn around z; moves up by 1 m.
        let numbers: [Int16] = [0, 0, 0, 32_767, 0, 0, 32_767, 0, 0, 0, 0, 0, 0, 10_000] + points
        for n in numbers { out.append(contentsOf: [UInt8(truncatingIfNeeded: n), UInt8(truncatingIfNeeded: n >> 8)]) }
        return out
    }

    @Test func movesBetweenSamples() throws {
        let motion = try #require(try ExerciseMotions(data: file())["x"])
        let middle = motion.pose(at: 0.5)
        #expect(middle.positions == [SIMD3(0, 0, 0.5)])
        #expect(abs(middle.rotations[0].z - 0.7071) < 0.001 && abs(middle.rotations[0].w - 0.7071) < 0.001)
        #expect(middle.gear == [[SIMD3(0.25, 0, 0), SIMD3(0.25, 0, 1)]])
        #expect(motion.pose(at: 7).positions == motion.pose(at: 1).positions && motion.pose(at: .nan).positions == motion.pose(at: 0).positions)
    }

    @Test func refusesBrokenFiles() {
        #expect(throws: AnatomyModel.FormatError.self) { try ExerciseMotions(data: Data()) }
        #expect(throws: AnatomyModel.FormatError.self) { try ExerciseMotions(data: self.file().dropLast()) }
    }

    @Test func everyShownExerciseHasASmoothMovement() throws {
        // Only skipped where the package is tested without the app around it.
        guard let data = Self.shipped else { return }
        let all = try ExerciseMotions(data: data)
        #expect(Set(all.ids) == Set(ExerciseCatalog.all.map(\.id).filter(ExerciseCatalog.hasMotion)))
        for id in all.ids {
            let motion = try #require(all[id])
            var last = motion.pose(at: 0)
            for step in 1...40 {
                let now = motion.pose(at: Double(step) / 40)
                #expect(zip(now.positions, last.positions).allSatisfy { a, b in ((a - b) * (a - b)).sum().squareRoot() < 0.09 }, "\(id) jumps")
                #expect(zip(now.rotations, last.rotations).allSatisfy { ($0 * $1).sum() > 0.98 }, "\(id) twists")
                last = now
            }
        }
    }

    @Test func repetitionGoesThereAndBack() {
        #expect(ExerciseMotions.progress(at: 0) == 0 && ExerciseMotions.progress(at: 1.8) == 1 && ExerciseMotions.progress(at: 3.8) == 0)
        #expect(abs(ExerciseMotions.progress(at: 0.8) - 0.5) < 0.001 && abs(ExerciseMotions.progress(at: 2.8) - 0.5) < 0.001 && abs(ExerciseMotions.progress(at: 4.8) - 0.5) < 0.001)
    }
}
