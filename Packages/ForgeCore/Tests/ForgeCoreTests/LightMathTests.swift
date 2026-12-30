import Testing
@testable import ForgeCore

struct LightMathTests {
    @Test func curveMeetsItsPointsAndNeverOvershoots() throws {
        let points = [(x: 0.0, y: 31.5), (x: 1, y: 31.5), (x: 2, y: 35), (x: 4, y: 45.5), (x: 5, y: 42)]
        let curve = try #require(MonotoneCurve(points))
        for p in points { #expect(abs(curve.value(at: p.x) - p.y) < 1e-9) }
        #expect(abs(curve.value(at: 0.5) - 31.5) < 1e-9)
        var last = 0.0
        for i in 0...400 {
            let y = curve.value(at: Double(i) / 100)
            #expect(y >= last - 1e-9 && y <= 45.5 + 1e-9)
            last = y
        }
        #expect(curve.value(at: -9) == 31.5)
        #expect(curve.value(at: 99) == 42)
    }

    @Test func curveNeedsTwoMoments() {
        #expect(MonotoneCurve([]) == nil)
        #expect(MonotoneCurve([(x: 1, y: 2), (x: 1, y: 3)]) == nil)
        #expect(MonotoneCurve([(x: 0, y: 0), (x: 2, y: 4)])?.value(at: 0.5) == 1)
    }

    @Test func restFrameGrowsWithEverySecondAndClosesAtZero() {
        #expect(RestLight.frame(left: 5.1) == 0)
        #expect(!RestLight.isRunning(left: 5.1))
        #expect(abs(RestLight.frame(left: 4.1) - 0.18) < 1e-9)
        #expect(abs(RestLight.frame(left: 0.1) - 0.9) < 1e-9)
        #expect(RestLight.frame(left: 0) == 1)
        var last = 0.0
        for i in 0...600 {
            let now = RestLight.frame(left: 5.5 - Double(i) / 100)
            #expect(now >= last - 1e-9)
            last = now
        }
        #expect(!RestLight.isRunning(left: -2))
    }

    @Test func beatStartsWithTheSecond() {
        #expect(RestLight.beat(left: 3) == 1)
        #expect(RestLight.beat(left: 2.4) == 0)
        #expect(RestLight.beat(left: 60) == 0)
        #expect(RestLight.beat(left: 0) == 1)
    }
}
