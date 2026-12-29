import SwiftUI
import SwiftData
import ForgeCore

struct ExerciseDetailView: View {
    @Bindable var exercise: Exercise
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(AgentStore.self) private var agent
    @Environment(\.dismiss) private var dismiss
    @State private var isEditing = false
    @State private var confirmsArchive = false

    private var history: [(date: Date, id: UUID, sets: [SetRecord], kind: ExerciseKind)] {
        store.sessions.compactMap { session in
            let sets = session.exercises.filter { $0.exerciseID == exercise.slug }.flatMap(\.workingSets)
            return sets.isEmpty ? nil : (session.date, session.id, sets, exercise.kind)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(exercise.name).font(.title.bold())
                    if let english = ExerciseFinder.englishNames[exercise.slug] { Text(english).foregroundStyle(Color.forgeSecondary) }
                    Text("\(exercise.category.title) · \(exercise.equipment.title) · \(exercise.difficulty.title)")
                        .font(.subheadline).foregroundStyle(Color.forgeSecondary)
                }
                if let data = exercise.imageData, let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFit().clipShape(.rect(cornerRadius: Space.radius)).accessibilityLabel("Zdjęcie ćwiczenia")
                }
                ExerciseAnimation(slug: exercise.slug, intensities: settings.highlighter.byRole(exercise.involvements))
                MuscleStage(intensities: settings.highlighter.byRole(exercise.involvements), height: 300)
                VStack(alignment: .leading, spacing: Space.s) {
                    muscles("Główne", .primary)
                    muscles("Pomocnicze", .secondary)
                }
                .forgeCard()

                StrengthProgressCard(slug: exercise.slug, kind: exercise.kind, bodyweightFraction: exercise.bodyweightFraction, range: .all)
                if let insight = agent.strength(of: exercise.slug) { InsightRow(insight: insight, allowsAnswer: false).forgeCard() }

                if !exercise.instructions.isEmpty {
                    VStack(alignment: .leading, spacing: Space.m) {
                        SectionTitle(title: "Technika")
                        ForEach(Array(exercise.instructions.enumerated()), id: \.offset) { n, step in
                            HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                                Text("\(n + 1)").font(.headline).foregroundStyle(Color.forgeAccentText)
                                Text(step)
                            }
                        }
                    }
                    .forgeCard()
                }
                if !history.isEmpty {
                    VStack(alignment: .leading, spacing: Space.m) {
                        SectionTitle(title: "Historia", detail: Plural.workouts(history.count))
                        ForEach(history.prefix(10), id: \.id) { entry in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.date.formatted(.dateTime.day().month().year())).font(.subheadline.weight(.medium))
                                Text(entry.sets.map { settings.describe($0, kind: entry.kind) }.joined(separator: ", "))
                                    .font(.subheadline).monospacedDigit().foregroundStyle(Color.forgeSecondary)
                            }
                        }
                    }
                    .forgeCard()
                }
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .task { if agent.snapshot == nil { await agent.refresh() } }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(exercise.isFavorite ? "Usuń z ulubionych" : "Dodaj do ulubionych", systemImage: exercise.isFavorite ? "star.fill" : "star") {
                    exercise.isFavorite.toggle()
                    store.save()
                }
            }
            if exercise.isCustom {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Edytuj", systemImage: "pencil") { isEditing = true }
                        Button("Usuń z listy", systemImage: "trash", role: .destructive) { confirmsArchive = true }
                    } label: { Label("Opcje ćwiczenia", systemImage: "ellipsis") }
                }
            }
        }
        .sheet(isPresented: $isEditing, onDismiss: { store.rebuildHistory() }) { ExerciseEditor(exercise: exercise) }
        .confirmationDialog("Usunąć ćwiczenie z listy?", isPresented: $confirmsArchive, titleVisibility: .visible) {
            Button("Usuń", role: .destructive) {
                exercise.isArchived = true
                store.save()
                dismiss()
            }
        } message: { Text("Zapisane treningi z tym ćwiczeniem zostaną.") }
    }

    @ViewBuilder private func muscles(_ title: String, _ role: MuscleRole) -> some View {
        let names = exercise.muscleNames(role)
        if !names.isEmpty {
            Text(title).font(.forgeLabel).foregroundStyle(role == .primary ? Color.forgeAccentText : Color.forgeSecondary)
            Text(names)
        }
    }
}

/// Chart of one exercise. The metric picker only offers metrics that fit the exercise, so values with
/// different units never share a chart.
struct StrengthProgressCard: View {
    let slug: String
    let kind: ExerciseKind
    let bodyweightFraction: Double
    let range: TimeRange
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @State private var choice: StrengthMetric?
    @State private var chosenVariant: String?

    /// Machines used for this exercise, latest first.
    private var variants: [String] {
        var seen = Set<String>()
        return store.sessions.flatMap(\.exercises).filter { $0.exerciseID == slug && seen.insert($0.variant).inserted }.map(\.variant)
    }

    var body: some View {
        let variants = variants
        let variant = chosenVariant ?? variants.first ?? ""
        let metrics = kind.metrics(bodyweightFraction: bodyweightFraction)
        let metric = choice.flatMap { metrics.contains($0) ? $0 : nil } ?? metrics[0]
        let points = StrengthAnalytics.progression(metric, exerciseID: slug, variant: variant, sessions: store.sessions(from: range.start(from: .now)))
        VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                SectionTitle(title: "Postęp")
                if metrics.count > 1 {
                    Picker("Miara", selection: Binding(get: { metric }, set: { choice = $0 })) {
                        ForEach(metrics) { Text($0.title).tag($0) }
                    }
                    .tint(Color.forgeAccentText)
                }
            }
            if variants.count > 1 {
                Picker("Maszyna", selection: Binding(get: { variant }, set: { chosenVariant = $0 })) { ForEach(variants, id: \.self) { Text($0.isEmpty ? "Bez nazwy maszyny" : $0).tag($0) } }
                    .tint(Color.forgeAccentText)
            }
            if points.isEmpty {
                Text(metric == .estimatedOneRepMax ? "Szacowany 1RM pojawi się po serii od 1 do \(StrengthAnalytics.maxRepsForOneRepMax) powtórzeń."
                    : "Brak danych z tego okresu.")
                    .font(.subheadline).foregroundStyle(Color.forgeSecondary)
            } else {
                TrendChart(samples: points.map { Sample(date: $0.date, value: settings.display($0.value, metric: metric)) }, format: { text($0, metric) })
                if let first = points.first, let last = points.last, points.count > 1 {
                    let change = last.value - first.value
                    Text("Zmiana w tym okresie: \(change < 0 ? "−" : "+")\(settings.text(abs(change), metric: metric))")
                        .font(.footnote).foregroundStyle(Color.forgeSecondary)
                }
            }
        }
        .forgeCard()
    }

    /// Chart values are already in display units.
    private func text(_ value: Double, _ metric: StrengthMetric) -> String {
        settings.text(metric.unit == .weight ? settings.values.weightUnit.toKg(value) : value, metric: metric)
    }
}
