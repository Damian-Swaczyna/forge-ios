import SwiftUI
import SwiftData
import ForgeCore

struct ExerciseDetailView: View {
    @Bindable var exercise: Exercise
    /// The exercise in the running workout that this page was opened from.
    var item: WorkoutExercise?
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

    /// What the machine on the stage is loaded with. Read from the workout, so a changed weight shows at once.
    private var load: ShownLoad? {
        guard [.weighted, .bodyweight, .assisted].contains(exercise.kind) else { return nil }
        return item.flatMap { ShownLoad.current(in: $0.orderedSets.map(\.record)) } ?? history.first.flatMap { ShownLoad.last(in: $0.sets) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(exercise.name).font(.forgeScreen)
                    if let english = ExerciseFinder.englishNames[exercise.slug] { Text(english).foregroundStyle(Color.forgeSecondary) }
                    Text("\(exercise.category.title) · \(exercise.equipment.title) · \(exercise.difficulty.title)")
                        .font(.subheadline).foregroundStyle(Color.forgeSecondary)
                }
                if LiftGoal.fits(exercise.kind), !history.isEmpty { LiftGoalCard(slug: exercise.slug, kind: exercise.kind) }
                if let data = exercise.imageData, let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFit().clipShape(.rect(cornerRadius: Space.radius)).accessibilityLabel("Zdjęcie ćwiczenia")
                }
                ExerciseAnimation(slug: exercise.slug, intensities: settings.highlighter.byRole(exercise.involvements), load: load, kind: exercise.kind)
                VStack(alignment: .leading, spacing: Space.s) {
                    muscles("Główne", .primary)
                    muscles("Pomocnicze", .secondary)
                }
                .forgeCard()

                StrengthProgressCard(slug: exercise.slug, kind: exercise.kind, bodyweightFraction: exercise.bodyweightFraction, range: .all)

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

/// A weight to reach, how much is missing, and when it comes at the present pace.
private struct LiftGoalCard: View {
    let slug: String
    let kind: ExerciseKind
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @State private var asks = false
    @State private var text = ""

    var body: some View {
        let unit = settings.values.weightUnit
        Group {
            if let goal = store.liftGoal(for: slug, kind: kind) {
                VStack(alignment: .leading, spacing: Space.m) {
                    HStack {
                        Text("Cel").font(.forgeTitle).accessibilityAddTraits(.isHeader)
                        Spacer()
                        Button("Zmień") { ask(goal.goalKg) }.font(.subheadline.weight(.semibold)).tint(Color.forgeAccentText).frame(minHeight: 44)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                        Text(NumberText.short(unit.fromKg(goal.currentKg), decimals: 2)).font(.forgeHero)
                        Text("/ \(settings.weight(goal.goalKg, decimals: 2))").font(.forgeNumber).foregroundStyle(Color.forgeSecondary)
                    }
                    .monospacedDigit()
                    ProgressBar(value: goal.level)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(goal.isReached ? "Cel osiągnięty" : "Brakuje \(settings.weight(goal.missingKg, decimals: 2))").font(.subheadline.weight(.semibold)).foregroundStyle(Color.forgeAccentText)
                        Text(pace(goal)).font(.footnote).foregroundStyle(Color.forgeSecondary)
                    }
                }
                .forgeCard()
                .accessibilityIdentifier("liftGoal")
            } else {
                Button { ask(nil) } label: { Label("Ustaw cel", systemImage: "target") }.buttonStyle(.forgeSecondary).accessibilityIdentifier("setLiftGoal")
            }
        }
        .alert("Cel w tym ćwiczeniu", isPresented: $asks) {
            TextField("Na przykład 80", text: $text).keyboardType(.decimalPad)
            Button("Zapisz") { if let value = NumberText.parse(text), value > 0, value <= 1000 { store.setLiftGoal(unit.toKg(value), for: slug, kind: kind) } }
            if store.liftGoal(for: slug, kind: kind) != nil { Button("Usuń cel", role: .destructive) { store.setLiftGoal(nil, for: slug, kind: kind) }.foregroundStyle(Color.forgeDanger) }
            Button("Anuluj", role: .cancel) {}
        } message: { Text(kind == .bodyweight ? "Ile \(unit.rawValue) dodatkowego ciężaru chcesz podnosić?" : "Ile \(unit.rawValue) chcesz podnosić w serii roboczej?") }
    }

