import SceneKit
import SwiftUI
import ForgeCore

/// The exercise on a dark stage: how it moves, and which muscles do the work. Exercises without a recorded movement show the muscles only.
struct ExerciseAnimation: View {
    let slug: String
    let intensities: [MuscleGroup: Double]
    /// The set that the machine shows. Nil outside of a workout and without a history.
    var load: ShownLoad?
    var kind = ExerciseKind.weighted
    var height: CGFloat = 340
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppSettings.self) private var settings
    @State private var figure: ExerciseFigure?
    @State private var phase = MovementPhase()
    @State private var isPlaying = false
    @State private var failed = false
    @State private var page = Page.motion

    private enum Page: Hashable { case motion, muscles }

    /// Most built-in exercises have a movement; ones the user made don't.
    static func isAvailable(_ slug: String) -> Bool { ExerciseCatalog.hasMotion(slug) }

    var body: some View {
        if Self.isAvailable(slug), !failed {
            VStack(spacing: 0) {
                PageTabs(pages: [(Page.motion, "Ruch"), (.muscles, "Mięśnie")], selection: $page).padding(.horizontal, Space.l).padding(.top, Space.xs)
                ZStack {
                    if page == .motion { motion.transition(.opacity) } else { muscles.transition(.opacity.combined(with: .scale(scale: 0.97))) }
                }
                .frame(height: height + 64)
            }
            .background(StageBackground())
            .clipShape(.rect(cornerRadius: Space.radius))
            .environment(\.colorScheme, .dark)
            .task(id: slug) {
                guard figure == nil else { return }
                guard let files = await ExerciseFigure.load(), let motion = files.motions[slug] else {
                    failed = true
                    return
                }
                let made = ExerciseFigure(files: files, motion: motion)
                made.show(load, gear: gear)
                made.muscles.show(intensities, selected: nil, animated: false)
                phase.value = made.progress
                made.onMove = { [phase] in phase.move(to: $0, state: $1) }
                figure = made
                isPlaying = !reduceMotion && settings.values.playsExercises
            }
            .onChange(of: load) { figure?.show(load, gear: gear) }
            .onChange(of: gear) { figure?.show(load, gear: gear) }
            .onChange(of: intensities) { figure?.muscles.show(intensities, selected: nil) }
        } else {
            MuscleStage(intensities: intensities, height: 300)
        }
    }

    private var gear: LoadGear { LoadGear(barKg: settings.barKg(for: slug), platesKg: settings.platesKg) }

    @ViewBuilder private var motion: some View {
        if let figure {
            VStack(spacing: 0) {
                ExerciseFigureView(figure: figure, isPlaying: isPlaying)
                    .accessibilityElement()
                    .accessibilityLabel("Animacja ćwiczenia")
                    .accessibilityHint("Przeciągnij w bok, aby obrócić. Rozsuń palce, aby przybliżyć.")
                    .accessibilityIdentifier("exerciseAnimation")
                    .overlay(alignment: .top) { StageReadout(load: load, kind: kind, phase: phase).allowsHitTesting(false) }
                HStack(spacing: Space.m) {
                    Button(isPlaying ? "Zatrzymaj animację" : "Odtwórz animację", systemImage: isPlaying ? "pause.fill" : "play.fill") { isPlaying.toggle() }
                        .labelStyle(.iconOnly)
                        .contentTransition(.symbolEffect(.replace))
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(.white.opacity(0.12), in: .circle)
                        .contentShape(Circle())
                        .buttonStyle(.forgeTile)
                        .accessibilityIdentifier("animationPlayPause")
                    if figure.motion.isHold {
                        Text("Pozycja do utrzymania").font(.forgeLabel).foregroundStyle(.white.opacity(0.65))
                        Spacer()
                    } else {
                        PhaseSlider(phase: phase, isPlaying: isPlaying) { value in
                            isPlaying = false
                            phase.value = value
                            figure.show(value)
                        }
                    }
                }
                .frame(height: 64)
                .padding(.horizontal, Space.l)
                if kind != .cardio {
                    Text(figure.motion.showsLoad ? "Obciążenie i podświetlenie są poglądowe" : "Podświetlenie mięśni jest poglądowe").font(.caption2).foregroundStyle(.white.opacity(0.5)).lineLimit(1).minimumScaleFactor(0.7)
                        .frame(height: 20, alignment: .top).padding(.horizontal, Space.l)
                }
            }
        } else {
            ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var muscles: some View {
        HStack(spacing: Space.s) {
            ForEach(BodySide.allCases) { side in
                VStack(spacing: Space.s) {
                    MuscleFigure(side: side, intensities: intensities)
                    Text(side.title).font(.forgeLabel).foregroundStyle(.white.opacity(0.65))
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(Space.l)
    }
}

/// Where the movement is now. Apart from the view, so that only the slider is drawn again on every frame.
@MainActor @Observable
private final class MovementPhase {
    var value = 0.0
    /// Nil while the user moves the figure.
    private(set) var state: ExerciseMotions.Phase?
    /// The scale has 40 lines, so smaller steps would be drawn for nothing.
    func move(to new: Double, state: ExerciseMotions.Phase?) {
        if abs(new - value) >= 0.02 || new != value && (new == 0 || new == 1) { value = new }
        if state != self.state { self.state = state }
    }
}

/// The set that the machine is loaded with, and what happens to the weight right now.
private struct StageReadout: View {
    let load: ShownLoad?
    let kind: ExerciseKind
    let phase: MovementPhase
    @Environment(AppSettings.self) private var settings

    var body: some View {
        HStack(alignment: .top) {
            if let load {
                VStack(alignment: .leading, spacing: 1) {
                    Text(settings.describe(SetRecord(weightKg: load.weightKg, reps: load.reps), kind: kind)).font(.forgeNumber).monospacedDigit().contentTransition(.numericText())
                    Text(source(load.source)).font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.65))
                }
                // Beside the head, also with long numbers.
                .frame(maxWidth: 140, alignment: .leading)
                .animation(.snappy, value: load)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("shownLoad")
            }
            Spacer(minLength: Space.s)
            if kind.hasPhases, let name { Text(name).font(.caption.weight(.semibold)).foregroundStyle(phase.state == .lifting ? Color.stageAccent : .white.opacity(0.65)).accessibilityHidden(true) }
        }
        .foregroundStyle(.white)
        .lineLimit(1).minimumScaleFactor(0.6)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, Space.l).padding(.top, Space.s)
    }
    private var name: String? {
        switch phase.state {
        case .lifting: "Podnoszenie"
        case .holding: "Zatrzymanie"
        case .lowering: "Opuszczanie"
        case .resting, nil: nil
        }
    }
    private func source(_ source: ShownLoad.Source) -> String {
        switch source {
        case .workout(let number?, let count): "Seria \(number) z \(count)"
        case .workout(nil, _): "Rozgrzewka"
        case .last: "Ostatni trening"
        }
    }
}

private extension ExerciseKind {
    /// Something is lifted and lowered. Held positions and cardio have no such phases.
    var hasPhases: Bool { self != .timed && self != .cardio }
}

/// Shows the phase of the movement on a scale. Dragging stops the figure at the chosen place.
private struct PhaseSlider: View {
    let phase: MovementPhase
    let isPlaying: Bool
    let onChange: (Double) -> Void

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                TickScale(value: phase.value, count: 40)
                    .overlay(alignment: .leading) { Capsule().fill(.white).frame(width: 3, height: 26).offset(x: phase.value * (geo.size.width - 3)) }
                    .frame(height: 16).frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    // A little sideways first, so that the page still scrolls.
                    .gesture(DragGesture(minimumDistance: 4).onChanged { onChange(min(1, max(0, $0.location.x / max(1, geo.size.width)))) })
                    .simultaneousGesture(SpatialTapGesture().onEnded { onChange(min(1, max(0, $0.location.x / max(1, geo.size.width)))) })
            }
            .frame(height: 34)
            HStack {
                Text("Początek")
                Spacer()
                Text("Koniec ruchu")
            }
            .font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.65)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement()
        .accessibilityLabel("Faza ruchu")
        .accessibilityValue(isPlaying ? "w ruchu" : "\(Int((phase.value * 100).rounded())) procent")
        .accessibilityAdjustableAction { direction in onChange(min(1, max(0, phase.value + (direction == .increment ? 0.1 : -0.1)))) }
        .accessibilityIdentifier("movementPhase")
    }
}

