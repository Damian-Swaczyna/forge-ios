import SceneKit
import SwiftUI
import ForgeCore

/// The figure in 3D: drag to turn, pinch to zoom, tap a muscle for details.
struct MuscleModelView: View {
    let title: String
    let intensities: [MuscleGroup: Double]
    let loads: [MuscleGroup: MuscleLoad]
    let sessions: [SessionRecord]
    let scopeTitle: String
    @Environment(\.dismiss) private var dismiss
    @State private var scene: MuscleScene?
    @State private var failed = false
    @State private var selected: MuscleGroup?
    @State private var details: MuscleGroup?

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                RadialGradient(colors: [.stageTop, .stageBottom], center: .init(x: 0.5, y: 0.4), startRadius: 10, endRadius: 520).ignoresSafeArea()
                if let scene {
                    MuscleSceneView(scene: scene) { muscle in withAnimation(.snappy) { selected = muscle } }
                        .ignoresSafeArea(edges: .bottom)
                        .accessibilityElement()
                        .accessibilityLabel("Model 3D mięśni")
                        .accessibilityIdentifier("muscleModel")
                    VStack(spacing: Space.m) {
                        if let selected { info(selected).transition(.move(edge: .bottom).combined(with: .opacity)) }
                        HStack(spacing: Space.s) {
                            ForEach(MuscleScene.Angle.allCases) { angle in Chip(title: angle.rawValue, isOn: false) { scene.turn(to: angle) } }
                        }
                    }
                    .padding(Space.l)
                } else if failed {
                    EmptyCard(icon: "cube.transparent", title: "Nie udało się wczytać modelu", message: "Mapa z przodu i z tyłu nadal działa.").padding(Space.l).frame(maxHeight: .infinity)
                } else {
                    ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Zamknij") { dismiss() } } }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .environment(\.colorScheme, .dark)
        .tint(Color.forgeAccentText)
        .task {
            guard scene == nil else { return }
            guard let model = await MuscleScene.load() else {
                failed = true
                return
            }
            let made = MuscleScene(model: model)
            made.show(intensities, selected: nil)
            scene = made
        }
        .onChange(of: selected) { scene?.show(intensities, selected: selected) }
        .sheet(item: $details) { MuscleDetailSheet(muscle: $0, scope: sessions, scopeTitle: scopeTitle) }
    }

    private func info(_ muscle: MuscleGroup) -> some View {
        Button { details = muscle } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(muscle.name).font(.headline)
                    Text(muscle.anatomicalName).font(.footnote).foregroundStyle(Color.forgeSecondary).multilineTextAlignment(.leading)
                }
                Spacer()
                Text("\(NumberText.short(loads[muscle]?.effectiveSets ?? 0)) serii").font(.subheadline.weight(.semibold)).monospacedDigit()
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Color.forgeSecondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .forgeCard()
        .accessibilityIdentifier("muscleInfo")
        .accessibilityHint("Pokazuje szczegóły mięśnia")
    }
}

/// Builds the SceneKit scene once and only changes colours afterwards.
@MainActor
final class MuscleScene {
    enum Angle: String, CaseIterable, Identifiable {
        case front = "Przód", side = "Bok", back = "Tył"
        var id: String { rawValue }
        var radians: Float {
            switch self {
            case .front: 0
            case .side: .pi / 2
            case .back: .pi
            }
        }
    }

    let scene = SCNScene()
    let camera = SCNNode()
    /// Holds the figure in the directions of the file. Equipment goes here too.
    let body = SCNNode()
    /// The joints that move the figure. Empty when it stands still.
    private(set) var bones: [SCNNode] = []
    private let turntable = SCNNode()
    private let tilt = SCNNode()
    private var materials: [MuscleGroup: SCNMaterial] = [:]
    private var yaw: Float = 0.35
    /// A little from above, so that the plate under the feet is seen.
    private static let restingPitch: Float = 0.06
    private var pitch: Float = restingPitch
    private static let restingScale = 1.04
    private static let restingHeight: Float = -0.13
    /// The view without any zoom.
    private var fullScale = restingScale
    private let fullHeight: Float
    private static let muscleColor = UIColor(white: 0.60, alpha: 1)

    /// Reads the model away from the main thread.
    static func load() async -> AnatomyModel? {
        await Task.detached(priority: .userInitiated) {
            guard let url = Bundle.main.url(forResource: "Anatomy3D", withExtension: "bin"), let data = try? Data(contentsOf: url) else { return nil }
            return try? AnatomyModel(data: data)
        }.value
    }

