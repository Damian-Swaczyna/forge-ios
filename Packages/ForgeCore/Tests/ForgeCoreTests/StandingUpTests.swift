import Foundation
import Testing
@testable import ForgeCore

@Suite struct StandingUpTests {
    private static func resource(_ name: String) -> Data? {
        try? Data(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../Forge/Resources/\(name).bin").standardizedFileURL)
    }
    private func length(_ v: SIMD3<Float>) -> Float { (v * v).sum().squareRoot() }

    @Test func everyExerciseStandsUpWithoutStretching() throws {
        // Only skipped where the package is tested without the app around it.
        guard let anatomy = Self.resource("Anatomy3D"), let data = Self.resource("Motions") else { return }
        let joints = try AnatomyModel(data: anatomy).joints, motions = try ExerciseMotions(data: data), carriers = StandingUp.carriers
        #expect(carriers.count == joints.count)
        #expect(carriers.enumerated().allSatisfy { $1 < $0 })
        for id in motions.ids {
            let pose = try #require(motions[id]).pose(at: 0.5)
            #expect(StandingUp.mix(pose, joints: joints, by: 0).positions == pose.positions)
            let end = StandingUp.mix(pose, joints: joints, by: 1)
            #expect(zip(end.positions, joints).allSatisfy { length($0 - $1) < 0.002 }, "\(id) does not end standing")
            #expect(end.rotations.allSatisfy { abs($0.w) > 0.9999 })
            var last = pose.positions
            for step in 1...20 {
                let now = StandingUp.mix(pose, joints: joints, by: Double(step) / 20).positions
                #expect(zip(now, last).allSatisfy { length($0 - $1) < 0.35 }, "\(id) jumps at \(step)")
                last = now
                for (bone, carrier) in carriers.enumerated() where carrier >= 0 {
                    let whole = length(now[bone] - now[carrier]), a = length(pose.positions[bone] - pose.positions[carrier]), b = length(joints[bone] - joints[carrier])
                    #expect(whole < max(a, b) + 0.003, "\(id) stretches joint \(bone)")
                }
            }
        }
    }
}
