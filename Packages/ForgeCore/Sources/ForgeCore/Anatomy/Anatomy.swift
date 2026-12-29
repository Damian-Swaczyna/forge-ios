import Foundation

/// Where one muscle's image layer sits inside the figure, as fractions of its size.
public struct AnatomyLayer: Hashable, Sendable, Identifiable {
    public let side: BodySide
    public let muscle: MuscleGroup
    public let x, y, width, height: Double
    public var id: String { imageName }
    public var imageName: String { "muscle_\(side.rawValue)_\(muscle.rawValue)" }
}

public enum Anatomy {
    /// Width divided by height of the figure images.
    public static var aspectRatio: Double { AnatomyData.aspectRatio }
    public static func figureName(_ side: BodySide) -> String { "figure_\(side.rawValue)" }

    public static let frontLayers = AnatomyData.layers.filter { $0.side == .front }
    public static let backLayers = AnatomyData.layers.filter { $0.side == .back }
    public static func layers(_ side: BodySide) -> [AnatomyLayer] { side == .front ? frontLayers : backLayers }

    static let frontHits = HitMap(rle: AnatomyData.frontHit, width: AnatomyData.frontHitWidth, height: AnatomyData.hitHeight)
    static let backHits = HitMap(rle: AnatomyData.backHit, width: AnatomyData.backHitWidth, height: AnatomyData.hitHeight)

    /// The muscle at a point given as fractions of the figure. Taps that miss a thin muscle by
    /// up to `tolerance` (a fraction of the figure's height) snap to the closest one.
    public static func muscle(atX x: Double, y: Double, side: BodySide, tolerance: Double = 0.012) -> MuscleGroup? {
        (side == .front ? frontHits : backHits).muscle(x: x, y: y, tolerance: tolerance)
    }
}

struct HitMap: Sendable {
    let cells: [Int8]
    let width: Int
    let height: Int

    init(rle: String, width: Int, height: Int) {
        var cells: [Int8] = []
        cells.reserveCapacity(width * height)
        for run in rle.split(separator: " ") {
            let parts = run.split(separator: ":")
            guard parts.count == 2, let value = Int8(parts[0]), let count = Int(parts[1]) else { continue }
            cells.append(contentsOf: repeatElement(value, count: count))
        }
        self.cells = cells
        self.width = width
        self.height = height
    }

    func muscle(x: Double, y: Double, tolerance: Double) -> MuscleGroup? {
        guard (0..<1).contains(x), (0..<1).contains(y), cells.count == width * height else { return nil }
        let cx = Int(x * Double(width)), cy = Int(y * Double(height))
        let radius = Int((tolerance * Double(height)).rounded())
        var best: (distance: Int, value: Int8)?
        for dy in -radius...radius {
            for dx in -radius...radius {
                let px = cx + dx, py = cy + dy, distance = dx * dx + dy * dy
                guard distance <= radius * radius, px >= 0, py >= 0, px < width, py < height else { continue }
                let value = cells[py * width + px]
                if value > 0, distance < (best?.distance ?? .max) { best = (distance, value) }
            }
        }
        return best.map { AnatomyData.groups[Int($0.value) - 1] }
    }
}
