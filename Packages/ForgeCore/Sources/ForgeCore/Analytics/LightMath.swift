import Foundation

/// The curve that Swift Charts draws with `.monotone`, so that a light can travel exactly along the line.
public struct MonotoneCurve: Sendable {
    private let xs, ys, slopes: [Double]

    /// Points with the same x count once, with the last y. Nil without at least two different x.
    public init?(_ points: [(x: Double, y: Double)]) {
        var xs: [Double] = [], ys: [Double] = []
        for point in points.sorted(by: { $0.x < $1.x }) {
            if xs.last == point.x { ys[ys.count - 1] = point.y } else { xs.append(point.x); ys.append(point.y) }
        }
        guard xs.count > 1 else { return nil }
        let n = xs.count
        var steps: [Double] = []
        for i in 0..<(n - 1) {
            let rise = ys[i + 1] - ys[i], run = xs[i + 1] - xs[i]
            steps.append(rise / run)
        }
        var slopes = [Double](repeating: 0, count: n)
        for i in 1..<max(n - 1, 1) where steps[i - 1] * steps[i] > 0 {
            let before = xs[i] - xs[i - 1], after = xs[i + 1] - xs[i]
            let mean = (steps[i - 1] * after + steps[i] * before) / (before + after)
            let limit = 2 * min(abs(steps[i - 1]), abs(steps[i]))
            slopes[i] = mean < 0 ? -min(limit, -mean) : min(limit, mean)
        }
        slopes[0] = n == 2 ? steps[0] : (3 * steps[0] - slopes[1]) / 2
        slopes[n - 1] = n == 2 ? steps[0] : (3 * steps[n - 2] - slopes[n - 2]) / 2
        (self.xs, self.ys, self.slopes) = (xs, ys, slopes)
    }

    public var range: ClosedRange<Double> { xs[0]...xs[xs.count - 1] }

    public func value(at x: Double) -> Double {
        let x = min(max(x, range.lowerBound), range.upperBound)
        let i = min((xs.firstIndex { $0 > x } ?? xs.count) - 1, xs.count - 2)
        let width = xs[i + 1] - xs[i], t = (x - xs[i]) / width, u = 1 - t
        let from = ys[i] * (1 + 2 * t) + slopes[i] * width * t
        let to = ys[i + 1] * (3 - 2 * t) - slopes[i + 1] * width * u
        return from * u * u + to * t * t
    }
}

/// Light around the rest countdown: every one of the last five seconds draws a part of the frame, zero closes it.
public enum RestLight {
    public static let seconds = 5
    /// How long the light goes on after zero.
    public static let afterglow = 1.4

    public static func isRunning(left: Double) -> Bool { left <= Double(seconds) && left > -afterglow }

    /// The drawn part of the frame, 0 to 1.
    public static func frame(left: Double) -> Double {
        guard left <= Double(seconds) else { return 0 }
        guard left > 0 else { return 1 }
        let second = left.rounded(.up)
        let part = 0.9 / Double(seconds)
        return (Double(seconds) - second + eased((second - left) / 0.45)) * part
    }

    /// 1 when a new second starts, falling to 0 within half a second.
    public static func beat(left: Double) -> Double {
        guard isRunning(left: left) else { return 0 }
        let since = left > 0 ? left.rounded(.up) - left : -left
        return max(0, 1 - eased(since / 0.5))
    }

    /// Starts fast and slows down.
    public static func eased(_ t: Double) -> Double { 1 - pow(1 - min(max(t, 0), 1), 3) }
}
