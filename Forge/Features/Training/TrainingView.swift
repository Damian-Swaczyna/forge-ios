import SwiftUI
import SwiftData
import ForgeCore

struct TrainingView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Query(filter: #Predicate<Workout> { $0.endedAt != nil }, sort: \Workout.startedAt, order: .reverse) private var workouts: [Workout]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Space.l) {
                Button {
                    store.start()
                    router.isWorkoutOpen = true
                } label: { Label(store.active == nil ? "Rozpocznij trening" : "Wróć do treningu", systemImage: "play.fill") }
                    .buttonStyle(.forgePrimary)

                HStack(spacing: Space.m) {
                    NavigationLink { ExerciseLibraryView() } label: { Label("Ćwiczenia", systemImage: "list.bullet") }.buttonStyle(.forgeSecondary)
                    NavigationLink { WeeklyMusclesView() } label: { Label("Mapa mięśni", systemImage: "figure.stand") }.buttonStyle(.forgeSecondary)
                }

                SectionTitle(title: "Historia", detail: workouts.isEmpty ? nil : Plural.workouts(workouts.count)).padding(.top, Space.s)
                if workouts.isEmpty {
                    EmptyCard(icon: "dumbbell", title: "Tu pojawią się Twoje treningi",
                              message: "Rozpocznij pierwszy trening, dodaj ćwiczenia i odhaczaj serie.")
                }
                ForEach(workouts) { workout in
                    NavigationLink(value: workout) { WorkoutRow(workout: workout) }.buttonStyle(.plain)
                }
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationTitle("Trening")
        .navigationDestination(for: Workout.self) { WorkoutDetailView(workout: $0) }
    }
}

struct WorkoutRow: View {
    let workout: Workout
    @Environment(AppSettings.self) private var settings
    var body: some View {
        let record = workout.record
        let totals = StrengthAnalytics.totals(record)
        let map = settings.highlighter.byRole(MuscleAnalytics.loads([record]))
        HStack(spacing: Space.m) {
            VStack(alignment: .leading, spacing: 6) {
                Text(workout.name).font(.headline)
                Text(workout.startedAt.formatted(.dateTime.weekday(.wide).day().month())).font(.subheadline).foregroundStyle(Color.forgeSecondary)
                Text("\(Plural.sets(totals.sets)) · \(settings.volume(totals.volumeKg)) · \(Int(workout.duration / 60)) min")
                    .font(.footnote).monospacedDigit().foregroundStyle(Color.forgeSecondary)
            }
            Spacer(minLength: 0)
            HStack(spacing: 2) {
                ForEach(BodySide.allCases) { MuscleFigure(side: $0, intensities: map) }
            }
            .frame(height: 84)
            .padding(6)
            .background(StageBackground())
            .accessibilityHidden(true)
        }
        .forgeCard(padding: Space.m)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
