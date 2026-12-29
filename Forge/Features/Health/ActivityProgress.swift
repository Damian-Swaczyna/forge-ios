import SwiftUI
import SwiftData
import ForgeCore

/// Charts of the daily Apple Health values.
struct ActivityProgress: View {
    let range: TimeRange
    @Environment(HealthSync.self) private var health
    @Environment(AppSettings.self) private var settings
    @Query(sort: \HealthMetric.startDate) private var metrics: [HealthMetric]

    var body: some View {
        let start = range.start(from: .now) ?? .distantPast
        let shown = metrics.filter { $0.startDate >= start }
        if !health.isConnected {
            EmptyCard(icon: "heart", title: "Tu pojawi się Twoja aktywność", message: "Połącz Apple Zdrowie, żeby zobaczyć kroki, kalorie, dystans i tętno spoczynkowe.")
            NavigationLink { AppleHealthView() } label: { Label("Połącz Apple Zdrowie", systemImage: "heart") }.buttonStyle(.forgeSecondary)
        } else if shown.isEmpty {
            EmptyCard(icon: "figure.walk", title: "Brak aktywności z tego okresu", message: "Wybierz dłuższy okres albo sprawdź zgody dla FORGE w aplikacji Zdrowie.")
            NavigationLink { AppleHealthView() } label: { Label("Ustawienia Apple Zdrowia", systemImage: "heart") }.buttonStyle(.forgeSecondary)
        } else {
            ForEach(HealthMetricKind.allCases) { kind in
                let days = shown.filter { $0.typeRaw == kind.rawValue }.map { Sample(date: $0.startDate, value: display($0.value, kind)) }
                if !days.isEmpty { card(kind, days) }
            }
        }
    }

    private func card(_ kind: HealthMetricKind, _ days: [Sample]) -> some View {
        let isDaily = range == .week || range == .month
        return VStack(alignment: .leading, spacing: Space.m) {
            Text(kind.title).font(.forgeTitle).accessibilityAddTraits(.isHeader)
            if kind == .restingHeartRate {
                TrendChart(samples: days, smooth: true) { text($0, kind) }
            } else {
                let average = days.map(\.value).reduce(0, +) / Double(days.count)
                StatTile(label: "średnio w dniu z danymi", value: text(average, kind))
                BarSeriesChart(bars: (isDaily ? days : Trends.weeklyAverages(days)).map { .init(date: $0.date, value: $0.value) },
                               unit: isDaily ? .day : .weekOfYear) { text($0, kind) }
                if !isDaily { Text("Słupek to średnia dzienna z tygodnia.").font(.footnote).foregroundStyle(Color.forgeSecondary) }
            }
        }
        .forgeCard()
    }

    private func display(_ value: Double, _ kind: HealthMetricKind) -> Double {
        kind == .distance || kind == .cycling ? settings.displayDistance(value) : value
    }
    private func text(_ value: Double, _ kind: HealthMetricKind) -> String {
        switch kind {
        case .distance, .cycling: "\(NumberText.short(value, decimals: 2)) \(settings.distanceUnit)"
        case .steps: Int(value.rounded()).formatted()
        default: "\(Int(value.rounded()).formatted()) \(kind.unit)"
        }
    }
}