    init(model: AnatomyModel, motion: ExerciseMotions.Motion? = nil) {
        fullHeight = motion == nil ? Self.restingHeight : 0
        let fibres = Self.fibreTexture()
        var others: [AnatomyModel.Tissue: SCNMaterial] = [:]
        if motion != nil {
            bones = model.joints.map { joint in
                let bone = SCNNode()
                bone.simdPosition = joint
                body.addChildNode(bone)
                return bone
            }
        }
        for part in model.parts {
            let material: SCNMaterial
            if let muscle = part.muscle {
                material = materials[muscle] ?? Self.material(Self.muscleColor, roughness: 0.46, fibres: fibres)
                materials[muscle] = material
            } else {
                material = others[part.tissue] ?? Self.neutral(part.tissue, fibres: fibres)
                others[part.tissue] = material
            }
            let node = SCNNode(geometry: Self.geometry(part, material: material))
            node.name = part.muscle?.rawValue
            if motion != nil {
                // Bending opens small gaps between muscles; the inner sides close them.
                material.isDoubleSided = true
                node.skinner = Self.skinner(part, geometry: node.geometry, bones: bones, joints: model.joints)
            }
            body.addChildNode(node)
        }
        // The file is z up with the face towards -y. SceneKit is y up and looks along -z.
        body.eulerAngles.x = -.pi / 2
        if let motion {
            body.position = SCNVector3(-motion.center.x, -motion.center.z, motion.center.y)
            yaw = -motion.yaw * .pi / 180
            pitch = motion.pitch * .pi / 180
        } else {
            body.position = SCNVector3(0, -0.815, -0.09)
        }
        turntable.addChildNode(body)
        turntable.addChildNode(Self.floor(at: motion.map { -$0.center.z } ?? -0.815))
        tilt.addChildNode(turntable)
        scene.rootNode.addChildNode(tilt)

        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.orthographicScale = Self.restingScale
        camera.camera?.zNear = 0.1
        camera.camera?.zFar = 10
        camera.position = SCNVector3(0, fullHeight, 3)
        scene.rootNode.addChildNode(camera)
        light(.directional, 950, from: SCNVector3(-2.2, 2.4, 2.6))
        light(.directional, 260, from: SCNVector3(2.4, 0.6, 2))
        light(.directional, 750, from: SCNVector3(-1.8, 1, -2.4))
        light(.directional, 750, from: SCNVector3(1.8, 1, -2.4))
        light(.ambient, 260, from: SCNVector3Zero)
        applyRotation()
    }

    private func light(_ type: SCNLight.LightType, _ intensity: CGFloat, from position: SCNVector3) {
        let node = SCNNode()
        node.light = SCNLight()
        node.light?.type = type
        node.light?.intensity = intensity
        node.position = position
        if type == .directional { node.look(at: SCNVector3Zero) }
        scene.rootNode.addChildNode(node)
    }

    func show(_ intensities: [MuscleGroup: Double], selected: MuscleGroup?, animated: Bool = true) {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = animated ? 0.3 : 0
        for (muscle, material) in materials {
            let value = min(1, max(0, intensities[muscle] ?? 0))
            material.diffuse.contents = Self.mix(Self.muscleColor, UIColor(Color.stageAccent), value)
            let glow = muscle == selected ? UIColor(white: 0.32, alpha: 1) : Self.mix(.black, UIColor(Color.stageAccent), value * 0.14)
            material.emission.contents = glow
        }
        SCNTransaction.commit()
    }

    func turn(to angle: Angle) {
        // The shorter way round.
        let turn = Float.pi * 2
        yaw = angle.radians + ((yaw - angle.radians) / turn).rounded() * turn
        pitch = Self.restingPitch
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.6
        applyRotation()
        resetZoom()
        SCNTransaction.commit()
    }
    var isZoomed: Bool { (camera.camera?.orthographicScale ?? fullScale) < fullScale * 0.98 }
    func resetZoom() {
        camera.camera?.orthographicScale = fullScale
        camera.position.y = fullHeight
    }
    func drag(x: Float, y: Float) {
        yaw += x
        pitch = min(0.6, max(-0.6, pitch + y))
        applyRotation()
    }
    func zoom(by factor: Double, towards height: Float) {
        guard let lens = camera.camera else { return }
        let old = lens.orthographicScale
        lens.orthographicScale = min(fullScale, max(fullScale * 0.21, old / factor))
        // Keeps the pinched height in place.
        let limit = Float(fullScale - lens.orthographicScale)
        camera.position.y = min(limit, max(-limit, camera.position.y - fullHeight + height * Float(old - lens.orthographicScale))) + fullHeight
    }
    private func applyRotation() {
        turntable.eulerAngles.y = yaw
        tilt.eulerAngles.x = pitch
    }

