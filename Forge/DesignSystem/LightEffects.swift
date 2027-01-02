import SwiftUI
import ForgeCore

/// Short light effects for moments that matter: a set, a record, the end of a rest.
/// They only lie on top of a view, never take touches, and stay off when the user or "Reduce Motion" says so.
struct LightEffects: DynamicProperty {
    @Environment(AppSettings.self) private var settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @MainActor var isOn: Bool { settings.values.lightEffects && !reduceMotion }
    /// Sparks and particles too.
    @MainActor var isFull: Bool { isOn && !settings.values.gentleEffects }
    @MainActor var growsCards: Bool { settings.values.growsCards && !reduceMotion }
    /// A record or a goal. Smaller things never use this.
    @MainActor var celebrates: Bool { isOn && settings.values.celebrates }
    @MainActor var scansMuscles: Bool { isOn && settings.values.scansMuscles }
}

/// Runs its content once from 0 to 1 whenever `trigger` grows. Between runs it draws nothing.
struct OneShot<Content: View>: View {
    let trigger: Int
    let duration: Double
    var delay = 0.0
    @ViewBuilder let content: (Double) -> Content
    @State private var start: Date?

    var body: some View {
        ZStack {
            Color.clear
            if let start {
                TimelineView(.animation) { timeline in
                    let p = (timeline.date.timeIntervalSince(start) - delay) / duration
                    if p > 0, p < 1 { content(p) }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger) { old, new in
            guard new > old else { return }
            let now = Date.now
            start = now
            Task {
                try? await Task.sleep(for: .seconds(delay + duration + 0.1))
                if start == now { start = nil }
            }
        }
    }
}

/// The outline of a card, drawn clockwise from its top left corner.
struct CardOutline: Shape {
    var radius = Space.radius
    var inset = 0.0
    func path(in whole: CGRect) -> Path {
        let rect = whole.insetBy(dx: inset, dy: inset)
        let r = min(radius - inset, rect.width / 2, rect.height / 2)
        let corners = [CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY),
                       CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.minY)]
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
        for (i, corner) in corners.enumerated() { path.addArc(tangent1End: corner, tangent2End: corners[(i + 1) % 4], radius: r) }
        path.closeSubpath()
        return path
    }
}

/// A part of a card's outline made of light. `flare` from 0 to 1 makes it thicker.
struct LightOutline: View {
    let end: Double
    var flare = 0.0
    var body: some View {
        CardOutline().trim(from: 0, to: end)
            .stroke(Color.forgeAccent, style: StrokeStyle(lineWidth: 2 + 2.5 * flare, lineCap: .round))
            .shadow(color: Color.forgeAccent.opacity(0.8), radius: 4 + 6 * flare)
    }
}

/// Which part of a card's frame lights up next. A part that ends at 1 closes the frame and flares.
struct FramePulse: Equatable {
    private(set) var count = 0
    private(set) var from = 0.0
    private(set) var to = 0.0
    mutating func draw(from: Double, to: Double) {
        (self.from, self.to) = (from, to)
        count += 1
    }
}

struct LightFrame: View {
    let pulse: FramePulse
    var delay = 0.0
    var body: some View {
        OneShot(trigger: pulse.count, duration: 1.2, delay: delay) { p in
            let t = p * 1.2
            let closes = pulse.to >= 0.999
            LightOutline(end: pulse.from + (pulse.to - pulse.from) * RestLight.eased(t / 0.45), flare: closes ? bump((t - 0.36) / 0.6, peak: 0.25) : 0)
                .opacity(min(1, t / 0.1) * min(1, (1.2 - t) / 0.4))
        }
    }
}

/// Rises to 1 at `peak` and falls back to 0.
private func bump(_ t: Double, peak: Double) -> Double {
    guard t > 0, t < 1 else { return 0 }
    return t < peak ? t / peak : 1 - (t - peak) / (1 - peak)
}

/// Light passing over a row. Lies behind or on top of it, clipped to `radius`.
struct LightSweep: View {
    let trigger: Int
    var delay = 0.0
    var isReversed = false
    var strength = 0.6
    var radius = Space.smallRadius
    var body: some View {
        OneShot(trigger: trigger, duration: 0.55, delay: delay) { SweepBand(progress: isReversed ? 1 - $0 : $0, strength: strength) }
            .clipShape(.rect(cornerRadius: radius))
    }
}

struct SweepBand: View {
    let progress: Double
    var strength = 0.6
    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width * 0.7
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .forgeAccent.opacity(0.7), location: 0.42), .init(color: .white.opacity(0.9), location: 0.5),
                                   .init(color: .forgeAccent.opacity(0.7), location: 0.58), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing)
                .frame(width: width)
                .offset(x: -width + (geo.size.width + width) * progress)
        }
        .opacity(strength)
    }
}

/// Sparks around a point. Overlay it on a view: it draws outside of that view without changing the layout.
struct Sparks: View {
    enum Path { case outward, inward }
    let trigger: Int
    var count = 12
    var radius = 44.0
    var delay = 0.0
    var duration = 0.55
    var path = Path.outward
    /// A ring that grows out of the view.
    var hasRing = false
    private let effects = LightEffects()

    init(trigger: Int, count: Int = 12, radius: Double = 44, delay: Double = 0, duration: Double = 0.55, path: Path = .outward, hasRing: Bool = false) {
        (self.trigger, self.count, self.radius, self.delay, self.duration, self.path, self.hasRing) = (trigger, count, radius, delay, duration, path, hasRing)
    }

