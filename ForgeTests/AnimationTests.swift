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
            let figure = ExerciseFigure(files: files, motion: motion)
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

    /// The machine from close by: five places of the movement, other weights, other sides and the grip.
    func testMachineIsDrawnUpClose() async throws {
        let loaded = await ExerciseFigure.load()
        let files = try XCTUnwrap(loaded), motion = try XCTUnwrap(files.motions["machine-chest-press"])
        let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil), size = CGSize(width: 780, height: 780)
        let figure = ExerciseFigure(files: files, motion: motion)
        let exercise = try XCTUnwrap(ExerciseCatalog.all.first { $0.id == "machine-chest-press" })
        figure.muscles.show(MuscleHighlighter().byRole(exercise.muscles), selected: nil, animated: false)
        figure.muscles.fit(halfWidth: motion.halfWidth, halfHeight: motion.halfHeight, aspect: 1)
        renderer.scene = figure.muscles.scene
        renderer.pointOfView = figure.muscles.camera
        func picture(_ name: String) {
            let attachment = XCTAttachment(image: renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X))
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        figure.show(ShownLoad(weightKg: 50, reps: 12, source: .last))
        for step in 0...4 {
            figure.show(Double(step) / 4)
            picture("80-press-\(step * 25)")
        }
        for kg in [20.0, 52.5, 90] {
            figure.show(ShownLoad(weightKg: kg, reps: 10, source: .last))
            picture("81-press-\(Int(kg))kg")
        }
        figure.show(nil as ShownLoad?)
        figure.show(0)
        picture("82-press-empty")
        figure.show(ShownLoad(weightKg: 50, reps: 12, source: .last))
        figure.muscles.drag(x: 1.6, y: 0)
        picture("83-press-side")
        figure.muscles.drag(x: 2.2, y: 0)
        picture("84-press-back")
        figure.muscles.drag(x: -3.4, y: 0)
        figure.muscles.zoom(by: 3, towards: 0.42)
        picture("85-press-grip")
    }
}