    private func ask(_ kg: Double?) {
        text = kg.map { NumberText.short(settings.values.weightUnit.fromKg($0), decimals: 2) } ?? ""
        asks = true
    }
    private func pace(_ goal: LiftGoal) -> String {
        let from = "Liczone z ostatnich treningów (\(goal.workouts)), od \(settings.weight(goal.startKg, decimals: 2))."
        if goal.isReached { return "Możesz ustawić wyższy." }
        guard let date = goal.expected else { return "Data pojawi się, gdy ciężar będzie rósł przez co najmniej 4 treningi w ciągu 3 tygodni." }
        let parts = Calendar.current.dateComponents([.day, .month, .year], from: date)
        let months = ["stycznia", "lutego", "marca", "kwietnia", "maja", "czerwca", "lipca", "sierpnia", "września", "października", "listopada", "grudnia"]
        let when = switch parts.day ?? 1 { case ...10: "na początku"; case ...20: "w połowie"; default: "pod koniec" }
        return "W tym tempie \(when) \(months[((parts.month ?? 1) - 1) % 12]) \(String(parts.year ?? 0)). \(from)"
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
    @State private var chosenWeight: Double?

    /// Machines used for this exercise, latest first.
    private var variants: [String] {
        var seen = Set<String>()
        return store.sessions.flatMap(\.exercises).filter { $0.exerciseID == slug && seen.insert($0.variant).inserted }.map(\.variant)
    }

    var body: some View {
        let variants = variants
        let variant = chosenVariant ?? variants.first ?? ""
        let sessions = store.sessions(from: range.start(from: .now))
        let metrics = kind.metrics(bodyweightFraction: bodyweightFraction)
        // With a goal the chart opens with the weights it is about.
        let goal = LiftGoal.fits(kind) ? settings.values.liftGoals[WeightSteps.key(slug, variant)] : nil
        let metric = choice.flatMap { metrics.contains($0) ? $0 : nil } ?? (goal != nil && metrics.contains(.heaviestSet) ? .heaviestSet : nil) ?? StrengthAnalytics.suggestedMetric(kind: kind, bodyweightFraction: bodyweightFraction, exerciseID: slug, variant: variant, sessions: sessions)
        let weights = metric == .repsAtWeight ? StrengthAnalytics.repsAtWeights(exerciseID: slug, variant: variant, sessions: sessions) : []
        let series = weights.first { $0.weightKg == chosenWeight } ?? weights.first
        let points = metric == .repsAtWeight ? series?.points ?? [] : StrengthAnalytics.progression(metric, exerciseID: slug, variant: variant, sessions: sessions)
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
            if weights.count > 1, let series { weightPicker(weights, series) }
            if points.isEmpty {
                Text(metric == .estimatedOneRepMax ? "Szacowany 1RM pojawi się po serii od 1 do \(StrengthAnalytics.maxRepsForOneRepMax) powtórzeń. Przy dłuższych seriach wybierz „Powtórzenia przy ciężarze”."
                    : "Brak danych z tego okresu.")
                    .font(.subheadline).foregroundStyle(Color.forgeSecondary)
            } else {
                TrendChart(samples: points.map { Sample(date: $0.date, value: settings.display($0.value, metric: metric)) },
                           goal: metric == .heaviestSet ? goal.map { settings.display($0, metric: metric) } : nil, previous: previous(metric, variant), marksRecords: true, format: { text($0, metric) })
                if let first = points.first, let last = points.last, points.count > 1 {
                    let change = last.value - first.value
                    Text("\(prefix(series))Zmiana w tym okresie: \(change < 0 ? "−" : "+")\(settings.text(abs(change), metric: metric))")
                        .font(.footnote).foregroundStyle(Color.forgeSecondary)
                } else {
                    Text(prefix(series) + "To jeden wynik. Zmianę zobaczysz po kolejnym.")
                        .font(.footnote).foregroundStyle(Color.forgeSecondary)
                }
                if let note = note(metric, variant, sessions) { Text(note).font(.footnote).foregroundStyle(Color.forgeSecondary) }
            }
            if !sessions.isEmpty { Text(comparison(variant)).font(.subheadline).accessibilityIdentifier("lastComparison") }
            if let progress = store.progress(of: slug, variant: variant) { ProgressVerdict(progress: progress) }
            StallLink(slug: slug, variant: variant)
        }
        .forgeCard()
    }

