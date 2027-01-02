import SceneKit
import ForgeCore

/// What the user has in the gym: needed to put the right plates on a bar.
struct LoadGear: Equatable {
    var barKg = 20.0
    var platesKg = Plates.standardKg
}

/// The equipment of one exercise on the stage. Its pieces are rigid and only move as a whole; the stacks follow the cables.
/// The weight comes from the set that is shown, see `show(_:gear:)`.
@MainActor
final class EquipmentRig {
    let node = SCNNode()
    private let pieces: [(node: SCNNode, still: Bool)]
    private let stacks: [StackNode]
    private let loads: [LoadNode]

    /// The shapes never change, so every figure uses the same ones. The newest are kept, which is enough for going back and forth.
    private static var shapes: [Int: [(geometry: SCNGeometry, look: String)]] = [:]
    private static var recent: [Int] = []

    init?(motion: ExerciseMotions.Motion, models: EquipmentModels) {
        guard !motion.pieces.isEmpty else { return nil }
        let pose = motion.pose(at: 0)
        pieces = zip(motion.pieces, pose.pieces).map { piece, place in
            let made = Self.node(piece.shape, of: models)
            made.simdPosition = place.position
            made.simdOrientation = simd_quatf(vector: place.rotation)
            return (made, piece.still)
        }
        stacks = motion.stacks.map { StackNode(stack: $0, models: models) }
        loads = motion.loads.map(LoadNode.init)
        for (piece, _) in pieces { node.addChildNode(piece) }
        for stack in stacks { node.addChildNode(stack.node) }
        for load in loads { pieces[load.load.piece].node.addChildNode(load.node) }
    }

    func apply(_ pose: ExerciseMotions.Pose) {
        for (piece, place) in zip(pieces, pose.pieces) where !piece.still {
            piece.node.simdPosition = place.position
            piece.node.simdOrientation = simd_quatf(vector: place.rotation)
        }
        for (stack, lift) in zip(stacks, pose.lifts) { stack.lift(lift) }
    }
    /// Nil shows the equipment without a chosen weight.
    func show(_ weightKg: Double?, gear: LoadGear) {
        for stack in stacks { stack.set(weightKg ?? 0) }
        for load in loads { load.set(weightKg, gear: gear) }
    }

    static func node(_ number: Int, of models: EquipmentModels) -> SCNNode {
        let made = shapes[number] ?? models.piece(number).map { (geometry($0), $0.look.rawValue) }
        shapes[number] = made
        recent.removeAll { $0 == number }
        recent.append(number)
        if recent.count > 48 { shapes[recent.removeFirst()] = nil }
        let node = SCNNode()
        for (shape, look) in made {
            let child = SCNNode(geometry: shape)
            child.name = look
            node.addChildNode(child)
        }
        return node
    }
    static func geometry(_ part: EquipmentModels.Part) -> SCNGeometry {
        let element = SCNGeometryElement(data: part.indices.withUnsafeBufferPointer { Data(buffer: $0) }, primitiveType: .triangles, primitiveCount: part.indices.count / 3, bytesPerIndex: 2)
        return geometry(positions: part.positions, normals: part.normals, element: element, material: StageLook.equipment(part.look))
    }
    static func geometry(positions: [Float], normals: [Float], indices: [UInt32], material: SCNMaterial) -> SCNGeometry {
        let element = SCNGeometryElement(data: indices.withUnsafeBufferPointer { Data(buffer: $0) }, primitiveType: .triangles, primitiveCount: indices.count / 3, bytesPerIndex: 4)
        return geometry(positions: positions, normals: normals, element: element, material: material)
    }
    private static func geometry(positions: [Float], normals: [Float], element: SCNGeometryElement, material: SCNMaterial) -> SCNGeometry {
        func source(_ values: [Float], _ semantic: SCNGeometrySource.Semantic) -> SCNGeometrySource {
            SCNGeometrySource(data: values.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: semantic, vectorCount: values.count / 3, usesFloatComponents: true,
                              componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: 12)
        }
        let geometry = SCNGeometry(sources: [source(positions, .vertex), source(normals, .normal)], elements: [element])
        geometry.materials = [material]
        return geometry
    }
}

/// Plates on a sleeve or the two heads of a dumbbell. They hang on the piece that carries them, so they move with it.
@MainActor
private final class LoadNode {
    let load: ExerciseMotions.Load
    let node = SCNNode()
    private var shown: (plates: [LoadLook.Plate], radius: Float)?

