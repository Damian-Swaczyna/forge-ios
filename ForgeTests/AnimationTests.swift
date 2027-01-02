import SceneKit
import XCTest
import ForgeCore
@testable import Forge

/// Draws every exercise the way the app does and keeps the pictures for a look by eye.
@MainActor
final class AnimationTests: XCTestCase {
    /// Every exercise at the start, in the middle and at the end, with a weight where one belongs. Also how long it takes to open one.
    func testEveryExerciseIsDrawn() async throws {
        let clock = ContinuousClock(), began = clock.now
        let loaded = await ExerciseFigure.load()
        let files = try XCTUnwrap(loaded), read = clock.now - began
        let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
        let all = ExerciseCatalog.all.filter { ExerciseCatalog.hasMotion($0.id) }, side: CGFloat = 300, perSheet = 20
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        var opening: [Duration] = []
        for (number, first) in stride(from: 0, to: all.count, by: perSheet).enumerated() {
            let group = Array(all[first..<min(all.count, first + perSheet)]), rows = (group.count + 1) / 2
            var pictures: [[UIImage]] = []
            for exercise in group {
                let start = clock.now
                let motion = try XCTUnwrap(files.motions[exercise.id], exercise.id)
                let figure = ExerciseFigure(files: files, motion: motion)
                figure.muscles.show(MuscleHighlighter().byRole(exercise.muscles), selected: nil, animated: false)
                figure.muscles.fit(halfWidth: motion.halfWidth, halfHeight: motion.halfHeight, aspect: 1)
                figure.show(ShownLoad(weightKg: exercise.equipment == .dumbbell ? 16 : exercise.kind == .weighted || exercise.kind == .assisted ? 60 : 0, reps: 10, source: .last))
                opening.append(clock.now - start)
                renderer.scene = figure.muscles.scene
                renderer.pointOfView = figure.muscles.camera
                if opening.count <= 4 {
                    for n in 0..<2 {
                        let first = clock.now
                        _ = renderer.snapshot(atTime: 0, with: CGSize(width: side, height: side), antialiasingMode: .multisampling4X)
                        print("3D TIMES picture \(n) of \(exercise.id) \(clock.now - first)")
                    }
                }
                pictures.append([0, 0.5, 1].map { place in
                    figure.show(place)
                    return renderer.snapshot(atTime: 0, with: CGSize(width: side, height: side), antialiasingMode: .multisampling4X)
                })
            }
            let sheet = UIGraphicsImageRenderer(size: CGSize(width: side * 6, height: side * CGFloat(rows)), format: format).image { context in
                UIColor(white: 0.1, alpha: 1).setFill()
                context.fill(CGRect(x: 0, y: 0, width: 4000, height: 9000))
                for (n, images) in pictures.enumerated() {
                    for (k, image) in images.enumerated() { image.draw(in: CGRect(x: CGFloat(n % 2 * 3 + k) * side, y: CGFloat(n / 2) * side, width: side, height: side)) }
                    (group[n].id as NSString).draw(at: CGPoint(x: CGFloat(n % 2 * 3) * side + 6, y: CGFloat(n / 2) * side + 4), withAttributes: [.font: UIFont.systemFont(ofSize: 13), .foregroundColor: UIColor.white])
                }
            }
            let attachment = XCTAttachment(image: sheet)
            attachment.name = "7\(number)-exercises"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        print("3D TIMES read \(read) opening mean \(opening.reduce(.zero, +) / opening.count) worst \(opening.max() ?? .zero)")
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
