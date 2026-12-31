import SwiftUI
import UIKit
import ForgeCore

/// The heart that fills up with cardio. Rendered from the same anatomy as the muscle figure (BodyParts3D), by tools/anatomy/heart.py:
/// a grey and a lime picture for each of six steps of a beat.
struct HeartFigure: View {
    /// 0 is grey, 1 is full.
    let level: Double
    private let effects = LightEffects()
    @State private var shown: Double?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let isOn = effects.isOn
        TimelineView(HeartBeat.Schedule(isOn: isOn)) { timeline in
            let step = isOn ? HeartBeat.step(at: timeline.date) : 0
            ZStack {
                picture("grey", step)
                picture("lime", step).mask { HeartFill(level: shown ?? (isOn ? 0 : level)).blur(radius: 1.5) }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        // The heart is lit for a dark stage in both themes, like the figure.
        .background { if scheme == .light { StageBackground() } }
        .onAppear { withAnimation(isOn ? .easeOut(duration: 1.6) : nil) { shown = level } }
        .onChange(of: level) { withAnimation(isOn ? .easeInOut(duration: 1.2) : nil) { shown = level } }
        .accessibilityElement()
        .accessibilityLabel("Serce wypełnione w \(Int(level * 100)) procentach")
        .accessibilityIdentifier("heart")
    }

    @ViewBuilder private func picture(_ name: String, _ step: Int) -> some View {
        if let image = HeartPictures.shared.image(name, step) { Image(uiImage: image).resizable() }
    }
}

/// Decoded once and kept while the heart is on a screen. The system empties it when memory runs low.
@MainActor
final class HeartPictures {
    static let shared = HeartPictures()
    private let cache = NSCache<NSString, UIImage>()
    func image(_ name: String, _ step: Int) -> UIImage? {
        let file = "heart-\(name)-\(step)"
        if let known = cache.object(forKey: file as NSString) { return known }
        guard let url = Bundle.main.url(forResource: file, withExtension: "webp"), let image = UIImage(contentsOfFile: url.path) else { return nil }
        let ready = image.preparingForDisplay() ?? image
        cache.setObject(ready, forKey: file as NSString)
        return ready
    }
}

/// The lime part, from the tip of the heart up to its level, with a slightly wavy edge.
struct HeartFill: Shape {
    var level: Double
    var animatableData: Double {
        get { level }
        set { level = newValue }
    }
    /// Where the muscle ends and begins in the picture, as parts of its height.
    static let bottom = 0.90, top = 0.225

    func path(in rect: CGRect) -> Path {
        guard level > 0.001 else { return Path() }
        // Full means everything, together with the glow around it.
        guard level < 0.999 else { return Path(rect.insetBy(dx: -4, dy: -4)) }
        let y = rect.minY + rect.height * (Self.bottom - (Self.bottom - Self.top) * level)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        for n in 0...48 {
            let part = Double(n) / 48
            let wave = 0.010 * sin(part * 22) + 0.006 * sin(part * 51 + 1)
            path.addLine(to: CGPoint(x: rect.minX + rect.width * part, y: y + rect.height * wave))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

enum HeartBeat {
    /// Calm, about 50 beats a minute.
    static let period = 1.2
    static let steps = 5
    /// How far the heart is drawn together, 0 to 5: a strong beat and a weak one after it.
    static func step(at date: Date) -> Int {
        let t = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period)
        let pull = exp(-pow((t - 0.20) / 0.085, 2)) + 0.35 * exp(-pow((t - 0.50) / 0.07, 2))
        return min(steps, max(0, Int((pull * Double(steps)).rounded())))
    }

    /// Redraws only while the heart moves, and not at all when the effects are off.
    struct Schedule: TimelineSchedule {
        let isOn: Bool
        func entries(from start: Date, mode: Mode) -> AnyIterator<Date> {
            guard isOn, mode == .normal else {
                var isDone = false
                return AnyIterator {
                    defer { isDone = true }
                    return isDone ? nil : start
                }
            }
            let frame = 1.0 / 30, moving = Int(0.7 / frame)
            var beat = (start.timeIntervalSinceReferenceDate / HeartBeat.period).rounded(.down), n = -1
            return AnyIterator {
                n += 1
                if n > moving { (beat, n) = (beat + 1, 0) }
                return Date(timeIntervalSinceReferenceDate: beat * HeartBeat.period + Double(n) * frame)
            }
        }
    }
}
