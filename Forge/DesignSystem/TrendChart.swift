import SwiftUI
import Charts
import ForgeCore

/// Line chart used for every measurement and strength metric: raw points, one line, a value on touch.
struct TrendChart: View {
    let samples: [Sample]
    /// Draws a smoothed line through the raw points. Off for metrics where every point matters.
    var smooth = false
    /// A dashed line to get to.
    var goal: Double?
    let format: (Double) -> String
    var height: CGFloat = 200
    @State private var selectedDate: Date?
    @State private var drawStart: Date?
    @State private var didDraw = false
    @State private var landed = 0
    private let effects = LightEffects()
    private static let drawTime = 1.0

    private var points: [Sample] { samples.sorted { $0.date < $1.date } }
    private var line: [Sample] { smooth ? Trends.smoothed(points) : points }
    private var selected: Sample? {
        guard let selectedDate else { return nil }
        return points.min { abs($0.date.timeIntervalSince(selectedDate)) < abs($1.date.timeIntervalSince(selectedDate)) }
    }
    private var domain: ClosedRange<Double> {
        let values = points.map(\.value) + (goal.map { [$0] } ?? [])
        guard let low = values.min(), let high = values.max() else { return 0...1 }
        let pad = max((high - low) * 0.15, abs(high) * 0.01, 0.5)
        return max(0, low - pad)...(high + pad)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack {
                Group {
                    if let drawStart, selected == nil, let curve = lineCurve {
                        TimelineView(.animation) { timeline in Text(format(curve.value(at: moment(curve, drawStart, timeline.date)))) }.accessibilityHidden(true)
                    } else {
                        Text(selected.map { format($0.value) } ?? points.last.map { format($0.value) } ?? "")
                    }
                }
                .font(.forgeNumber).monospacedDigit().lightPop(landed, scale: 1.18, anchor: .leading)
                Spacer()
                Text((selected ?? points.last)?.date.formatted(.dateTime.day().month().year()) ?? "")
                    .font(.forgeLabel).foregroundStyle(Color.forgeSecondary)
            }
            Chart {
                ForEach(line, id: \.self) { point in
                    AreaMark(x: .value("Data", point.date), yStart: .value("Dół", domain.lowerBound), yEnd: .value("Wartość", point.value))
                        .foregroundStyle(LinearGradient(colors: [Color.forgeAccent.opacity(0.22), Color.forgeAccent.opacity(0)], startPoint: .top, endPoint: .bottom))
                        .interpolationMethod(.monotone)
                    LineMark(x: .value("Data", point.date), y: .value("Wartość", point.value))
                        .foregroundStyle(Color.forgeAccentText)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.monotone)
                }
                ForEach(points.count > 60 ? [] : points, id: \.self) { point in
                    PointMark(x: .value("Data", point.date), y: .value("Wartość", point.value))
                        .foregroundStyle(smooth ? Color.forgeSecondary : Color.forgeAccentText)
                        .symbolSize(smooth ? 22 : 50)
                }
                if let goal {
                    RuleMark(y: .value("Cel", goal)).foregroundStyle(Color.forgeAccentText.opacity(0.7)).lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 4]))
                }
                ForEach(selected.map { [$0] } ?? [], id: \.self) { point in
                    RuleMark(x: .value("Data", point.date)).foregroundStyle(Color.forgeSecondary.opacity(0.5))
                    PointMark(x: .value("Data", point.date), y: .value("Wartość", point.value)).foregroundStyle(Color.forgeText).symbolSize(90)
                }
            }
            .chartYScale(domain: domain)
            .chartXSelection(value: $selectedDate)
            .chartXAxis {
                AxisMarks(preset: .aligned, values: .automatic(desiredCount: 4)) { _ in
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated)).foregroundStyle(Color.forgeSecondary)
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine().foregroundStyle(Color.forgeStroke)
                    AxisValueLabel().foregroundStyle(Color.forgeSecondary)
                }
            }
            .chartPlotStyle { plot in plot.mask(alignment: .leading) { reveal } }
            .chartOverlay { proxy in light(proxy) }
            .frame(height: height)
        }
        // Drawn once, when it is first seen. Later changes of the range show at once.
        .onScrollVisibilityChange(threshold: 0.5) { isVisible in
            guard isVisible, !didDraw else { return }
            didDraw = true
            guard effects.isOn, lineCurve != nil else { return }
            drawStart = .now
            Task {
                try? await Task.sleep(for: .seconds(Self.drawTime))
                drawStart = nil
                landed += 1
            }
        }
    }

    private var lineCurve: MonotoneCurve? { MonotoneCurve(line.map { (x: $0.date.timeIntervalSinceReferenceDate, y: $0.value) }) }

    private static func progress(_ start: Date, _ now: Date) -> Double {
        let t = min(max(now.timeIntervalSince(start) / drawTime, 0), 1)
        return t < 0.5 ? 2 * t * t : 1 - 2 * (1 - t) * (1 - t)
    }
    /// The point on the time axis that the light has reached.
    private func moment(_ curve: MonotoneCurve, _ start: Date, _ now: Date) -> Double {
        curve.range.lowerBound + (curve.range.upperBound - curve.range.lowerBound) * Self.progress(start, now)
    }

    /// Shows the plot up to the light. A little more room than the plot, so that no point at the edge is cut.
    private var reveal: some View {
        GeometryReader { geo in
            if let drawStart {
                TimelineView(.animation) { timeline in
                    Rectangle().frame(width: 8 + geo.size.width * Self.progress(drawStart, timeline.date))
                }
            } else {
                Rectangle()
            }
        }
        .padding(-8)
    }

    private func light(_ proxy: ChartProxy) -> some View {
        GeometryReader { geo in
            if let frame = proxy.plotFrame, let curve = lineCurve {
                let area = geo[frame]
                if let drawStart {
                    TimelineView(.animation) { timeline in
                        if let spot = position(curve, moment(curve, drawStart, timeline.date), proxy) {
                            Circle().fill(.white).frame(width: 11, height: 11)
                                .shadow(color: .forgeAccent, radius: 5).shadow(color: .forgeAccent, radius: 12)
                                .position(x: area.minX + spot.x, y: area.minY + spot.y)
                        }
                    }
                }
                if let end = position(curve, curve.range.upperBound, proxy) {
                    Sparks(trigger: landed, count: 18, radius: 48).position(x: area.minX + end.x, y: area.minY + end.y)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func position(_ curve: MonotoneCurve, _ x: Double, _ proxy: ChartProxy) -> CGPoint? {
        guard let left = proxy.position(forX: Date(timeIntervalSinceReferenceDate: x)), let top = proxy.position(forY: curve.value(at: x)) else { return nil }
        return CGPoint(x: left, y: top)
    }
}

struct Sparkline: View {
    let samples: [Sample]
    var body: some View {
        let line = Trends.smoothed(samples)
        let values = line.map(\.value)
        let low = values.min() ?? 0, high = values.max() ?? 1
        Chart(line, id: \.self) { point in
            LineMark(x: .value("Data", point.date), y: .value("Wartość", point.value))
                .foregroundStyle(Color.forgeAccentText)
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                .interpolationMethod(.monotone)
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: (low - 0.3)...(high + 0.3))
        .accessibilityHidden(true)
    }
}

/// Bars per week or day with an optional goal line.
struct BarSeriesChart: View {
    struct Bar: Hashable { var date: Date; var value: Double }
    let bars: [Bar]
    var unit: Calendar.Component = .weekOfYear
    var goal: Double?
    let format: (Double) -> String
    var height: CGFloat = 160
    @State private var selectedDate: Date?

    private var selected: Bar? {
        selectedDate.flatMap { date in bars.last { $0.date <= date } }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text(selected.map { "\($0.date.formatted(.dateTime.day().month())): \(format($0.value))" } ?? " ")
                .font(.forgeLabel).foregroundStyle(Color.forgeSecondary)
            Chart {
                ForEach(bars, id: \.self) { bar in
                    BarMark(x: .value("Data", bar.date, unit: unit), y: .value("Wartość", bar.value), width: .ratio(0.6))
                        .foregroundStyle(Color.forgeAccent.opacity(selected == nil || selected == bar ? 1 : 0.4))
                        .cornerRadius(4)
                }
                ForEach(goal.map { [$0] } ?? [], id: \.self) { value in
                    RuleMark(y: .value("Cel", value)).foregroundStyle(Color.forgeSecondary).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
            }
            .chartXSelection(value: $selectedDate)
            .chartXAxis {
                barDateAxis(bars.map(\.date), unit: unit)
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine().foregroundStyle(Color.forgeStroke)
                    AxisValueLabel().foregroundStyle(Color.forgeSecondary)
                }
            }
            .frame(height: height)
        }
    }
}

/// Up to four dates, each centred under its bar. The automatic axis puts the first one outside the chart.
@MainActor @AxisContentBuilder
func barDateAxis(_ dates: [Date], unit: Calendar.Component) -> some AxisContent {
    let starts = Set(dates.map { Calendar.current.dateInterval(of: unit, for: $0)?.start ?? $0 }).sorted()
    let step = max(1, (starts.count + 3) / 4)
    let middles = stride(from: 0, to: starts.count, by: step).map { n in
        starts[n].addingTimeInterval((Calendar.current.dateInterval(of: unit, for: starts[n])?.duration ?? 86_400) / 2)
    }
    AxisMarks(values: middles) { value in
        AxisValueLabel(anchor: .top, collisionResolution: .disabled) {
            if let date = value.as(Date.self) {
                Text((Calendar.current.dateInterval(of: unit, for: date)?.start ?? date).formatted(.dateTime.day().month(.abbreviated))).foregroundStyle(Color.forgeSecondary)
            }
        }
    }
}
