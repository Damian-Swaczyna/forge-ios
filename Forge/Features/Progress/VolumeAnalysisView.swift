import SwiftUI
import ForgeCore

/// Sets per muscle over several weeks, compared with the weekly target, and the balance between sides of the body.
struct VolumeAnalysisView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @State private var weeks = 8
    @State private var muscle = MuscleGroup.chest

    var body: some View {
        let analysis = VolumeAnalysis(sessions: store.sessions, weeks: weeks, now: .now, weighting: settings.values.weighting)
        let target = settings.values.weeklySetTarget
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                HStack(spacing: Space.s) { ForEach([4, 8, 12, 26], id: \.self) { n in Chip(title: "\(n) tyg.", isOn: n == weeks) { withAnimation(Motion.change) { weeks = n } } } }
                if analysis.weeks.isEmpty {
                    EmptyCard(icon: "chart.bar", title: "Za mało danych", message: "Analiza pojawi się po pierwszym pełnym tygodniu z treningiem.")
                } else {
                    trend(analysis, target)
                    averages(analysis, target)
                    balance(analysis)
                    Text("Liczone są tylko zakończone tygodnie. Seria mięśnia pomocniczego liczy się mniej, zgodnie z ustawieniami mapy mięśni.")
                        .font(.footnote).foregroundStyle(Color.forgeSecondary)
                }
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationTitle("Analiza objętości")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func trend(_ analysis: VolumeAnalysis, _ target: Double) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                Text("Serie w tygodniu").font(.forgeTitle)
                Spacer()
                Picker("Mięsień", selection: $muscle) { ForEach(MuscleGroup.allCases) { Text($0.name).tag($0) } }.labelsHidden().tint(Color.forgeAccentText)
            }
            BarSeriesChart(bars: analysis.trend(muscle).map { .init(date: $0.date, value: $0.value) }, goal: settings.muscleGoals[muscle]) { "\(NumberText.short($0)) serii" }
        }
        .forgeCard()
    }

    private func averages(_ analysis: VolumeAnalysis, _ target: Double) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionTitle(title: "Średnio na partię", detail: "cel: \(NumberText.short(target))")
            ForEach(MuscleGroup.allCases.filter(\.isMajor).sorted { analysis.average($0) > analysis.average($1) }) { group in
                let value = analysis.average(group)
                Button { withAnimation(Motion.change) { muscle = group } } label: {
                    VStack(spacing: 6) {
                        HStack {
                            Text(group.name).font(.subheadline)
                            Spacer()
                            Text(NumberText.short(value)).font(.subheadline.weight(.semibold)).monospacedDigit()
                        }
                        ProgressBar(value: value / max(0.1, settings.muscleGoals[group]))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Pokazuje wykres tej partii")
            }
        }
        .forgeCard()
    }

    private func balance(_ analysis: VolumeAnalysis) -> some View {
        VStack(alignment: .leading, spacing: Space.l) {
            SectionTitle(title: "Proporcje", detail: "serie w tygodniu")
            ForEach(analysis.balances, id: \.name) { item in
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.name).font(.subheadline.weight(.medium))
                    if let share = item.share {
                        GeometryReader { geo in
                            HStack(spacing: 2) {
                                RoundedRectangle(cornerRadius: 4).fill(Color.seriesProtein).frame(width: max(0, (geo.size.width - 2) * share))
                                RoundedRectangle(cornerRadius: 4).fill(Color.seriesCarbs)
                            }
                        }
                        .frame(height: 10)
                        .accessibilityHidden(true)
                        HStack {
                            Text("\(item.first) \(NumberText.short(item.firstSets))")
                            Spacer()
                            Text("\(item.second) \(NumberText.short(item.secondSets))")
                        }
                        .font(.footnote).monospacedDigit().foregroundStyle(Color.forgeSecondary)
                    } else {
                        Text("Brak serii w tym okresie.").font(.footnote).foregroundStyle(Color.forgeSecondary)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .forgeCard()
    }
}
