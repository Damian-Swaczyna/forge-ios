import SceneKit
import SwiftUI
import ForgeCore

/// Front and back of the figure as still pictures of the 3D model, in the light of the stage. Nothing is drawn again while they are seen.
/// Until they are ready, and where there is no graphics chip, the flat figure stands in their place.
struct FigurePortrait: View {
    let intensities: [MuscleGroup: Double]
    @Environment(\.displayScale) private var scale
    @State private var pictures: [UIImage] = []

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(BodySide.allCases.enumerated()), id: \.offset) { n, side in
                MuscleFigure(side: side, intensities: intensities)
                    .opacity(pictures.isEmpty ? 1 : 0)
                    .overlay {
                        if pictures.indices.contains(n) { Image(uiImage: pictures[n]).resizable().scaledToFit().scaleEffect(1.02).transition(.opacity) }
                    }
            }
        }
        .task(id: intensities) {
            // Lets the screen come in first.
            if pictures.isEmpty { try? await Task.sleep(for: .seconds(0.35)) }
            guard !Task.isCancelled else { return }
            let made = await FigureStudio.shared.pictures(intensities, scale: scale)
            guard !Task.isCancelled, !made.isEmpty else { return }
            withAnimation(Motion.muscles) { pictures = made }
        }
    }
}

/// Takes the pictures with one figure, one after another, and keeps the last ones.
@MainActor
final class FigureStudio {
    static let shared = FigureStudio()
    private var scene: MuscleScene?
    private var renderer: SCNRenderer?
    private let taken = NSCache<NSString, NSArray>()

    private init() { taken.countLimit = 24 }

    func pictures(_ intensities: [MuscleGroup: Double], scale: CGFloat) async -> [UIImage] {
        let key = intensities.filter { $0.value > 0.01 }.map { "\($0.key.rawValue):\(Int($0.value * 50))" }.sorted().joined(separator: ",") as NSString
        if let ready = taken.object(forKey: key) as? [UIImage] { return ready }
        if scene == nil {
            guard let device = MTLCreateSystemDefaultDevice(), let model = await MuscleScene.load() else { return [] }
            if scene == nil {
                let made = MuscleScene(model: model), camera = SCNRenderer(device: device, options: nil)
                made.scene.background.contents = UIColor.clear
                camera.scene = made.scene
                camera.pointOfView = made.camera
                (scene, renderer) = (made, camera)
            }
        }
        guard let scene, let renderer else { return [] }
        let height = 200 * scale, size = CGSize(width: height * Anatomy.aspectRatio, height: height)
        scene.show(intensities, selected: nil, animated: false)
        var made: [UIImage] = []
        for angle: Float in [0.38, .pi + 0.38] {
            scene.stand(at: angle)
            made.append(renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X))
            await Task.yield()
        }
        taken.setObject(made as NSArray, forKey: key)
        return made
    }
}
