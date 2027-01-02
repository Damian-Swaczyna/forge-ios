import Charts
import SwiftUI
import SwiftData
import ForgeCore

/// Nutrition over time. Only days with something logged count, because an empty day is unknown and not zero.
struct NutritionProgress: View {
    let range: TimeRange
    @Query(sort: \Meal.dayKey) private var meals: [Meal]
    @Query private var profiles: [UserProfile]

    struct Day: Hashable {
        var date: Date
        var macros: Macros
        /// Some food of the day has no protein value.
        var hasGaps = false
    }

    var body: some View {
        let days = logged
        let target = profiles.first?.targets ?? Macros()
        if days.isEmpty {
            EmptyCard(icon: "fork.knife", title: "Brak posiłków z tego okresu", message: "Zapisuj jedzenie w zakładce Dieta, a tutaj zobaczysz średnie i wykresy.")
        } else {
            let summary = NutritionSummary(days: days.map(\.macros), target: target)
            let isDaily = range == .week || range == .month
            VStack(alignment: .leading, spacing: Space.l) {
                SectionTitle(title: "Średnio dziennie", detail: Plural.text(days.count, "dzień z wpisami", "dni z wpisami", "dni z wpisami"))
                HStack(alignment: .top) {
                    StatTile(label: "kcal", value: Int(summary.average.kcal.rounded()).formatted())
                    StatTile(label: "białko", value: "\(Int(summary.average.protein.rounded())) g")
                    if summary.average.fiber >= 1 { StatTile(label: "błonnik", value: "\(Int(summary.average.fiber.rounded())) g") }
                }
                MacroShareBar(macros: summary.average)
                if target.kcal > 0 || target.protein > 0 {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        if target.kcal > 0 { Text("Kalorie blisko celu: \(summary.daysOnCalories) z \(days.count)") }
                        if target.protein > 0 { Text("Cel białka osiągnięty: \(summary.daysOnProtein) z \(days.count)") }
                    }
                    .font(.footnote).foregroundStyle(Color.forgeSecondary)
                }
                let incomplete = days.count(where: \.hasGaps)
                if incomplete > 0 {
                    Text("Białko może być zaniżone: \(Plural.text(incomplete, "dzień", "dni", "dni")) z produktami bez tej wartości.")
                        .font(.footnote).foregroundStyle(Color.forgeWarning)
                }
            }
            .forgeCard()
            chart("Kalorie", days, \.kcal, target.kcal, "kcal", isDaily)
            chart("Białko", days, \.protein, target.protein, "g", isDaily)
            VStack(alignment: .leading, spacing: Space.m) {
                Text("Skąd są kalorie").font(.forgeTitle).accessibilityAddTraits(.isHeader)
                MacroChart(days: isDaily ? days : weekly(days), unit: isDaily ? .day : .weekOfYear)
                if !isDaily { weeklyNote }
            }
            .forgeCard()
        }
    }

    private var logged: [Day] {
        let start = range.start(from: .now).map { DayKey.key(for: $0) } ?? 0
        let byDay: [Int: [Meal]] = Dictionary(grouping: meals.filter { $0.dayKey >= start }, by: \.dayKey)
        let all = byDay.values.map { (list: [Meal]) -> Day in
            let sum: Macros = list.map(\.total).reduce(Macros(), +)
            return Day(date: list[0].localDay, macros: sum, hasGaps: list.contains { $0.gaps(.protein) > 0 })
        }
        return all.filter { $0.macros.kcal > 0 }.sorted { $0.date < $1.date }
    }

    private func weekly(_ days: [Day]) -> [Day] {
        let weeks = Dictionary(grouping: days) { (day: Day) -> Date in Calendar.current.dateInterval(of: .weekOfYear, for: day.date)?.start ?? day.date }
        let averages = weeks.map { (start: Date, days: [Day]) -> Day in
            let sum: Macros = days.map(\.macros).reduce(Macros(), +)
            return Day(date: start, macros: sum.scaled(toAmount: 100 / Double(days.count)))
        }
        return averages.sorted { $0.date < $1.date }
    }

    private var weeklyNote: some View { Text("Słupek to średnia dzienna z tygodnia.").font(.footnote).foregroundStyle(Color.forgeSecondary) }

    private func chart(_ title: String, _ days: [Day], _ path: KeyPath<Macros, Double>, _ goal: Double, _ unit: String, _ isDaily: Bool) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionTitle(title: title, detail: goal > 0 ? "cel: \(Int(goal)) \(unit)" : unit)
            BarSeriesChart(bars: (isDaily ? days : weekly(days)).map { .init(date: $0.date, value: $0.macros[keyPath: path]) },
                           unit: isDaily ? .day : .weekOfYear, goal: goal > 0 ? goal : nil) { "\(Int($0.rounded()).formatted()) \(unit)" }
            if !isDaily { weeklyNote }
        }
        .forgeCard()
    }
}