    /// The same number in the time before the chosen one.
    private func previous(_ metric: StrengthMetric, _ variant: String) -> [Sample] {
        guard metric != .repsAtWeight, range != .all else { return [] }
        return range.previous(of: StrengthAnalytics.progression(metric, exerciseID: slug, variant: variant, sessions: store.sessions).map { Sample(date: $0.date, value: settings.display($0.value, metric: metric)) })
    }
    private func weightPicker(_ weights: [WeightSeries], _ series: WeightSeries) -> some View {
        Picker("Ciężar", selection: Binding(get: { series.weightKg }, set: { chosenWeight = $0 })) {
            ForEach(weights) { item in Text("\(settings.weight(item.weightKg, decimals: 2)), \(Plural.workouts(item.points.count))").tag(item.weightKg) }
        }
        .tint(Color.forgeAccentText)
    }
    private func prefix(_ series: WeightSeries?) -> String {
        guard let series else { return "" }
        return "Przy \(settings.weight(series.weightKg, decimals: 2)). "
    }
    /// Tells an estimate from a real result.
    private func note(_ metric: StrengthMetric, _ variant: String, _ sessions: [SessionRecord]) -> String? {
        let limit = StrengthAnalytics.maxRepsForOneRepMax
        switch metric {
        case .estimatedOneRepMax:
            let left = StrengthAnalytics.workoutsWithoutEstimate(exerciseID: slug, variant: variant, sessions: sessions)
            let text = "To szacunek ze wzoru, liczony z serii do \(limit) powtórzeń, a nie zmierzony wynik."
            return left == 0 ? text : text + " Pomija \(Plural.workouts(left)) z samymi dłuższymi seriami. Zobaczysz je w „Powtórzenia przy ciężarze”."
        case .repsAtWeight: return "To rzeczywiste wyniki, bez wzoru."
        default: return nil
        }
    }

    /// What was really done in the last two workouts, whatever the chart shows.
    private func comparison(_ variant: String) -> String { compared(variant).replacing("powt..", with: "powt.") }
    private func compared(_ variant: String) -> String {
        guard let last = StrengthAnalytics.lastChange(exerciseID: slug, variant: variant, sessions: store.sessions) else {
            return "Za mało danych do porównania. Potrzeba dwóch treningów z tym ćwiczeniem na tej samej maszynie."
        }
        let change = "\(settings.describe(last.old, kind: last.kind)) → \(settings.describe(last.new, kind: last.kind))"
        guard last.kind.usesReps else {
            return switch last.result {
            case .better: "Lepiej niż poprzednio: \(change)."
            case .same: "Tak samo jak poprzednio: \(settings.describe(last.new, kind: last.kind))."
            case .worse: "Mniej niż poprzednio: \(change)."
            case .unclear: "Nie da się wprost porównać, bo czas i dystans zmieniły się w różne strony: \(change)."
            }
        }
        return switch last.result {
        case .better: "Najcięższa seria lepsza niż poprzednio: \(change)."
        case .same: "Najcięższa seria taka sama jak poprzednio: \(settings.describe(last.new, kind: last.kind))."
        case .worse: "Najcięższa seria słabsza niż poprzednio: \(change)."
        case .unclear: "Najcięższych serii nie da się wprost porównać, bo ciężar i powtórzenia zmieniły się w różne strony: \(change)."
        }
    }

    /// Chart values are already in display units.
    private func text(_ value: Double, _ metric: StrengthMetric) -> String {
        settings.text(displayed: value, metric: metric)
    }
}

/// Whether the last workouts got better, in what, and what to do next.
private struct ProgressVerdict: View {
    let progress: ExerciseProgress
    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                Image(systemName: icon).foregroundStyle(tint).accessibilityHidden(true)
                Text(progress.verdict.title).font(.headline).foregroundStyle(tint)
                if let isStable = progress.isStable { Text(isStable ? "stabilny" : "jeszcze niestabilny").font(.footnote).foregroundStyle(Color.forgeSecondary) }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("progressVerdict")
            Text(progress.summary).font(.subheadline)
            VStack(alignment: .leading, spacing: 2) {
                Text(progress.advice.title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.forgeAccentText)
                Text(progress.adviceText).font(.subheadline)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("progressAdvice")
            ForEach(progress.notes, id: \.self) { Text($0).font(.footnote).foregroundStyle(Color.forgeSecondary) }
        }
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.forgeRaised, in: .rect(cornerRadius: Space.smallRadius))
    }
    private var icon: String {
        switch progress.verdict {
        case .progress: "arrow.up.right"
        case .drop: "arrow.down.right"
        case .stagnation, .steady: "equal"
        case .mixed: "arrow.up.arrow.down"
        case .tooLittle, .paused: "clock"
        }
    }
    private var tint: Color { progress.verdict == .progress ? .forgeAccentText : progress.verdict == .drop || progress.verdict == .stagnation ? .forgeWarning : .forgeText }
}
