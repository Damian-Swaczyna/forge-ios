import Foundation

/// The way from any moment of an exercise to the standing figure. Every joint turns about the one before it, so no limb gets longer on the way.
public enum StandingUp {
    private static let middle = ["pelvis", "lumbar", "chest", "head"]
    /// The bones of one side in the order of the file, each with the bone that carries it.
    private static let side: [(name: String, carrier: String)] = [
        ("clavicle", "chest"), ("shoulderHalf", "clavicle"), ("upperArm", "clavicle"), ("elbowHalf", "upperArm"),
        // The forearm turns bit by bit, so that the skin is never wrung in one place.
        ("fore0", "upperArm"), ("fore1", "fore0"), ("fore2", "fore1"), ("fore3", "fore2"), ("fore4", "fore3"), ("fore5", "fore4"),
        ("hand", "fore5"), ("finger1", "hand"), ("finger2", "finger1"), ("finger3", "finger2"), ("thumb1", "hand"), ("thumb2", "thumb1"),
        ("hipHalf", "pelvis"), ("thigh", "pelvis"), ("kneeHalf", "thigh"), ("shin", "thigh"), ("foot", "shin"), ("toes", "foot"),
    ]
    /// Per joint: the joint that carries it. -1 for the pelvis. A carrier always comes first.
    public static let carriers: [Int] = [-1, 0, 1, 2] + (0..<2).flatMap { half in
        side.map { bone in middle.firstIndex(of: bone.carrier) ?? middle.count + half * side.count + (side.firstIndex { $0.name == bone.carrier } ?? 0) }
    }
    private static let feet = (0..<2).map { half in middle.count + half * side.count + (side.firstIndex { $0.name == "foot" } ?? 0) }

    /// `by` 0 is the pose itself, 1 the figure as it stands in the file, with `joints` at their places.
    public static func mix(_ pose: ExerciseMotions.Pose, joints: [SIMD3<Float>], by amount: Double) -> ExerciseMotions.Pose {
        let t = Float(min(1, max(0, amount)))
        guard t > 0, joints.count == carriers.count, pose.rotations.count == joints.count else { return pose }
        let upright = SIMD4<Float>(0, 0, 0, 1)
        var out = pose
        for (bone, carrier) in carriers.enumerated() {
            guard carrier >= 0 else {
                out.rotations[bone] = between(pose.rotations[bone], upright, t)
                out.positions[bone] = pose.positions[bone] + (joints[bone] - pose.positions[bone]) * t
                continue
            }
            let back = conjugate(pose.rotations[carrier])
            let place = rotate(pose.positions[bone] - pose.positions[carrier], by: back), rest = joints[bone] - joints[carrier]
            out.rotations[bone] = multiply(out.rotations[carrier], between(multiply(back, pose.rotations[bone]), upright, t))
            out.positions[bone] = out.positions[carrier] + rotate(place + (rest - place) * t, by: out.rotations[carrier])
        }
        // The lower foot stays on its way to the floor.
        func low(_ places: [SIMD3<Float>]) -> Float { feet.map { places[$0].z }.min() ?? 0 }
        let wanted = low(pose.positions) + (low(joints) - low(pose.positions)) * t, off = wanted - low(out.positions)
        for bone in out.positions.indices { out.positions[bone].z += off }
        return out
    }

    private static func conjugate(_ q: SIMD4<Float>) -> SIMD4<Float> { SIMD4(-q.x, -q.y, -q.z, q.w) }
    private static func multiply(_ a: SIMD4<Float>, _ b: SIMD4<Float>) -> SIMD4<Float> {
        let x = a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y
        let y = a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x
        let z = a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w
        let w = a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z
        return SIMD4(x, y, z, w)
    }
    private static func cross(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> { SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x) }
    private static func rotate(_ v: SIMD3<Float>, by q: SIMD4<Float>) -> SIMD3<Float> {
        let u = SIMD3(q.x, q.y, q.z), t = 2 * cross(u, v)
        return v + q.w * t + cross(u, t)
    }
    /// The shorter way between two turns, at an even speed.
    private static func between(_ a: SIMD4<Float>, _ b: SIMD4<Float>, _ t: Float) -> SIMD4<Float> {
        var dot = (a * b).sum()
        let end = dot < 0 ? -b : b
        dot = min(1, abs(dot))
        let angle = acos(dot)
        guard angle > 0.001 else { return normal(a + (end - a) * t) }
        return normal(a * (sin((1 - t) * angle) / sin(angle)) + end * (sin(t * angle) / sin(angle)))
    }
    private static func normal(_ q: SIMD4<Float>) -> SIMD4<Float> { q / (q * q).sum().squareRoot() }
}
