import SwiftUI
import SwiftData
import ForgeCore

struct TrainingView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Query(filter: #Predicate<Workout> { $0.endedAt != nil }, sort: \Workout.startedAt, order: .reverse) private var workouts: [Workout]
    @Query(filter: #Predicate<HealthWorkout> { $0.sessionID == nil && !$0.isDuplicate }) private var imported: [HealthWorkout]

    @Environment(HealthSync.self) private var health
    @State private var past: Workout?
    @State private var discarded: Workout?

    private enum Entry: Identifiable {
        case forge(Workout), health(HealthWorkout)
        var id: String {
            switch self {
            case .forge(let w): w.id.uuidString
            case .health(let w): w.healthUUID
            }
        }
        var date: Date {
            switch self {
            case .forge(let w): w.startedAt
            case .health(let w): w.startedAt
            }
        }
    }
    private var history: [Entry] { (workouts.map(Entry.forge) + imported.map(Entry.health)).sorted { $0.date > $1.date } }

    var body: some View {
        let history = history
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Space.l) {
                Button {
                    store.start()
                    router.isWorkoutOpen = true
                } label: { Label(store.active == nil ? "Rozpocznij trening" : "Wróć do treningu", systemImage: "play.fill") }
                    .buttonStyle(.forgePrimary)

                NextPlanDayCard()

                HStack(spacing: Space.m) {
                    NavigationLink { ExerciseLibraryView() } label: { Label("Ćwiczenia", systemImage: "list.bullet") }.buttonStyle(.forgeSecondary)
                    NavigationLink { WeeklyMusclesView() } label: { Label("Mapa mięśni", systemImage: "figure.stand") }.buttonStyle(.forgeSecondary)
                }

                NavigationLink { PlanView() } label: { Label("Plan treningowy", systemImage: "calendar") }.buttonStyle(.forgeSecondary)

                NavigationLink { AssistantView() } label: { Label("Zapytaj asystenta", systemImage: "text.bubble") }.buttonStyle(.forgeSecondary)

                SectionTitle(title: "Historia", detail: history.isEmpty ? nil : Plural.workouts(history.count)).padding(.top, Space.s)
                if history.isEmpty {
                    EmptyCard(icon: "dumbbell", title: "Tu pojawią się Twoje treningi",
                              message: "Rozpocznij pierwszy trening, dodaj ćwiczenia i odhaczaj serie.")
                    HistoryImportButton().buttonStyle(.forgeSecondary)
                }
                ForEach(history) { entry in
                    switch entry {
                    case .forge(let workout): GrowingLink { WorkoutDetailView(workout: workout) } label: { WorkoutRow(workout: workout) }
                    case .health(let workout): NavigationLink(value: workout) { HealthWorkoutRow(workout: workout) }.buttonStyle(.plain)
                    }
                }
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationTitle("Trening")
        .toolbar { Button("Dodaj miniony trening", systemImage: "calendar.badge.plus") { past = store.addPast(at: .now) } }
        // Without a single set it was only a try, so nothing stays behind.
        .sheet(item: $past, onDismiss: {
            if let discarded { store.delete(discarded) }
            discarded = nil
            health.reconcile()
        }) { workout in
            WorkoutEditSheet(workout: workout, isNew: true, onDiscard: { discarded = workout }) { past = nil }
        }
        .navigationDestination(for: Workout.self) { WorkoutDetailView(workout: $0) }
        .navigationDestination(for: HealthWorkout.self) { HealthWorkoutDetailView(workout: $0) }
    }
}

struct WorkoutRow: View {
    let workout: Workout
    @Environment(AppSettings.self) private var settings
    @Environment(WorkoutStore.self) private var store
    var body: some View {
        let record = store.record(for: workout)
        let totals = StrengthAnalytics.totals(record)
        let map = settings.highlighter.byRole(MuscleAnalytics.loads([record]))
        HStack(spacing: Space.m) {
            VStack(alignment: .leading, spacing: 6) {
                Text(workout.name).font(.headline)
                Text(workout.startedAt.formatted(.dateTime.weekday(.wide).day().month())).font(.subheadline).foregroundStyle(Color.forgeSecondary)
                Text((totals.sets > 0 || totals.cardioSeconds == 0 ? "\(Plural.sets(totals.sets)) · \(settings.volume(totals.volumeKg)) ·" : "Cardio \(NumberText.duration(totals.cardioSeconds)) ·") + " \(Int(workout.duration / 60)) min")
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
