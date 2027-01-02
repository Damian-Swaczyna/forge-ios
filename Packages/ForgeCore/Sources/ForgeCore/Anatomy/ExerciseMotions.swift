import Foundation

/// How the figure and the equipment move in each built-in exercise, read from the file written by
/// tools/anatomy/build_model.py. Metres, in the same directions as `AnatomyModel`.
public struct ExerciseMotions: Sendable {
    public enum Shape: String, Codable, Sendable { case cylinder = "cyl", box }
    public enum Look: String, Codable, Sendable { case steel, dark, pad, cable }

    /// A cable or a simple solid. Cylinders have two ends, boxes one centre.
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
    /// A solid piece of the equipment. It moves as a whole and is never stretched.
    public struct Piece: Sendable {
        /// Its number in `EquipmentModels`.
        public let shape: Int
        public let still: Bool
        fileprivate let places: [SIMD3<Float>]
        fileprivate let turns: [SIMD4<Float>]
    }
    /// A weight stack, and how far its plates are lifted.
    public struct Stack: Sendable {
        /// The middle of its lower side.
        public let base: SIMD3<Float>
        /// Degrees around the vertical; at 0 it shows its plates to the front.
        public let turn: Float
        public let plates: Int
        public let pitch: Float
        fileprivate let lift: [Float]
        public var maxLift: Float { lift.max() ?? 0 }
    }
    /// A place where the weight of the set is drawn.
    public struct Load: Sendable {
        public enum Kind: String, Codable, Sendable { case plates, dumbbell }
        public let kind: Kind
        /// The piece that carries it.
        public let piece: Int
        /// Where the weight begins, seen from the place where the piece turns, and the way it goes on.
        public let place: SIMD3<Float>
        public let axis: SIMD3<Float>
        /// How much of the weight hangs here.
        public let share: Double
        /// The weight of the set includes the bar.
        public let hasBar: Bool
        /// Lifted from the floor, so all big plates have the same size.
        public let hasBumpers: Bool
        /// Metres on the sleeve, or from the middle of a dumbbell to its heads.
        public let room: Float
    }
    public struct Place: Sendable {
        public var position: SIMD3<Float>
        /// x, y, z, w.
        public var rotation: SIMD4<Float>
    }
    public struct Pose: Sendable {
        /// Per joint, as in `AnatomyModel.joints`: x, y, z, w.
        public var rotations: [SIMD4<Float>]
        public var positions: [SIMD3<Float>]
        /// Per cable: one centre or two ends.
        public var gear: [[SIMD3<Float>]]
        /// Per piece of the equipment.
        public var pieces: [Place] = []
        /// Per weight stack: how far the plates are lifted, in metres.
        public var lifts: [Float] = []
    }
    public struct Motion: Sendable {
        /// Degrees the camera goes around the figure and up.
        public let yaw: Float
        public let pitch: Float
        /// Held still instead of repeated.
        public let isHold: Bool
        /// Starts at the top, like a squat: the first half lowers the weight.
        public let startsHigh: Bool
        /// What the camera has to show, from its starting angle: the middle, and half the width and height.
        public let center: SIMD3<Float>
        public let halfWidth: Float
        public let halfHeight: Float
        public let gear: [Gear]
        public let pieces: [Piece]
        public let stacks: [Stack]
        public let loads: [Load]
        fileprivate let samples: Int
        fileprivate let rotations: [[SIMD4<Float>]]
        fileprivate let positions: [[SIMD3<Float>]]

        /// The weight of the set can be seen on the equipment.
        public var showsLoad: Bool { !stacks.isEmpty || !loads.isEmpty }

