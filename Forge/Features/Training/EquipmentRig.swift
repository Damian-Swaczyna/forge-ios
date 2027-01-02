import SceneKit
import ForgeCore

/// A machine on the stage. Its groups are rigid and only turn around their axles; the stack follows the cable.
/// The weight comes from the set that is shown, see `show(_:)`.
@MainActor
final class EquipmentRig {
    let node = SCNNode()
    private var groups: [String: SCNNode] = [:]
    private let stack: StackNode?

    /// The shapes never change, so every figure uses the same ones.
    private static var shapes: [String: SCNGeometry] = [:]

    init?(rig: ExerciseMotions.Rig, models: EquipmentModels) {
        guard let machine = models[rig.model] else { return nil }
        for group in machine.groups {
            let made = Self.node(group, of: rig.model)
            made.simdPosition = group.pivot
            node.addChildNode(made)
            groups[group.name] = made
        }
        stack = machine.stack.flatMap { StackNode(stack: $0, pieces: models["stack"]?.groups ?? []) }
        if let stack { node.addChildNode(stack.node) }
    }

    func apply(_ pose: ExerciseMotions.Pose) {
        for (name, degrees) in pose.turns { groups[name]?.simdOrientation = simd_quatf(angle: degrees * .pi / 180, axis: SIMD3(1, 0, 0)) }
        stack?.lift(pose.lift)
    }
    /// Nil shows the machine without a chosen weight.
    func show(_ weightKg: Double?) { stack?.set(weightKg ?? 0) }

    static func node(_ group: EquipmentModels.Group, of model: String) -> SCNNode {
        let node = SCNNode()
        for part in group.parts {
            let key = "\(model)/\(group.name)/\(part.look.rawValue)"
            let shape = shapes[key] ?? geometry(part)
            shapes[key] = shape
            let child = SCNNode(geometry: shape)
            child.name = part.look.rawValue
            node.addChildNode(child)
        }
        return node
    }
    static func geometry(_ part: EquipmentModels.Part) -> SCNGeometry {
        geometry(positions: part.positions, normals: part.normals, indices: part.indices.map { UInt32($0) }, material: StageLook.equipment(part.look))
    }
    static func geometry(positions: [Float], normals: [Float], indices: [UInt32], material: SCNMaterial) -> SCNGeometry {
        func source(_ values: [Float], _ semantic: SCNGeometrySource.Semantic) -> SCNGeometrySource {
            SCNGeometrySource(data: values.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: semantic, vectorCount: values.count / 3, usesFloatComponents: true,
                              componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: 12)
        }
        let element = SCNGeometryElement(data: indices.withUnsafeBufferPointer { Data(buffer: $0) }, primitiveType: .triangles, primitiveCount: indices.count / 3, bytesPerIndex: 4)
        let geometry = SCNGeometry(sources: [source(positions, .vertex), source(normals, .normal)], elements: [element])
        geometry.materials = [material]
        return geometry
    }
}

/// The weight stack: separate plates on guide rods, the pin and a small extra plate. The plates above the pin move together.
@MainActor
private final class StackNode {
    let node = SCNNode()
    private let stack: EquipmentModels.Stack
    private let pieces: [String: EquipmentModels.Group]
    private var moving = SCNNode(), resting = SCNNode()
    private let pin: SCNNode
    private var setting: StackSetting?

    init?(stack: EquipmentModels.Stack, pieces: [EquipmentModels.Group]) {
        self.stack = stack
        self.pieces = Dictionary(pieces.map { ($0.name, $0) }) { a, _ in a }
        guard let pinPiece = self.pieces["pin"], self.pieces["plate"] != nil, self.pieces["head"] != nil else { return nil }
        pin = EquipmentRig.node(pinPiece, of: "stack")
        node.simdPosition = stack.base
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
        func add(_ name: String, at place: SIMD3<Float>) {
            for part in pieces[name]?.parts ?? [] {
                var shape = shapes[part.look] ?? ([], [], [])
                let first = UInt32(shape.positions.count / 3)
                for (n, value) in part.positions.enumerated() { shape.positions.append(value + place[n % 3]) }
                shape.normals += part.normals
                shape.indices += part.indices.map { UInt32($0) + first }
                shapes[part.look] = shape
            }
        }
        for plate in plates { add(plate == stack.plates - 1 ? "head" : "plate", at: SIMD3(0, 0, height(plate))) }
        if extra { add("extra", at: SIMD3(0.02, 0, Float(stack.plates) * stack.pitch + 0.009)) }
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
