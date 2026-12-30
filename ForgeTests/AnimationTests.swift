import SceneKit
import XCTest
import ForgeCore
@testable import Forge

/// Draws every exercise the way the app does and keeps the pictures for a look by eye.
@MainActor
final class AnimationTests: XCTestCase {
    func testEveryExerciseIsDrawn() async throws {
        let loaded = await ExerciseFigure.load()
        let files = try XCTUnwrap(loaded)
        let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
        let size = CGSize(width: 230, height: 260), columns = 8
        let all = ExerciseCatalog.all.filter { ExerciseCatalog.hasMotion($0.id) }
        let rows = (all.count + columns - 1) / columns
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        var pictures: [[UIImage]] = [[], []]
        for exercise in all {
            let motion = try XCTUnwrap(files.motions[exercise.id], exercise.id)
            let figure = ExerciseFigure(model: files.model, motion: motion)
            figure.muscles.show(MuscleHighlighter().byRole(exercise.muscles), selected: nil, animated: false)
            figure.muscles.fit(halfWidth: motion.halfWidth, halfHeight: motion.halfHeight, aspect: Float(size.width / size.height))
            renderer.scene = figure.muscles.scene
            renderer.pointOfView = figure.muscles.camera
            figure.advance(by: -0.8)
            pictures[0].append(renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X))
            figure.advance(by: motion.isHold ? 2 : 1.7)
            pictures[1].append(renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X))
        }
        for (n, images) in pictures.enumerated() {
            let sheet = UIGraphicsImageRenderer(size: CGSize(width: size.width * CGFloat(columns), height: size.height * CGFloat(rows)), format: format).image { context in
                UIColor(white: 0.1, alpha: 1).setFill()
                context.fill(CGRect(x: 0, y: 0, width: 4000, height: 4000))
                for (i, image) in images.enumerated() { image.draw(in: CGRect(origin: CGPoint(x: CGFloat(i % columns) * size.width, y: CGFloat(i / columns) * size.height), size: size)) }
            }
            let attachment = XCTAttachment(image: sheet)
            attachment.name = "7\(n)-exercises"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }
}