/// The jointed figure and its equipment for one exercise.
@MainActor
final class ExerciseFigure {
    struct Files: Sendable {
        let model: AnatomyModel
        let motions: ExerciseMotions
        let machines: EquipmentModels
    }

    let muscles: MuscleScene
    let motion: ExerciseMotions.Motion
    private var gear: [SCNNode] = []
    private let machine: EquipmentRig?
    /// Seconds into the movement.
    private var time: Double
    /// Set while the user holds the movement at one place.
    private var held: Double?
    /// Tells where the movement is, 0 to 1.
    var onMove: ((Double, ExerciseMotions.Phase?) -> Void)?
    private(set) var progress = 0.0

    private static var loading: Task<Files?, Never>?
    /// The files are read once, away from the main thread, and kept for the next exercise.
    static func load() async -> Files? {
        if let loading { return await loading.value }
        let task = Task.detached(priority: .userInitiated) { () -> Files? in
            guard let model = await MuscleScene.load(), let url = Bundle.main.url(forResource: "Motions", withExtension: "bin"),
                  let data = try? Data(contentsOf: url, options: .mappedIfSafe), let motions = try? ExerciseMotions(data: data),
                  let machinesURL = Bundle.main.url(forResource: "Equipment", withExtension: "bin"), let machinesData = try? Data(contentsOf: machinesURL, options: .mappedIfSafe),
                  let machines = try? EquipmentModels(data: machinesData) else { return nil }
            return Files(model: model, motions: motions, machines: machines)
        }
        loading = task
        return await task.value
    }