    var body: some View {
        let count = effects.isFull ? count : 0
        OneShot(trigger: trigger, duration: duration, delay: delay) { p in
            Canvas { context, size in
                let middle = CGPoint(x: size.width / 2, y: size.height / 2)
                if hasRing {
                    let side = 44 * (1 + 0.8 * RestLight.eased(p))
                    let ring = CGRect(x: middle.x - side / 2, y: middle.y - side / 2, width: side, height: side)
                    context.stroke(SwiftUI.Path(roundedRect: ring, cornerRadius: side / 4), with: .color(.forgeAccent.opacity(1 - p)), lineWidth: 2)
                }
                for i in 0..<count {
                    let angle = path == .outward ? Double(i) / Double(count) * 2 * .pi + Double(i % 3) * 0.17 : Double(i) * 2.4 + p
                    let t: Double, distance: Double, alpha: Double
                    switch path {
                    case .outward:
                        t = min(1, p * (1 + Double(i % 4) * 0.12))
                        distance = radius * (0.35 + (0.4 + Double(i * 7 % 5) / 8) * RestLight.eased(t))
                        alpha = t < 0.5 ? 1 : 2 - 2 * t
                    case .inward:
                        // One after another, so that the light seems to stream in.
                        t = min(max((p - Double(i) / Double(count) * 0.5) * 2, 0), 1)
                        distance = radius * (1 - t * t)
                        alpha = t > 0 && t < 1 ? min(1, t * 2) : 0
                    }
                    var spark = context
                    spark.translateBy(x: middle.x + cos(angle) * distance, y: middle.y + sin(angle) * distance)
                    spark.rotate(by: .radians(angle))
                    let length = path == .outward ? 11 - 8 * t : 4 + 5 * t
                    spark.fill(SwiftUI.Path(roundedRect: CGRect(x: -length / 2, y: -1.8, width: length, height: 3.6), cornerRadius: 1.8), with: .color(.forgeAccent.opacity(max(0, alpha))))
                }
            }
        }
        .frame(width: radius * 2.6, height: radius * 2.6)
    }
}

/// Glowing dots rising from points given as fractions of the view.
struct Embers: View {
    let progress: Double
    let points: [UnitPoint]
    var perPoint = 7
    var rise = 60.0
    var color = Color.forgeAccent
    private let effects = LightEffects()

    init(progress: Double, points: [UnitPoint], perPoint: Int = 7, rise: Double = 60, color: Color = .forgeAccent) {
        (self.progress, self.points, self.perPoint, self.rise, self.color) = (progress, points, perPoint, rise, color)
    }

    var body: some View {
        if effects.isFull { dots }
    }
    private var dots: some View {
        Canvas { context, size in
            context.addFilter(.shadow(color: color, radius: 3))
            for (n, point) in points.enumerated() {
                for i in 0..<perPoint {
                    let a = Double((i * 37 + n * 53) % 100) / 100, b = Double((i * 61 + n * 29) % 100) / 100
                    let t = (progress - b * 0.25) / 0.75
                    guard t > 0, t < 1 else { continue }
                    let x = point.x * size.width + (a - 0.5) * size.width * 0.16 + (b - 0.5) * 34 * t
                    let y = rise + point.y * (size.height - rise) + (b - 0.5) * 16 - rise * (0.6 + a * 0.7) * RestLight.eased(t)
                    let side = 4 * (1 - 0.7 * t)
                    context.fill(Path(ellipseIn: CGRect(x: x - side / 2, y: y - side / 2, width: side, height: side)), with: .color(color.opacity(min(1, t * 6) * (1 - t))))
                }
            }
        }
        // Room for the dots above the view.
        .padding(.top, -rise)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct LightPop: ViewModifier {
    let trigger: Int
    let scale: Double
    let delay: Double
    let anchor: UnitPoint
    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 1.0, trigger: trigger) { [anchor] content, value in
            content.scaleEffect(value, anchor: anchor)
        } keyframes: { _ in
            LinearKeyframe(1, duration: max(delay, 0.001))
            CubicKeyframe(scale, duration: 0.14)
            SpringKeyframe(1, duration: 0.42, spring: .bouncy)
        }
    }
}

extension View {
    /// Swells for a moment whenever `trigger` changes.
    func lightPop(_ trigger: Int, scale: Double = 1.2, delay: Double = 0, anchor: UnitPoint = .center) -> some View {
        modifier(LightPop(trigger: trigger, scale: scale, delay: delay, anchor: anchor))
    }
}

/// Refreshes twice a second, and on every frame while the light around the countdown runs.
struct RestSchedule: TimelineSchedule {
    let endsAt: Date
    let isLit: Bool
    func entries(from start: Date, mode: TimelineScheduleMode) -> AnyIterator<Date> {
        let opens = endsAt.addingTimeInterval(-Double(RestLight.seconds)), closes = endsAt.addingTimeInterval(RestLight.afterglow)
        var next = start
        return AnyIterator {
            let now = next
            if isLit, now >= opens, now < closes {
                next = now.addingTimeInterval(1.0 / 60)
            } else {
                next = now.addingTimeInterval(0.5)
                if isLit, now < opens, next > opens { next = opens }
            }
            return now
        }
    }
}