    /// Makes a movement fill the view.
    func fit(halfWidth: Float, halfHeight: Float, aspect: Float) {
        fullScale = Double(max(halfHeight, halfWidth / max(0.1, aspect)) * 1.04)
        resetZoom()
    }

    // MARK: Building

    private static func skinner(_ part: AnatomyModel.Part, geometry: SCNGeometry?, bones: [SCNNode], joints: [SIMD3<Float>]) -> SCNSkinner {
        let n = part.positions.count / 3
        let weights = SCNGeometrySource(data: part.weights.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: .boneWeights, vectorCount: n, usesFloatComponents: true,
                                        componentsPerVector: 4, bytesPerComponent: 4, dataOffset: 0, dataStride: 16)
        let indices = SCNGeometrySource(data: Data(part.bones), semantic: .boneIndices, vectorCount: n, usesFloatComponents: false,
                                        componentsPerVector: 4, bytesPerComponent: 1, dataOffset: 0, dataStride: 4)
        let inverse = joints.map { NSValue(scnMatrix4: SCNMatrix4MakeTranslation(-$0.x, -$0.y, -$0.z)) }
        return SCNSkinner(baseGeometry: geometry, bones: bones, boneInverseBindTransforms: inverse, boneWeights: weights, boneIndices: indices)
    }

    private static func geometry(_ part: AnatomyModel.Part, material: SCNMaterial) -> SCNGeometry {
        func source(_ values: [Float], _ semantic: SCNGeometrySource.Semantic, _ n: Int) -> SCNGeometrySource {
            SCNGeometrySource(data: values.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: semantic, vectorCount: values.count / n, usesFloatComponents: true,
                              componentsPerVector: n, bytesPerComponent: 4, dataOffset: 0, dataStride: 4 * n)
        }
        // Vertex colours darken the places that light can't reach.
        let shade = part.light.flatMap { light -> [Float] in
            let v = 0.22 + 0.78 * light
            return [v, v, v, 1]
        }
        // One texture repeat is 40 mm across and 260 mm along the fibres.
        var uv = part.fibres
        for i in stride(from: 0, to: uv.count, by: 2) {
            uv[i] /= 40
            uv[i + 1] /= 260
        }
        let element = SCNGeometryElement(data: part.indices.withUnsafeBufferPointer { Data(buffer: $0) }, primitiveType: .triangles,
                                         primitiveCount: part.indices.count / 3, bytesPerIndex: 2)
        let geometry = SCNGeometry(sources: [source(part.positions, .vertex, 3), source(part.normals, .normal, 3), source(shade, .color, 4), source(uv, .texcoord, 2)],
                                   elements: [element])
        geometry.materials = [material]
        return geometry
    }