        /// 0 is the starting position, 1 the end of the movement.
        public func pose(at progress: Double) -> Pose {
            let place = Float(min(1, max(0, progress.isFinite ? progress : 0))) * Float(samples - 1)
            let a = min(samples - 2, Int(place)), t = place - Float(a), t2 = t * t, t3 = t2 * t
            // A curve through the samples, so that nothing changes its speed in one moment.
            let before = max(0, a - 1), after = min(samples - 1, a + 2)
            let k0 = (-t3 + 2 * t2 - t) / 2, k1 = (3 * t3 - 5 * t2 + 2) / 2, k2 = (-3 * t3 + 4 * t2 + t) / 2, k3 = (t3 - t2) / 2
            func point(_ of: (Int) -> SIMD3<Float>) -> SIMD3<Float> { of(before) * k0 + of(a) * k1 + of(a + 1) * k2 + of(after) * k3 }
            func turn(_ of: (Int) -> SIMD4<Float>) -> SIMD4<Float> {
                let q0 = of(before) * k0, q1 = of(a) * k1, q2 = of(a + 1) * k2, q3 = of(after) * k3
                let q = q0 + q1 + q2 + q3
                return q / (q * q).sum().squareRoot()
            }
            return Pose(
                rotations: rotations[a].indices.map { b in turn { rotations[$0][b] } },
                positions: positions[a].indices.map { b in point { positions[$0][b] } },
                gear: gear.map { item in
                    let n = item.shape == .cylinder ? 2 : 1
                    return (0..<n).map { k in item.still ? item.points[k] : point { item.points[$0 * n + k] } }
                },
                pieces: pieces.map { item in item.still ? Place(position: item.places[0], rotation: item.turns[0]) : Place(position: point { item.places[$0] }, rotation: turn { item.turns[$0] }) },
                lifts: stacks.map { stack in max(0, stack.lift[before] * k0 + stack.lift[a] * k1 + stack.lift[a + 1] * k2 + stack.lift[after] * k3) })
        }
    }

    private struct Header: Decodable {
        struct Item: Decodable {
            var shape: Shape
            var look: Look
            var still: Bool
            var radius: Float?
            var size: [Float]?
            var tilt: Float?
            func count(_ samples: Int) -> Int { (still ? 1 : samples) * (shape == .cylinder ? 6 : 3) }
        }
        struct Piece: Decodable {
            var piece: Int
            var still: Bool
            func count(_ samples: Int) -> Int { (still ? 1 : samples) * 7 }
        }
        struct Stack: Decodable {
            var at: [Float]
            var turn: Float
            var plates: Int
            var pitch: Float
            var lift: [Float]
        }
        struct Load: Decodable {
            var kind: ExerciseMotions.Load.Kind
            var part: Int
            var at: [Float]
            var axis: [Float]
            var room: Float
            var share: Double
            var bar: Bool
            var bumpers: Bool
        }
        struct Entry: Decodable {
            var id: String
            var yaw: Float
            var pitch: Float
            var hold: Bool
            var down: Bool?
            var center: [Float]
            var half: [Float]
            var gear: [Item]
            var parts: [Piece]?
            var stacks: [Stack]?
            var loads: [Load]?
        }
        var samples: Int
        var bones: Int
        var motions: [Entry]
    }

    private let data: Data
    private let samples: Int
    private let bones: Int
    /// What is known about each exercise, and where its numbers start. The numbers are only read for the exercise that is shown.
    private let entries: [String: (entry: Header.Entry, start: Int)]
    public var ids: [String] { Array(entries.keys) }

    public init(data source: Data) throws {
        data = Data(source)
        let (head, first) = try FileHead.read(data, mark: "FORGEMO2")
        let header = try JSONDecoder().decode(Header.self, from: head)
        guard header.samples >= 2, header.samples < 1000, (1...255).contains(header.bones) else { throw AnatomyModel.FormatError() }
        samples = header.samples
        bones = header.bones
        var at = first, entries: [String: (entry: Header.Entry, start: Int)] = [:]
        for entry in header.motions {
            let parts = entry.parts ?? []
            guard entry.center.count == 3, entry.half.count == 2,
                  entry.gear.allSatisfy({ ($0.size ?? [0, 0, 0]).count == 3 && ($0.shape == .box ? $0.size != nil : $0.radius != nil) }),
                  (entry.stacks ?? []).allSatisfy({ $0.at.count == 3 && $0.lift.count == header.samples && (1...60).contains($0.plates) && $0.pitch > 0 }),
                  (entry.loads ?? []).allSatisfy({ $0.at.count == 3 && $0.axis.count == 3 && parts.indices.contains($0.part) }) else { throw AnatomyModel.FormatError() }
            entries[entry.id] = (entry, at)
            at += 2 * (header.samples * header.bones * 7 + entry.gear.reduce(0) { $0 + $1.count(header.samples) } + parts.reduce(0) { $0 + $1.count(header.samples) })
        }
        guard at <= data.count else { throw AnatomyModel.FormatError() }
        self.entries = entries
    }