    init(load: ExerciseMotions.Load) {
        self.load = load
        node.simdPosition = load.place
        // The turned shapes stand along x.
        node.simdOrientation = load.axis.x < -0.999 ? simd_quatf(angle: .pi, axis: SIMD3(0, 0, 1)) : simd_quatf(from: SIMD3(1, 0, 0), to: simd_normalize(load.axis))
    }

    func set(_ weightKg: Double?, gear: LoadGear) {
        var shape = TurnedShape()
        switch load.kind {
        case .plates:
            let plates = LoadLook.plates(weightKg: weightKg, barKg: load.hasBar ? gear.barKg : 0, sizesKg: gear.platesKg, share: load.share, isBumper: load.hasBumpers, room: load.room)
            guard shown?.plates != plates else { return }
            shown = (plates, 0)
            var x: Float = 0
            for plate in plates {
                shape.plate(plate, at: x, isBumper: load.hasBumpers && plate.radius > 0.22)
                x += plate.thickness + 0.001
            }
            // The collar that keeps the plates on.
            if load.hasBar { shape.turn(.steel, [(x, 0.0247), (x, 0.037), (x + 0.004, 0.040), (x + 0.020, 0.040), (x + 0.024, 0.037), (x + 0.024, 0.0247)]) }
        case .dumbbell:
            let head = LoadLook.dumbbell(weightKg: weightKg)
            guard shown?.radius != head.radius else { return }
            shown = ([], head.radius)
            for side in [Float(-1), 1] { shape.head(radius: head.radius, length: head.length, from: load.room, side: side) }
        }
        for child in node.childNodes { child.removeFromParentNode() }
        for made in shape.nodes() { node.addChildNode(made) }
    }
}

/// Round shapes around the x axis, one geometry per material.
@MainActor
private struct TurnedShape {
    private var shapes: [EquipmentModels.Look: (positions: [Float], normals: [Float], indices: [UInt32])] = [:]

    /// `profile`: places along the axle and the radius there. Every step keeps its sharp edge.
    mutating func turn(_ look: EquipmentModels.Look, _ profile: [(x: Float, r: Float)], around count: Int = 48) {
        var shape = shapes[look] ?? ([], [], [])
        for (a, b) in zip(profile, profile.dropFirst()) {
            let dx = b.x - a.x, dr = b.r - a.r, length = (dx * dx + dr * dr).squareRoot()
            guard length > 1e-6 else { continue }
            let first = UInt32(shape.positions.count / 3)
            for k in 0...count {
                let angle = Float(k) / Float(count) * 2 * .pi, c = cos(angle), s = sin(angle)
                for end in [a, b] {
                    shape.positions += [end.x, end.r * c, end.r * s]
                    shape.normals += [-dr / length, dx / length * c, dx / length * s]
                }
            }
            for k in 0..<UInt32(count) {
                let i = first + 2 * k
                shape.indices += [i, i + 2, i + 1, i + 1, i + 2, i + 3]
            }
        }
        shapes[look] = shape
    }

    /// A plate with a raised rim and hub, like cast iron, or a flat rubber one with a steel middle.
    mutating func plate(_ plate: LoadLook.Plate, at x: Float, isBumper: Bool) {
        let r = plate.radius, t = plate.thickness, hole: Float = 0.0255, edge = min(0.004, t * 0.25), dish = min(0.006, t * 0.28), rim = r * 0.86, hub = min(0.052, r * 0.48)
        if isBumper {
            turn(.rubber, [(x, 0.055), (x, r - edge), (x + edge, r), (x + t - edge, r), (x + t, r - edge), (x + t, 0.055)], around: 64)
            turn(.steel, [(x + 0.001, hole), (x + 0.001, 0.055), (x + t - 0.001, 0.055), (x + t - 0.001, hole)])
            turn(.plateEdge, [(x + t + 0.0004, r * 0.82), (x + t + 0.0004, r * 0.80)], around: 64)
        } else {
            turn(.plate, [(x, hole), (x, hub), (x + dish, hub + 0.004), (x + dish, rim - 0.004), (x, rim), (x, r - edge), (x + edge, r), (x + t - edge, r), (x + t, r - edge), (x + t, rim), (x + t - dish, rim - 0.004), (x + t - dish, hub + 0.004), (x + t, hub), (x + t, hole)], around: 64)
            turn(.plateEdge, [(x + t + 0.0003, r * 0.925), (x + t + 0.0003, r * 0.90)], around: 64)
        }
    }