    /// A ring of fine lines under the figure, like the plate of a measuring stand. It turns with the figure.
    private static func floor(at height: Float) -> SCNNode {
        var points: [SCNVector3] = [], corners: [Int32] = []
        let count = 72
        for i in 0..<count {
            let angle = Float(i) / Float(count) * 2 * .pi, outer: Float = 0.56, inner = outer - (i % 18 == 0 ? 0.07 : i % 6 == 0 ? 0.05 : 0.032)
            let along = SIMD2(cos(angle), sin(angle)), across = SIMD2(-along.y, along.x) * 0.0024
            let first = Int32(points.count)
            for corner in [along * inner - across, along * inner + across, along * outer + across, along * outer - across] { points.append(SCNVector3(corner.x, 0, corner.y)) }
            corners += [0, 1, 2, 0, 2, 3].map { first + $0 }
        }
        let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: points)], elements: [SCNGeometryElement(indices: corners, primitiveType: .triangles)])
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = UIColor(white: 0.42, alpha: 1)
        material.isDoubleSided = true
        geometry.materials = [material]
        let node = SCNNode(geometry: geometry)
        node.position.y = height
        return node
    }

    private static func neutral(_ tissue: AnatomyModel.Tissue, fibres: CGImage?) -> SCNMaterial {
        switch tissue {
        case .muscle, .neutral: material(UIColor(white: 0.52, alpha: 1), roughness: 0.55, fibres: fibres)
        case .tendon: material(UIColor(white: 0.68, alpha: 1), roughness: 0.5, fibres: fibres)
        case .bone: material(UIColor(white: 0.50, alpha: 1), roughness: 0.7, fibres: nil)
        case .skin: material(UIColor(red: 0.38, green: 0.385, blue: 0.40, alpha: 1), roughness: 0.6, fibres: nil)
        }
    }

    private static func material(_ color: UIColor, roughness: CGFloat, fibres: CGImage?) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .blinn
        material.diffuse.contents = color
        material.specular.contents = UIColor(white: 0.55 - roughness * 0.6, alpha: 1)
        material.shininess = 0.25
        if let fibres {
            material.multiply.contents = fibres
            material.multiply.wrapS = .repeat
            material.multiply.wrapT = .repeat
            material.multiply.mipFilter = .linear
            material.multiply.maxAnisotropy = 8
        }
        return material
    }

    /// Fine streaks along the muscle, drawn once. The seed is fixed, so the figure always looks the same.
    /// Plain 8-bit RGBA: UIGraphicsImageRenderer may pick a pixel format that Metal refuses.
    private static func fibreTexture() -> CGImage? {
        let width = 256, height = 512
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        var seed: UInt64 = 7
        func random() -> CGFloat {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return CGFloat(seed >> 40) / CGFloat(1 << 24)
        }
        func fill(_ white: CGFloat, _ alpha: CGFloat) { context.setFillColor(red: white, green: white, blue: white, alpha: alpha) }
        fill(0.93, 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        for _ in 0..<520 {
            let w = 0.6 + random() * 2.2, h = 120 + random() * 320
            let x = random() * CGFloat(width), y = random() * CGFloat(height)
            if random() < 0.62 { fill(0.45, 0.10 + random() * 0.18) } else { fill(1, 0.12 + random() * 0.2) }
            // Drawn again on the other side of each edge, so the repeat has no seam.
            for dx in [0, -CGFloat(width)] { for dy in [0, -CGFloat(height)] { context.fillEllipse(in: CGRect(x: x + dx, y: y + dy, width: w, height: h)) } }
        }
        return context.makeImage()
    }

    private static func mix(_ a: UIColor, _ b: UIColor, _ t: Double) -> UIColor {
        var (r1, g1, b1, a1, r2, g2, b2, a2) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let t = CGFloat(t)
        return UIColor(red: r1 + (r2 - r1) * t, green: g1 + (g2 - g1) * t, blue: b1 + (b2 - b1) * t, alpha: 1)
    }
}

private struct MuscleSceneView: UIViewRepresentable {
    let scene: MuscleScene
    let onTap: (MuscleGroup?) -> Void

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = scene.scene
        view.pointOfView = scene.camera
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.addGestureRecognizer(UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan)))
        view.addGestureRecognizer(UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pinch)))
        view.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap)))
        return view
    }
    func updateUIView(_ view: SCNView, context: Context) { context.coordinator.onTap = onTap }
    func makeCoordinator() -> Coordinator { Coordinator(scene: scene, onTap: onTap) }

    @MainActor
    final class Coordinator: NSObject {
        let scene: MuscleScene
        var onTap: (MuscleGroup?) -> Void
        init(scene: MuscleScene, onTap: @escaping (MuscleGroup?) -> Void) {
            self.scene = scene
            self.onTap = onTap
        }

        @objc func pan(_ gesture: UIPanGestureRecognizer) {
            let move = gesture.translation(in: gesture.view)
            gesture.setTranslation(.zero, in: gesture.view)
            scene.drag(x: Float(move.x) * 0.01, y: Float(move.y) * 0.005)
        }
        @objc func pinch(_ gesture: UIPinchGestureRecognizer) {
            guard let view = gesture.view, view.bounds.height > 0 else { return }
            let height = 1 - 2 * gesture.location(in: view).y / view.bounds.height
            scene.zoom(by: Double(gesture.scale), towards: Float(height))
            gesture.scale = 1
        }
        @objc func tap(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view as? SCNView else { return }
            let hit = view.hitTest(gesture.location(in: view), options: [.searchMode: SCNHitTestSearchMode.closest.rawValue]).first
            onTap(hit?.node.name.flatMap(MuscleGroup.init(rawValue:)))
        }
    }
}