    public subscript(id: String) -> Motion? {
        guard let (entry, start) = entries[id] else { return nil }
        return data.withUnsafeBytes { bytes in
            var at = start
            func shorts(_ count: Int) -> [Float] {
                defer { at += count * 2 }
                return (0..<count).map { Float(Int16(littleEndian: bytes.loadUnaligned(fromByteOffset: at + 2 * $0, as: Int16.self))) }
            }
            func points(_ count: Int) -> [SIMD3<Float>] {
                let v = shorts(count * 3)
                return (0..<count).map { (k: Int) -> SIMD3<Float> in
                    let first = 3 * k
                    let point = SIMD3<Float>(v[first], v[first + 1], v[first + 2])
                    return point / 10_000
                }
            }
            func turns(_ count: Int) -> [SIMD4<Float>] {
                let v = shorts(count * 4)
                return (0..<count).map { (k: Int) -> SIMD4<Float> in
                    let first = 4 * k
                    let turn = SIMD4<Float>(v[first], v[first + 1], v[first + 2], v[first + 3])
                    return turn / 32_767
                }
            }
            func vector(_ v: [Float]) -> SIMD3<Float> { SIMD3(v[0], v[1], v[2]) }
            let rotations = turns(samples * bones), positions = points(samples * bones)
            let gear = entry.gear.map { item in
                Gear(shape: item.shape, look: item.look, still: item.still, radius: item.radius ?? 0, size: vector(item.size ?? [0, 0, 0]), tilt: item.tilt ?? 0, points: points(item.count(samples) / 3))
            }
            let pieces = (entry.parts ?? []).map { item in
                let count = item.still ? 1 : samples, places = points(count)
                return Piece(shape: item.piece, still: item.still, places: places, turns: turns(count))
            }
            return Motion(
                yaw: entry.yaw, pitch: entry.pitch, isHold: entry.hold, startsHigh: entry.down ?? false, center: vector(entry.center),
                halfWidth: entry.half[0], halfHeight: entry.half[1], gear: gear, pieces: pieces,
                stacks: (entry.stacks ?? []).map { Stack(base: vector($0.at), turn: $0.turn, plates: $0.plates, pitch: $0.pitch, lift: $0.lift) },
                loads: (entry.loads ?? []).map { Load(kind: $0.kind, piece: $0.part, place: vector($0.at), axis: vector($0.axis), share: $0.share, hasBar: $0.bar, hasBumpers: $0.bumpers, room: $0.room) },
                samples: samples,
                rotations: (0..<samples).map { Array(rotations[($0 * bones)..<(($0 + 1) * bones)]) },
                positions: (0..<samples).map { Array(positions[($0 * bones)..<(($0 + 1) * bones)]) })
        }
    }

    /// Where a repetition is after some time: up, a short stop, back, a short stop. Speeds up and slows down gently.
    public static func progress(at seconds: Double, move: Double = 1.6, rest: Double = 0.4) -> Double {
        guard seconds.isFinite, seconds > 0 else { return 0 }
        let time = seconds.truncatingRemainder(dividingBy: 2 * (move + rest))
        let x = time < move ? time / move : time < move + rest ? 1 : time < 2 * move + rest ? 1 - (time - move - rest) / move : 0
        return x * x * (3 - 2 * x)
    }

    /// What happens to the weight.
    public enum Phase: Sendable { case lifting, holding, lowering, resting }
    public static func phase(at seconds: Double, move: Double = 1.6, rest: Double = 0.4) -> Phase {
        guard seconds.isFinite, seconds > 0 else { return .resting }
        let time = seconds.truncatingRemainder(dividingBy: 2 * (move + rest))
        return time < move ? .lifting : time < move + rest ? .holding : time < 2 * move + rest ? .lowering : .resting
    }
    /// How strongly the working muscles light up, 0 to 1. It follows the phase of the movement: most while lifting, less while
    /// holding and lowering. It is an illustration, not a measurement of how active a muscle is.
    public static func effort(at seconds: Double, move: Double = 1.6, rest: Double = 0.4) -> Double {
        guard seconds.isFinite, seconds > 0 else { return 0.3 }
        let time = seconds.truncatingRemainder(dividingBy: 2 * (move + rest))
        let keys: [(at: Double, level: Double)] = [(0, 0.3), (move * 0.35, 1), (move * 0.8, 1), (move + rest, 0.8), (move + rest + move * 0.3, 0.62), (2 * move + rest * 0.6, 0.45), (2 * (move + rest), 0.3)]
        guard let next = keys.firstIndex(where: { $0.at > time }), next > 0 else { return 0.3 }
        let a = keys[next - 1], b = keys[next], x = (time - a.at) / (b.at - a.at)
        return a.level + (b.level - a.level) * x * x * (3 - 2 * x)
    }
}
