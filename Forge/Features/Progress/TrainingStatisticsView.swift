import SwiftUI
import SwiftData
import ForgeCore

/// Habits and results over a period: duration, weekdays, rep ranges and the exercises that got stronger.
struct TrainingStatisticsView: View {
    @State var range: TimeRange
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Query(filter: #Predicate<Workout> { $0.endedAt != nil }) private var workouts: [Workout]
    @Query private var profiles: [UserProfile]

    var body: some View {
        let start = range.start(from: .now)
        let sessions = store.sessions(from: start)
        let stats = TrainingStatistics(sessions: sessions)
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Space.s) { ForEach(TimeRange.allCases) { r in Chip(title: r.rawValue, isOn: r == range) { withAnimation(Motion.change) { range = r } } } }
                }
                if sessions.isEmpty {
                    EmptyCard(icon: "calendar", title: "Brak treningów z tego okresu", message: "Wybierz dłuższy okres albo zapisz trening.")
                } else {
                    overview(stats, start)
                    gains(stats)
                    ranges(stats)
                    weekdays(stats)
                }
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationTitle("Statystyki")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func overview(_ stats: TrainingStatistics, _ start: Date?) -> some View {
        let durations = workouts.filter { $0.startedAt >= start ?? .distantPast }.map(\.duration).sorted()
        // The middle value, so that a workout left running overnight doesn't spoil it.
        let typical = durations.isEmpty ? 0 : durations[durations.count / 2]
        let streak = Trends.weekStreak(store.sessions.towardGoal.map(\.date), goal: profiles.first?.weeklyWorkoutGoal ?? 3, now: .now)
        return Grid(horizontalSpacing: Space.l, verticalSpacing: Space.l) {
            GridRow {
                StatTile(label: "typowy czas", value: "\(Int((typical / 60).rounded())) min")
                StatTile(label: "tygodnie z celem", value: "\(streak)")
            }
            GridRow {
                StatTile(label: "serie na trening", value: NumberText.short(stats.setsPerWorkout))
                StatTile(label: "ćwiczenia na trening", value: NumberText.short(stats.exercisesPerWorkout))
            }
        }
        .forgeCard()
    }

    private func gains(_ stats: TrainingStatistics) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionTitle(title: "Zmiana siły", detail: "szacowany 1RM")
            if stats.gains.isEmpty, stats.repGains.isEmpty {
                Text("Pojawi się po czterech treningach z tym samym ćwiczeniem.").font(.subheadline).foregroundStyle(Color.forgeSecondary)
            }
            ForEach(stats.gains.prefix(12)) { gain in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(gain.name).font(.subheadline.weight(.medium))
                        Text("\(settings.weight(gain.firstKg)) na początku, \(settings.weight(gain.lastKg)) teraz").font(.footnote).foregroundStyle(Color.forgeSecondary)
                    }
                    Spacer()
                    Text("\(gain.change < 0 ? "−" : "+")\(NumberText.short(abs(gain.change) * 100))%")
                        .font(.headline).monospacedDigit().foregroundStyle(gain.change > 0 ? Color.forgeAccentText : Color.forgeSecondary)
                }
                .accessibilityElement(children: .combine)
            }
            if !stats.repGains.isEmpty {
                SectionTitle(title: "Długie serie", detail: "powtórzenia przy tym samym ciężarze")
                ForEach(stats.repGains.prefix(12)) { gain in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(gain.name).font(.subheadline.weight(.medium))
                            Text("\(settings.weight(gain.weightKg, decimals: 2)): \(NumberText.short(gain.firstReps)) na początku, \(NumberText.short(gain.lastReps)) teraz").font(.footnote).foregroundStyle(Color.forgeSecondary)
                        }
                        Spacer()
                        Text("\(gain.change < 0 ? "−" : "+")\(NumberText.short(abs(gain.change))) powt.")
                            .font(.headline).monospacedDigit().foregroundStyle(gain.change > 0 ? Color.forgeAccentText : Color.forgeSecondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .forgeCard()
    }

    private func ranges(_ stats: TrainingStatistics) -> some View {
        let total = max(1, stats.setsByRange.values.reduce(0, +))
        return VStack(alignment: .leading, spacing: Space.m) {
            SectionTitle(title: "Zakresy powtórzeń", detail: "udział serii")
            ForEach(TrainingStatistics.RepRange.allCases) { item in
                let sets = stats.setsByRange[item] ?? 0
                VStack(spacing: 6) {
                    HStack {
                        Text(item.name).font(.subheadline)
                        Text(item.detail).font(.footnote).foregroundStyle(Color.forgeSecondary)
                        Spacer()
                        Text("\((Double(sets) / Double(total)).formatted(.percent.precision(.fractionLength(0))))").font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                    ProgressBar(value: Double(sets) / Double(total))
                }
                .accessibilityElement(children: .combine)
            }
        }
        .forgeCard()
    }

    private func weekdays(_ stats: TrainingStatistics) -> some View {
        let most = max(1, stats.weekdays.map(\.count).max() ?? 1)
        return VStack(alignment: .leading, spacing: Space.m) {
            SectionTitle(title: "Dni tygodnia", detail: "liczba treningów")
            HStack(alignment: .bottom, spacing: Space.s) {
                ForEach(stats.weekdays, id: \.weekday) { day in
                    VStack(spacing: 6) {
                        Text("\(day.count)").font(.footnote).monospacedDigit().foregroundStyle(Color.forgeSecondary)
                        UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4).fill(day.count > 0 ? Color.forgeAccent : Color.forgeStroke)
                            .frame(height: max(3, 90 * CGFloat(day.count) / CGFloat(most)))
                        Text(Calendar.current.shortStandaloneWeekdaySymbols[day.weekday - 1]).font(.forgeLabel).foregroundStyle(Color.forgeSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .forgeCard()
    }
}
