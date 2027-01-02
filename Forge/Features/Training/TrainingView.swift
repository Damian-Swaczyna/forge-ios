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
    @Environment(AgentStore.self) private var agent
    @Environment(\.dynamicTypeSize) private var typeSize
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
                if store.active == nil {
                    NextPlanDayCard()
                    Button(action: open) { Label("Pusty trening", systemImage: "plus") }.buttonStyle(.forgeSecondary).accessibilityIdentifier("Rozpocznij trening")
                } else {
                    Button(action: open) { Label("Wróć do treningu", systemImage: "play.fill") }.buttonStyle(.forgePrimary)
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.s), count: typeSize.isAccessibilitySize ? 2 : 4), spacing: Space.s) {
                    NavigationLink { ExerciseLibraryView() } label: { ShortcutTile(title: "Ćwiczenia", icon: "list.bullet") }.accessibilityLabel("Ćwiczenia")
                    NavigationLink { WeeklyMusclesView() } label: { ShortcutTile(title: "Mapa", icon: "figure.stand") }.accessibilityLabel("Mapa mięśni")
                    NavigationLink { PlanView() } label: { ShortcutTile(title: "Plan", icon: "calendar") }.accessibilityLabel("Plan treningowy")
                    NavigationLink { AssistantView() } label: { ShortcutTile(title: "Asystent", icon: "text.bubble") }.accessibilityLabel("Zapytaj asystenta")
                }
                .buttonStyle(.forgeTile)

                LighterWeekCard()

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
        // The choices and the lighter week look at everything up to the last workout.
        .task(id: store.sessions.map(\.id)) { await agent.refresh() }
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

    private func open() {
        store.start()
        router.isWorkoutOpen = true
    }
}

/// One of the small buttons above the history.
private struct ShortcutTile: View {
    let title: String
    let icon: String
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.title3).foregroundStyle(Color.forgeText).frame(height: 24)
            Text(title).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, minHeight: 64)
        .padding(.horizontal, 4)
        .background(LinearGradient(colors: [.forgeCardTop, .forgeCard], startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: Space.control))
        .overlay { RoundedRectangle(cornerRadius: Space.control).strokeBorder(Color.forgeHairline, lineWidth: 1).allowsHitTesting(false) }
        .contentShape(Rectangle())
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
