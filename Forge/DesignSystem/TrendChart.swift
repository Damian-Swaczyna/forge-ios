import SwiftUI
import Charts
import ForgeCore

/// Line chart used for every measurement and strength metric: raw points, one line, a value on touch.
struct TrendChart: View {
    let samples: [Sample]
    /// Draws a smoothed line through the raw points. Off for metrics where every point matters.
    var smooth = false
    let format: (Double) -> String
    var height: CGFloat = 200
    @State private var selectedDate: Date?

    private var points: [Sample] { samples.sorted { $0.date < $1.date } }
    private var line: [Sample] { smooth ? Trends.smoothed(points) : points }
    private var selected: Sample? {
        guard let selectedDate else { return nil }
        return points.min { abs($0.date.timeIntervalSince(selectedDate)) < abs($1.date.timeIntervalSince(selectedDate)) }
    }
    private var domain: ClosedRange<Double> {
        let values = points.map(\.value)
        guard let low = values.min(), let high = values.max() else { return 0...1 }
        let pad = max((high - low) * 0.15, abs(high) * 0.01, 0.5)
        return max(0, low - pad)...(high + pad)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack {
                Text(selected.map { format($0.value) } ?? points.last.map { format($0.value) } ?? "").font(.forgeNumber).monospacedDigit()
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
            .frame(height: height)
        }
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
                BarDateAxis(dates: bars.map(\.date), unit: unit)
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
struct BarDateAxis: AxisContent {
    let dates: [Date]
    let unit: Calendar.Component

    private func period(_ date: Date) -> DateInterval { Calendar.current.dateInterval(of: unit, for: date) ?? DateInterval(start: date, duration: 86_400) }
    private var middles: [Date] {
        let sorted = Set(dates.map { period($0).start }).sorted()
        let step = max(1, (sorted.count + 3) / 4)
        return stride(from: 0, to: sorted.count, by: step).map { sorted[$0].addingTimeInterval(period(sorted[$0]).duration / 2) }
    }

    var body: some AxisContent {
        AxisMarks(values: middles) { value in
            AxisValueLabel(anchor: .top, collisionResolution: .disabled) {
                if let date = value.as(Date.self) { Text(period(date).start.formatted(.dateTime.day().month(.abbreviated))).foregroundStyle(Color.forgeSecondary) }
            }
        }
    }
}