    mutating func head(radius r: Float, length: Float, from start: Float, side: Float) {
        let edge = min(0.008, r * 0.14), neck = min(0.021, r * 0.6)
        func at(_ x: Float) -> Float { side * (start + x) }
        var body: [(x: Float, r: Float)] = [(at(0), 0.014), (at(0), neck), (at(0.004), neck), (at(0.005), r - edge), (at(0.005 + edge), r), (at(length - edge), r), (at(length), r - edge), (at(length), r * 0.62), (at(length - 0.003), r * 0.58), (at(length - 0.003), 0)]
        var ring: [(x: Float, r: Float)] = [(at(length + 0.0004), r * 0.745), (at(length + 0.0004), r * 0.70)]
        // The outline runs along +x, so that the surface faces out.
        if side < 0 {
            body.reverse()
            ring.reverse()
        }
        turn(.plastic, body, around: 40)
        turn(.plateEdge, ring, around: 40)
    }

    func nodes() -> [SCNNode] {
        shapes.map { look, shape in SCNNode(geometry: EquipmentRig.geometry(positions: shape.positions, normals: shape.normals, indices: shape.indices, material: StageLook.equipment(look))) }
    }
}

/// The weight stack: separate plates on guide rods, the pin and a small extra plate. The plates above the pin move together.
@MainActor
private final class StackNode {
    let node = SCNNode()
    private let stack: ExerciseMotions.Stack
    private let pieces: [EquipmentModels.StackPiece: [EquipmentModels.Part]]
    private var moving = SCNNode(), resting = SCNNode()
    private let pin: SCNNode
    private var setting: StackSetting?

    /// The pieces are the same for every stack.
    private static var unpacked: [EquipmentModels.StackPiece: [EquipmentModels.Part]] = [:]

    init(stack: ExerciseMotions.Stack, models: EquipmentModels) {
        self.stack = stack
        if Self.unpacked.isEmpty { for name in EquipmentModels.StackPiece.allCases { Self.unpacked[name] = models.piece(models.stackPiece(name)) } }
        pieces = Self.unpacked
        pin = EquipmentRig.node(models.stackPiece(.pin), of: models)
        node.simdPosition = stack.base
        node.simdOrientation = simd_quatf(angle: stack.turn * .pi / 180, axis: SIMD3(0, 0, 1))
        node.addChildNode(pin)
        set(0)
    }

    func lift(_ metres: Float) {
        moving.simdPosition.z = metres
        pin.simdPosition.z = height(stack.plates - (setting?.lifted ?? 1)) + metres
    }

    func set(_ weightKg: Double) {
        let new = StackSetting(weightKg: weightKg, plates: stack.plates)
        guard new != setting else { return }
        setting = new
        let lifted = moving.simdPosition.z
        moving.removeFromParentNode()
        resting.removeFromParentNode()
        let first = stack.plates - new.lifted
        resting = pile(0..<first, lifted: false, extra: false)
        moving = pile(first..<stack.plates, lifted: !new.isEmpty, extra: new.hasExtra)
        node.addChildNode(resting)
        node.addChildNode(moving)
        pin.isHidden = new.isEmpty
        lift(lifted)
    }

    private func height(_ plate: Int) -> Float { (Float(plate) + 0.5) * stack.pitch }

    /// Plates as one shape per material, so that twenty of them cost as many draw calls as one.
    private func pile(_ plates: Range<Int>, lifted: Bool, extra: Bool) -> SCNNode {
        var shapes: [EquipmentModels.Look: (positions: [Float], normals: [Float], indices: [UInt32])] = [:]
        func add(_ name: EquipmentModels.StackPiece, at place: SIMD3<Float>) {
            for part in pieces[name] ?? [] {
                var shape = shapes[part.look] ?? ([], [], [])
                let first = UInt32(shape.positions.count / 3)
                for (n, value) in part.positions.enumerated() { shape.positions.append(value + place[n % 3]) }
                shape.normals += part.normals
                shape.indices += part.indices.map { UInt32($0) + first }
                shapes[part.look] = shape
            }
        }
        for plate in plates { add(plate == stack.plates - 1 ? .head : .plate, at: SIMD3(0, 0, height(plate))) }
        if extra { add(.extra, at: SIMD3(0.02, 0, Float(stack.plates) * stack.pitch + 0.009)) }
        let whole = SCNNode()
        for (look, shape) in shapes {
            let material = switch look {
            case .plate where lifted: StageLook.liftedPlate
            case .plateEdge where lifted: StageLook.equipment(.accent)
            default: StageLook.equipment(look)
            }
            whole.addChildNode(SCNNode(geometry: EquipmentRig.geometry(positions: shape.positions, normals: shape.normals, indices: shape.indices, material: material)))
        }
        return whole
    }
}