/// Protein, carbohydrates and fat as shares of the energy.
struct MacroShareBar: View {
    let macros: Macros
    var body: some View {
        if let shares = macros.energyShares {
            let parts: [(name: String, share: Double, color: Color)] = [
                ("Białko", shares.protein, .seriesProtein), ("Węglowodany", shares.carbs, .seriesCarbs), ("Tłuszcz", shares.fat, .seriesFat),
            ]
            VStack(alignment: .leading, spacing: Space.s) {
                GeometryReader { geo in
                    HStack(spacing: 2) {
                        ForEach(parts, id: \.name) { part in
                            RoundedRectangle(cornerRadius: 4).fill(part.color).frame(width: max(0, (geo.size.width - 4) * part.share))
                        }
                    }
                }
                .frame(height: 12)
                .accessibilityHidden(true)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Space.l) { legend(parts) }
                    VStack(alignment: .leading, spacing: Space.xs) { legend(parts) }
                }
            }
        }
    }

    private func legend(_ parts: [(name: String, share: Double, color: Color)]) -> some View {
        ForEach(parts, id: \.name) { part in
            HStack(spacing: 6) {
                Circle().fill(part.color).frame(width: 8, height: 8).accessibilityHidden(true)
                Text("\(part.name) \(Int((part.share * 100).rounded()))%").monospacedDigit().lineLimit(1)
            }
            .font(.caption).foregroundStyle(Color.forgeSecondary)
        }
    }
}

private struct MacroChart: View {
    let days: [NutritionProgress.Day]
    let unit: Calendar.Component

    private struct Part: Identifiable {
        var date: Date
        var name: String
        var kcal: Double
        var id: String { "\(date.timeIntervalSince1970)\(name)" }
    }
    private var parts: [Part] {
        days.flatMap { day in
            [Part(date: day.date, name: "Białko", kcal: day.macros.protein * 4), Part(date: day.date, name: "Węglowodany", kcal: day.macros.carbs * 4),
             Part(date: day.date, name: "Tłuszcz", kcal: day.macros.fat * 9)]
        }
    }

    var body: some View {
        Chart(parts) { part in
            BarMark(x: .value("Data", part.date, unit: unit), y: .value("kcal", part.kcal), width: .ratio(0.6))
                .foregroundStyle(by: .value("Składnik", part.name))
        }
        .chartForegroundStyleScale(["Białko": Color.seriesProtein, "Węglowodany": Color.seriesCarbs, "Tłuszcz": Color.seriesFat])
        .chartLegend(position: .bottom, alignment: .leading)
        .chartXAxis {
            barDateAxis(days.map(\.date), unit: unit)
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine().foregroundStyle(Color.forgeStroke)
                AxisValueLabel().foregroundStyle(Color.forgeSecondary)
            }
        }
        .frame(height: 200)
    }
}

/// The same charts, opened from the nutrition tab.
struct NutritionHistoryView: View {
    @State private var range = TimeRange.month
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Space.s) {
                        ForEach(TimeRange.allCases) { r in Chip(title: r.rawValue, isOn: r == range) { withAnimation(Motion.change) { range = r } } }
                    }
                }
                NutritionProgress(range: range)
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationTitle("Historia diety")
        .navigationBarTitleDisplayMode(.inline)
    }
}