    init(files: Files, motion: ExerciseMotions.Motion) {
        self.motion = motion
        muscles = MuscleScene(model: files.model, motion: motion)
        machine = EquipmentRig(motion: motion, models: files.machines)
        // Starts in the middle, so the still picture already shows what the exercise is about.
        time = 0.8
        if let machine { muscles.body.addChildNode(machine.node) }
        for item in motion.gear {
            let geometry: SCNGeometry
            switch item.shape {
            case .cylinder:
                let cylinder = SCNCylinder(radius: CGFloat(item.radius), height: 1)
                cylinder.radialSegmentCount = item.radius > 0.1 ? 48 : item.look == .cable ? 8 : 20
                geometry = cylinder
            case .box:
                geometry = SCNBox(width: CGFloat(item.size.x), height: CGFloat(item.size.y), length: CGFloat(item.size.z), chamferRadius: CGFloat(min(0.02, item.size.min() * 0.35)))
            }
            geometry.materials = [StageLook.gear(item.look)]
            let node = SCNNode(geometry: geometry)
            if item.shape == .box { node.simdOrientation = simd_quatf(angle: item.tilt * .pi / 180, axis: SIMD3(1, 0, 0)) }
            muscles.body.addChildNode(node)
            gear.append(node)
        }
        apply()
    }

    func advance(by seconds: Double) {
        // Goes on from the place where the user left it.
        if let held {
            time = Self.time(at: held)
            self.held = nil
        }
        time += seconds
        apply()
    }
    func show(_ progress: Double) {
        held = progress
        apply()
    }
    /// Loads the equipment with the weight of a set.
    func show(_ load: ShownLoad?, gear: LoadGear = LoadGear()) {
        machine?.show(load?.weightKg, gear: gear)
        apply()
    }
    /// The moment of the first half of a repetition that looks like this.
    private static func time(at progress: Double) -> Double {
        var low = 0.0, high = 1.6
        for _ in 0..<24 {
            let middle = (low + high) / 2
            if ExerciseMotions.progress(at: middle) < progress { low = middle } else { high = middle }
        }
        return low
    }

    private func apply() {
        progress = held ?? (motion.isHold ? (1 - cos(time * .pi / 2)) / 2 : ExerciseMotions.progress(at: time))
        // A movement that starts at the top begins with the second half: the weight goes down first.
        let clock = time + (motion.startsHigh ? 2 : 0)
        let state = held == nil && !motion.isHold ? ExerciseMotions.phase(at: clock) : nil
        onMove?(progress, state)
        let pose = motion.pose(at: progress)
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        machine?.apply(pose)
        if !motion.isHold { muscles.show(effort: Float(held.map { 0.35 + 0.65 * (motion.startsHigh ? 1 - $0 : $0) } ?? ExerciseMotions.effort(at: clock))) }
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
        addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pinch(_:))))
        let double = UITapGestureRecognizer(target: self, action: #selector(doubleTap(_:)))
        double.numberOfTapsRequired = 2
        addGestureRecognizer(double)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { return nil }

    private var fitted = CGSize.zero
    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0, bounds.size != fitted else { return }
        fitted = bounds.size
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
    @objc private func pinch(_ gesture: UIPinchGestureRecognizer) {
        guard bounds.height > 0 else { return }
        figure.muscles.zoom(by: Double(gesture.scale), towards: Float(1 - 2 * gesture.location(in: self).y / bounds.height))
        gesture.scale = 1
    }
    /// Closer to the tapped place, or back to the whole figure.
    @objc private func doubleTap(_ gesture: UITapGestureRecognizer) {
        guard bounds.height > 0 else { return }
        SCNTransaction.begin()
        SCNTransaction.animationDuration = UIAccessibility.isReduceMotionEnabled ? 0 : 0.35
        if figure.muscles.isZoomed { figure.muscles.resetZoom() } else { figure.muscles.zoom(by: 2, towards: Float(1 - 2 * gesture.location(in: self).y / bounds.height)) }
        SCNTransaction.commit()
    }
    /// Only sideways drags turn the figure; the page still scrolls up and down.
    /// UIKit asks this view about the drag of the page around it too, and that one must never be refused here.
    override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard let pan = turn, gesture === pan else { return super.gestureRecognizerShouldBegin(gesture) }
        let speed = pan.velocity(in: self)
        return abs(speed.x) > abs(speed.y)
    }
}
