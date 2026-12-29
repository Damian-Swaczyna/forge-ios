import Foundation

/// How the figure and the equipment move in each built-in exercise, read from the file written by
/// tools/anatomy/build_model.py. Metres, in the same directions as `AnatomyModel`.
public struct ExerciseMotions: Sendable {
    public enum Shape: String, Codable, Sendable { case cylinder = "cyl", box }
    public enum Look: String, Codable, Sendable { case steel, dark, pad }

    /// One solid piece of equipment. Cylinders have two ends, boxes one centre.
    public struct Gear: Sendable {
        public let shape: Shape
        public let look: Look
        /// Never moves during the exercise.
        public let still: Bool
        public let radius: Float
        public let size: SIMD3<Float>
        /// Degrees around the x axis.
        public let tilt: Float
        fileprivate let points: [SIMD3<Float>]
    }
    public struct Pose: Sendable {
        /// Per joint, as in `AnatomyModel.joints`: x, y, z, w.
        public var rotations: [SIMD4<Float>]
        public var positions: [SIMD3<Float>]
        /// Per piece of equipment: one centre or two ends.
        public var gear: [[SIMD3<Float>]]
    }
    public struct Motion: Sendable {
        /// Degrees the camera goes around the figure and up.
        public let yaw: Float
        public let pitch: Float
        /// Held still instead of repeated.
        public let isHold: Bool
        /// What the camera has to show, from its starting angle: the middle, and half the width and height.
        public let center: SIMD3<Float>
        public let halfWidth: Float
        public let halfHeight: Float
        public let gear: [Gear]
        fileprivate let samples: Int
        fileprivate let rotations: [[SIMD4<Float>]]
        fileprivate let positions: [[SIMD3<Float>]]

        /// 0 is the starting position, 1 the end of the movement.
        public func pose(at progress: Double) -> Pose {
            let place = Float(min(1, max(0, progress.isFinite ? progress : 0))) * Float(samples - 1)
            let a = min(samples - 2, Int(place)), t = place - Float(a)
            func between(_ x: SIMD3<Float>, _ y: SIMD3<Float>) -> SIMD3<Float> { x + (y - x) * t }
            return Pose(
                rotations: zip(rotations[a], rotations[a + 1]).map { x, y in
                    let q = x + (y - x) * t
                    return q / (q * q).sum().squareRoot()
                },
                positions: zip(positions[a], positions[a + 1]).map(between),
                gear: gear.map { item in
                    let n = item.shape == .cylinder ? 2 : 1
                    return (0..<n).map { item.still ? item.points[$0] : between(item.points[a * n + $0], item.points[(a + 1) * n + $0]) }
                })
        }
    }

    public let motions: [String: Motion]
    public subscript(id: String) -> Motion? { motions[id] }

    private struct Header: Decodable {
        struct Item: Decodable {
            var shape: Shape
            var look: Look
            var still: Bool
            var radius: Float?
            var size: [Float]?
            var tilt: Float?
        }
        struct Entry: Decodable {
            var id: String
            var yaw: Float
            var pitch: Float
            var hold: Bool
            var center: [Float]
            var half: [Float]
            var gear: [Item]
        }
        var samples: Int
        var bones: Int
        var motions: [Entry]
    }

    public init(data: Data) throws {
        let bytes = [UInt8](data)
        guard bytes.count > 12, bytes[0..<8].elementsEqual("FORGEMO1".utf8) else { throw AnatomyModel.FormatError() }
        let headerSize = bytes[8..<12].enumerated().reduce(0) { $0 + Int($1.element) << (8 * $1.offset) }
        guard bytes.count >= 12 + headerSize else { throw AnatomyModel.FormatError() }
        let header = try JSONDecoder().decode(Header.self, from: Data(bytes[12..<(12 + headerSize)]))
        guard header.samples >= 2, header.samples < 1000, (1...255).contains(header.bones) else { throw AnatomyModel.FormatError() }
        var at = 12 + headerSize
        func shorts(_ count: Int) throws -> [Float] {
            guard bytes.count - at >= count * 2 else { throw AnatomyModel.FormatError() }
            defer { at += count * 2 }
            return (0..<count).map { Float(Int16(bitPattern: UInt16(bytes[at + 2 * $0]) | UInt16(bytes[at + 2 * $0 + 1]) << 8)) }
        }
        func points(_ count: Int) throws -> [SIMD3<Float>] {
            let v = try shorts(count * 3)
            return (0..<count).map { SIMD3(v[3 * $0], v[3 * $0 + 1], v[3 * $0 + 2]) / 10_000 }
        }
        var motions: [String: Motion] = [:]
        for entry in header.motions {
            guard entry.center.count == 3, entry.half.count == 2 else { throw AnatomyModel.FormatError() }
            let turns = try shorts(header.samples * header.bones * 4)
            let places = try points(header.samples * header.bones)
            let gear = try entry.gear.map { item -> Gear in
                let size = item.size ?? [0, 0, 0]
                guard size.count == 3, item.shape == .box ? item.size != nil : item.radius != nil else { throw AnatomyModel.FormatError() }
                return Gear(shape: item.shape, look: item.look, still: item.still, radius: item.radius ?? 0, size: SIMD3(size[0], size[1], size[2]), tilt: item.tilt ?? 0,
                            points: try points((item.still ? 1 : header.samples) * (item.shape == .cylinder ? 2 : 1)))
            }
            motions[entry.id] = Motion(
                yaw: entry.yaw, pitch: entry.pitch, isHold: entry.hold, center: SIMD3(entry.center[0], entry.center[1], entry.center[2]),
                halfWidth: entry.half[0], halfHeight: entry.half[1], gear: gear, samples: header.samples,
                rotations: (0..<header.samples).map { s in
                    (0..<header.bones).map { b in
                        let k = (s * header.bones + b) * 4
                        return SIMD4(turns[k], turns[k + 1], turns[k + 2], turns[k + 3]) / 32_767
                    }
                },
                positions: (0..<header.samples).map { s in Array(places[(s * header.bones)..<((s + 1) * header.bones)]) })
        }
        self.motions = motions
    }

    /// Where a repetition is after some time: up, a short stop, back, a short stop. Speeds up and slows down gently.
    public static func progress(at seconds: Double, move: Double = 1.6, rest: Double = 0.4) -> Double {
        guard seconds.isFinite, seconds > 0 else { return 0 }
        let time = seconds.truncatingRemainder(dividingBy: 2 * (move + rest))
        let x = time < move ? time / move : time < move + rest ? 1 : time < 2 * move + rest ? 1 - (time - move - rest) / move : 0
        return x * x * (3 - 2 * x)
    }
}
