import SwiftUI
import ForgeCore

/// Opened by tapping a muscle anywhere in the app.
struct MuscleDetailSheet: View {
    let muscle: MuscleGroup
    /// The sessions the map was showing.
    let scope: [SessionRecord]
    let scopeTitle: String
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    private struct ExerciseRow: Identifiable {
        var id: String
        var name: String
        var role: MuscleRole
        var sets: Int
    }

    private var rows: [ExerciseRow] {
        var out: [String: ExerciseRow] = [:]
        for exercise in scope.flatMap(\.exercises) {
            guard let part = exercise.muscles.first(where: { $0.muscle == muscle }), !exercise.workingSets.isEmpty else { continue }
            out[exercise.exerciseID, default: .init(id: exercise.exerciseID, name: exercise.name, role: part.role, sets: 0)].sets += exercise.workingSets.count
        }
        return out.values.sorted { ($0.role == .primary ? 0 : 1, -$0.sets, $0.name) < ($1.role == .primary ? 0 : 1, -$1.sets, $1.name) }
    }

    private var direct: Int { rows.filter { $0.role == .primary }.map(\.sets).reduce(0, +) }

    private var weekly: [BarSeriesChart.Bar] {
        let calendar = Calendar.current
        return Trends.weeklyCounts([], weeks: 8, now: .now).map { week, _ in
            let end = calendar.date(byAdding: .weekOfYear, value: 1, to: week) ?? week
            let loads = MuscleAnalytics.loads(store.sessions(from: week, to: end), weighting: settings.values.weighting)
            return .init(date: week, value: loads[muscle]?.effectiveSets ?? 0)
        }
    }

    private var recent: [SessionRecord] {
        Array(store.sessions.filter { session in
            session.exercises.contains { e in !e.workingSets.isEmpty && e.muscles.contains { $0.muscle == muscle } }
        }.prefix(5))
    }

    var body: some View {
        let load = MuscleAnalytics.loads(scope, weighting: settings.values.weighting)[muscle]
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.xl) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: Space.xs) {
                            Text(muscle.name).font(.title.bold())
                            Text(muscle.anatomicalName).font(.subheadline).foregroundStyle(Color.forgeSecondary)
                        }
                        Spacer()
                    }
                    VStack(alignment: .leading, spacing: Space.m) {
                        SectionTitle(title: scopeTitle)
                        HStack(alignment: .top) {
                            StatTile(label: "serii bezpośrednich", value: "\(direct)")
                            StatTile(label: "serii pomocniczych", value: "\((load?.rawSets ?? 0) - direct)")
                            StatTile(label: "razem, szacunek", value: NumberText.short(load?.effectiveSets ?? 0))
                        }
                        Text("Serie są policzone, a „razem” to szacunek: seria, w której mięsień tylko pomaga, liczy się częściowo. Szacowana objętość: \(settings.volume(load?.effectiveVolumeKg ?? 0)).")
                            .font(.footnote).foregroundStyle(Color.forgeSecondary)
                    }
                    .forgeCard()

                    Stepper(value: Binding(get: { settings.muscleGoals[muscle] }, set: { settings.setGoal($0, for: muscle) }), in: 1...30) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Cel: \(NumberText.short(settings.muscleGoals[muscle])) serii w tygodniu").font(.subheadline.weight(.semibold))
                            Text(settings.values.muscleGoals[muscle.rawValue] == nil ? "Wspólny dla wszystkich mięśni" : "Tylko dla tego mięśnia").font(.footnote).foregroundStyle(Color.forgeSecondary)
                        }
                    }
                    .accessibilityIdentifier("muscleGoal")
                    .forgeCard()

                    if !rows.isEmpty {
                        VStack(alignment: .leading, spacing: Space.m) {
                            SectionTitle(title: "Ćwiczenia")
                            ForEach(rows) { row in
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(row.name)
                                        Text(row.role.title).font(.footnote).foregroundStyle(row.role == .primary ? Color.forgeAccentText : Color.forgeSecondary)
                                    }
                                    Spacer()
                                    Text(Plural.sets(row.sets)).monospacedDigit().foregroundStyle(Color.forgeSecondary)
                                }
                            }
                        }
                        .forgeCard()
                    }

                    VStack(alignment: .leading, spacing: Space.m) {
                        SectionTitle(title: "Serie efektywne na tydzień", detail: "8 tygodni")
                        BarSeriesChart(bars: weekly, goal: settings.muscleGoals[muscle]) { "\(NumberText.short($0)) serii" }
                    }
                    .forgeCard()

                    if !recent.isEmpty {
                        VStack(alignment: .leading, spacing: Space.m) {
                            SectionTitle(title: "Ostatnio trenowane")
                            ForEach(recent) { session in
                                let sets = MuscleAnalytics.loads([session])[muscle]?.rawSets ?? 0
                                HStack {
                                    Text(session.date.formatted(.dateTime.weekday(.wide).day().month()))
                                    Spacer()
                                    Text(Plural.sets(sets)).foregroundStyle(Color.forgeSecondary)
                                }
                            }
                        }
                        .forgeCard()
                    }
                }
                .padding(Space.l)
            }
            .forgeScreen()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Zamknij") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
