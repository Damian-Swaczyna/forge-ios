import SceneKit
import SwiftUI
import ForgeCore

/// The figure doing the exercise, with the working muscles lit. Shows nothing for exercises without a recorded movement.
struct ExerciseAnimation: View {
    let slug: String
    let intensities: [MuscleGroup: Double]
    var height: CGFloat = 340
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var figure: ExerciseFigure?
    @State private var isPlaying = false
    @State private var failed = false

    /// Most built-in exercises have a movement; ones the user made don't.
    static func isAvailable(_ slug: String) -> Bool { ExerciseCatalog.hasMotion(slug) }

    var body: some View {
        if Self.isAvailable(slug), !failed {
            VStack(spacing: Space.s) {
                ZStack(alignment: .bottomTrailing) {
                    RadialGradient(colors: [.stageTop, .stageBottom], center: .init(x: 0.5, y: 0.4), startRadius: 10, endRadius: height)
                    if let figure {
                        ExerciseFigureView(figure: figure, isPlaying: isPlaying)
                            .accessibilityElement()
                            .accessibilityLabel("Animacja ćwiczenia")
                            .accessibilityIdentifier("exerciseAnimation")
                        Button(isPlaying ? "Zatrzymaj animację" : "Odtwórz animację", systemImage: isPlaying ? "pause.fill" : "play.fill") { isPlaying.toggle() }
                            .labelStyle(.iconOnly)
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(.white.opacity(0.14), in: .circle)
                            .padding(Space.m)
                            .accessibilityIdentifier("animationPlayPause")
                    } else {
                        ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(height: height)
                .clipShape(.rect(cornerRadius: Space.radius))
                Text("Ruch jest poglądowy. Przeciągnij w bok, aby obejrzeć go z innej strony.")
                    .font(.footnote).foregroundStyle(Color.forgeSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .task(id: slug) {
                guard figure == nil else { return }
                guard let files = await ExerciseFigure.load(), let motion = files.motions[slug] else {
                    failed = true
                    return
                }
                let made = ExerciseFigure(model: files.model, motion: motion)
                made.muscles.show(intensities, selected: nil, animated: false)
                figure = made
                isPlaying = !reduceMotion
            }
            .onChange(of: intensities) { figure?.muscles.show(intensities, selected: nil) }
        }
    }
}

/// The jointed figure and its equipment for one exercise.
@MainActor
final class ExerciseFigure {
    struct Files: Sendable {
        let model: AnatomyModel
        let motions: ExerciseMotions
    }

    let muscles: MuscleScene
    let motion: ExerciseMotions.Motion
    private var gear: [SCNNode] = []
    /// Seconds into the movement.
    private var time: Double

    private static var loading: Task<Files?, Never>?
    /// Both files are read once, away from the main thread, and kept for the next exercise.
    static func load() async -> Files? {
        if let loading { return await loading.value }
        let task = Task.detached(priority: .userInitiated) { () -> Files? in
            guard let model = await MuscleScene.load(), let url = Bundle.main.url(forResource: "Motions", withExtension: "bin"),
                  let data = try? Data(contentsOf: url), let motions = try? ExerciseMotions(data: data) else { return nil }
            return Files(model: model, motions: motions)
        }
        loading = task
        return await task.value
    }

    init(model: AnatomyModel, motion: ExerciseMotions.Motion) {
        self.motion = motion
        muscles = MuscleScene(model: model, motion: motion)
        // Starts in the middle, so the still picture already shows what the exercise is about.
        time = 0.8
        for item in motion.gear {
            let geometry: SCNGeometry
            switch item.shape {
            case .cylinder:
                let cylinder = SCNCylinder(radius: CGFloat(item.radius), height: 1)
                cylinder.radialSegmentCount = item.radius > 0.1 ? 48 : 20
                geometry = cylinder
            case .box:
                geometry = SCNBox(width: CGFloat(item.size.x), height: CGFloat(item.size.y), length: CGFloat(item.size.z), chamferRadius: CGFloat(min(0.02, item.size.min() * 0.35)))
            }
            geometry.materials = [Self.material(item.look)]
            let node = SCNNode(geometry: geometry)
            if item.shape == .box { node.simdOrientation = simd_quatf(angle: item.tilt * .pi / 180, axis: SIMD3(1, 0, 0)) }
            muscles.body.addChildNode(node)
            gear.append(node)
        }
        apply()
    }

    func advance(by seconds: Double) {
        time += seconds
        apply()
    }

    private func apply() {
        let progress = motion.isHold ? (1 - cos(time * .pi / 2)) / 2 : ExerciseMotions.progress(at: time)
        let pose = motion.pose(at: progress)
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        for (bone, (rotation, position)) in zip(muscles.bones, zip(pose.rotations, pose.positions)) {
            bone.simdOrientation = simd_quatf(vector: rotation)
            bone.simdPosition = position
        }
        for (node, points) in zip(gear, pose.gear) {
            guard points.count == 2 else {
                node.simdPosition = points[0]
                continue
            }
            let along = points[1] - points[0], length = simd_length(along)
            guard length > 0.0001 else { continue }
            node.simdPosition = (points[0] + points[1]) / 2
            // A cylinder stands along y. Straight down has no unique shortest turn, so it uses the opposite direction.
            let direction = along / length
            node.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: direction.y < -0.999 ? -direction : direction)
            node.simdScale = SIMD3(1, length, 1)
        }
        SCNTransaction.commit()
    }

    private static func material(_ look: ExerciseMotions.Look) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .blinn
        switch look {
        case .steel: material.diffuse.contents = UIColor(white: 0.62, alpha: 1)
        case .dark: material.diffuse.contents = UIColor(white: 0.30, alpha: 1)
        case .pad: material.diffuse.contents = UIColor(white: 0.40, alpha: 1)
        }
        material.specular.contents = UIColor(white: look == .steel ? 0.7 : 0.12, alpha: 1)
        material.shininess = look == .steel ? 0.6 : 0.2
        return material
    }
}

private struct ExerciseFigureView: UIViewRepresentable {
    let figure: ExerciseFigure
    let isPlaying: Bool

    func makeUIView(context: Context) -> ExerciseFigureUIView { ExerciseFigureUIView(figure: figure) }
    func updateUIView(_ view: ExerciseFigureUIView, context: Context) { view.isMoving = isPlaying }
}

/// Moves the figure on every frame, and only while it is on screen.
private final class ExerciseFigureUIView: SCNView, UIGestureRecognizerDelegate {
    private let figure: ExerciseFigure
    private var link: CADisplayLink?
    private weak var turn: UIPanGestureRecognizer?
    var isMoving = false { didSet { updateLink() } }

    init(figure: ExerciseFigure) {
        self.figure = figure
        super.init(frame: .zero, options: nil)
        scene = figure.muscles.scene
        pointOfView = figure.muscles.camera
        backgroundColor = .clear
        antialiasingMode = .multisampling4X
        let pan = UIPanGestureRecognizer(target: self, action: #selector(pan(_:)))
        pan.delegate = self
        addGestureRecognizer(pan)
        turn = pan
    }
    @available(*, unavailable) required init?(coder: NSCoder) { return nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }
        figure.muscles.fit(halfWidth: figure.motion.halfWidth, halfHeight: figure.motion.halfHeight, aspect: Float(bounds.width / bounds.height))
    }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateLink()
    }

    private func updateLink() {
        let runs = isMoving && window != nil
        guard runs != (link != nil) else { return }
        link?.invalidate()
        link = nil
        guard runs else { return }
        // The display link keeps its target alive, so it is stopped as soon as the view leaves the screen.
        let made = CADisplayLink(target: self, selector: #selector(tick(_:)))
        made.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        made.add(to: .main, forMode: .common)
        link = made
    }
    @objc private func tick(_ link: CADisplayLink) { figure.advance(by: min(0.1, link.targetTimestamp - link.timestamp)) }

    @objc private func pan(_ gesture: UIPanGestureRecognizer) {
        let move = gesture.translation(in: self)
        gesture.setTranslation(.zero, in: self)
        figure.muscles.drag(x: Float(move.x) * 0.01, y: 0)
    }
    /// Only sideways drags turn the figure; the page still scrolls up and down.
    /// UIKit asks this view about the drag of the page around it too, and that one must never be refused here.
    override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard let pan = turn, gesture === pan else { return super.gestureRecognizerShouldBegin(gesture) }
        let speed = pan.velocity(in: self)
        return abs(speed.x) > abs(speed.y)
    }
}
