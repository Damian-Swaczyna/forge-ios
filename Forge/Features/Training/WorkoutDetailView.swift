import SwiftUI
import SwiftData
import ForgeCore

/// A finished workout with its own muscle map. Also shown as the summary right after finishing.
struct WorkoutDetailView: View {
    let workout: Workout
    var isSummary = false
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Environment(HealthSync.self) private var health
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \PersonalRecord.date, order: .reverse) private var allRecords: [PersonalRecord]
    @State private var selected: MuscleGroup?
    @State private var isEditing = false
    @State private var confirmsDelete = false
    @State private var isLit = false
    @State private var scanStart: Date?
    /// Off for a moment in the summary, so that the digits roll to the sums while the muscles light up.
    @State private var isCounted = true
    private let effects = LightEffects()
    @State private var showsModel = false
    @State private var addedDay: String?
    @State private var isSharing = false

    var body: some View {
        // Same snapshot as the analytics use, so the numbers always agree with the charts.
        let record = store.record(for: workout)
        let loads = MuscleAnalytics.loads([record], weighting: settings.values.weighting)
        let totals = StrengthAnalytics.totals(record)
        let records = allRecords.filter { $0.workoutID == workout.id }
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                VStack(alignment: .leading, spacing: Space.xs) {
                    if isSummary { Text("Trening zapisany").font(.forgeLabel).foregroundStyle(Color.forgeAccentText) }
                    Text(workout.name).font(.forgeScreen)
                    Text(workout.startedAt.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute()))
                        .font(.subheadline).foregroundStyle(Color.forgeSecondary)
                }

                VStack(spacing: Space.m) {
                    MuscleStage(intensities: isLit ? settings.highlighter.byRole(loads) : [:], selected: selected, height: 420, scanStart: scanStart, onOpenModel: { showsModel = true }) { selected = $0 }
                    MuscleLegend()
                }
                .task {
                    guard !isLit else { return }
                    guard isSummary, effects.scansMuscles else { return withAnimation(Motion.muscles.delay(0.2)) { isLit = true } }
                    isCounted = false
                    // The screen first has to slide in.
                    try? await Task.sleep(for: .seconds(0.35))
                    (isLit, scanStart) = (true, .now)
                    isCounted = true
                    try? await Task.sleep(for: .seconds(ScanTiming.total))
                    scanStart = nil
                }

                if totals.setsWithoutLoad > 0 {
                    Text("Objętość nie obejmuje \(Plural.sets(totals.setsWithoutLoad)) z masą ciała, bo FORGE nie zna Twojej wagi z tego dnia. Dodasz ją w Postępach.")
                        .font(.footnote).foregroundStyle(Color.forgeSecondary)
                }
                VStack(alignment: .leading, spacing: Space.l) {
                    HStack(alignment: .firstTextBaseline) {
                        StatTile(label: "czas", value: NumberText.duration(Int(workout.duration)))
                        StatTile(label: "objętość", value: settings.volume(isCounted ? totals.volumeKg : 0))
                    }
                    HStack(alignment: .firstTextBaseline) {
                        StatTile(label: "serie", value: "\(isCounted ? totals.sets : 0)")
                        StatTile(label: "powtórzenia", value: "\(isCounted ? totals.reps : 0)")
                    }
                    if totals.cardioSeconds > 0 {
                        HStack(alignment: .firstTextBaseline) {
                            StatTile(label: "cardio", value: NumberText.duration(totals.cardioSeconds))
                            if totals.cardioMeters > 0 { StatTile(label: "dystans", value: settings.distance(totals.cardioMeters)) }
                        }
                    }
                }
                .forgeCard()

                if !records.isEmpty { NewRecordsCard(records: records, isLit: isSummary && effects.celebrates) }
                // The goal of the week comes after what was done in the workout itself.
                if isSummary, [record].towardGoal.count > 0 { WeekGoalCard() }

                if isSummary { Button { isSharing = true } label: { Label("Obrazek z treningu", systemImage: "square.and.arrow.up") }.buttonStyle(.forgeSecondary).accessibilityIdentifier("sharePicture") }

                PlanResultCard(session: record)
                AdjustmentCard(session: record)

                SessionReviewCard(review: SessionReview(record, history: store.sessions))

                if record.id == store.sessions.first?.id { CoachCard(session: record) }

                SessionHealthCard(workout: workout)

                ForEach(Array(record.exercises.enumerated()), id: \.offset) { index, exercise in
                    VStack(alignment: .leading, spacing: Space.s) {
                        Text(exercise.name).font(.headline)
                        if !exercise.variant.isEmpty { Text(exercise.variant).font(.footnote).foregroundStyle(Color.forgeSecondary) }
                        ForEach(Array(exercise.sets.enumerated()), id: \.offset) { n, set in
                            HStack {
                                Text(set.isWarmup ? "Rozgrzewka" : "Seria \(exercise.sets.prefix(n).count { !$0.isWarmup } + 1)").foregroundStyle(Color.forgeSecondary)
                                Spacer()
                                if let rpe = set.rpe { Text("RPE \(NumberText.short(rpe))").foregroundStyle(Color.forgeSecondary) }
                                Text(settings.describe(set, kind: exercise.kind)).fontWeight(.medium).monospacedDigit()
                            }
                            .font(.subheadline)
                        }
                        if let max = StrengthAnalytics.best(.estimatedOneRepMax, exercise, bodyweightKg: record.bodyweightKg), exercise.kind == .weighted {
                            Text("Szacowany 1RM: \(settings.weight(max))").font(.footnote).foregroundStyle(Color.forgeSecondary)
                        }
                        let notes = workout.orderedItems.indices.contains(index) ? workout.orderedItems[index].notes : ""
                        if !notes.isEmpty { Text(notes).font(.footnote).foregroundStyle(Color.forgeSecondary) }
                    }
                    .forgeCard()
                }
                if !workout.notes.isEmpty {
                    VStack(alignment: .leading, spacing: Space.s) {
                        SectionTitle(title: "Notatki")
                        Text(workout.notes).foregroundStyle(Color.forgeSecondary)
                    }
                    .forgeCard()
                }
                if !isSummary {
                    Button {
                        store.repeatWorkout(workout)
                        router.openWorkout()
                    } label: { Label("Powtórz ten trening", systemImage: "arrow.clockwise") }
                        .buttonStyle(.forgePrimary)
                        .disabled(store.active != nil)
                }
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !isSummary {
                Menu {
                    Button("Obrazek z treningu", systemImage: "square.and.arrow.up") { isSharing = true }
                    Button("Edytuj", systemImage: "pencil") { isEditing = true }
                    Button("Dodaj do planu jako dzień", systemImage: "calendar.badge.plus") { addedDay = store.addToPlan(workout)?.name }
                    Button("Usuń trening", systemImage: "trash", role: .destructive) { confirmsDelete = true }
                } label: { Label("Opcje treningu", systemImage: "ellipsis") }
            }
        }
        .confirmationDialog("Usunąć ten trening?", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("Usuń", role: .destructive) {
                dismiss()
                store.delete(workout)
            }
        } message: { Text("Rekordy i wykresy zostaną przeliczone.") }
        .alert("Dodano do planu", isPresented: Binding(get: { addedDay != nil }, set: { if !$0 { addedDay = nil } })) {
            Button("OK") {}
        } message: { Text("Dzień „\(addedDay ?? "")” znajdziesz w Trening → Plan treningowy. Możesz tam zmienić nazwę, serie i powtórzenia.") }
        .sheet(isPresented: $isEditing, onDismiss: health.reconcile) { WorkoutEditSheet(workout: workout) { isEditing = false } }
        .sheet(isPresented: $isSharing) { SharePictureView(workout: workout, session: record, records: records.count) }
        .fullScreenCover(isPresented: $showsModel) {
            MuscleModelView(title: workout.name, intensities: settings.highlighter.byRole(loads), loads: loads, sessions: [record], scopeTitle: "W tym treningu")
        }
        .sheet(item: $selected) { MuscleDetailSheet(muscle: $0, scope: [record], scopeTitle: "W tym treningu") }
    }
}

/// Each exercise against its last time, and how the repetitions held up.
private struct SessionReviewCard: View {
    let review: SessionReview
    @Environment(AppSettings.self) private var settings

    var body: some View {
        let compared = review.items.filter { $0.change != nil }, tired = review.items.filter { $0.fatigue != nil }
        if !compared.isEmpty {
            VStack(alignment: .leading, spacing: Space.m) {
                SectionTitle(title: "Od ostatniego razu")
                Text(summary).font(.subheadline.weight(.semibold)).foregroundStyle(Color.forgeAccentText).accessibilityIdentifier("reviewSummary")
                ForEach(compared) { item in if let change = item.change { row(item, change) } }
            }
            .forgeCard()
        }
        if !tired.isEmpty {
            VStack(alignment: .leading, spacing: Space.m) {
                SectionTitle(title: "Zmęczenie w seriach", detail: "ten sam ciężar")
                ForEach(tired) { item in if let fatigue = item.fatigue { row(item, fatigue) } }
            }
            .forgeCard()
        }
    }

    private var summary: String {
        let parts = [(review.count(.better), "lepiej"), (review.count(.same), "tak samo"), (review.count(.worse), "słabiej"), (review.count(.unclear), "inaczej"), (review.firstTimes, "pierwszy raz")]
        return "Ćwiczenia: " + parts.filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }.joined(separator: ", ")
    }

    private func row(_ item: SessionReview.Item, _ change: StrengthAnalytics.LastChange) -> some View {
        let (icon, word) = switch change.result {
        case .better: ("arrow.up", "lepiej")
        case .same: ("equal", "tak samo")
        case .worse: ("arrow.down", "słabiej")
        case .unclear: ("arrow.up.arrow.down", "inaczej")
        }
        return HStack(spacing: Space.m) {
            Image(systemName: icon).font(.subheadline.bold()).frame(width: 24)
                .foregroundStyle(change.result == .better ? Color.forgeAccentText : Color.forgeSecondary).accessibilityLabel(word)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.subheadline.weight(.medium))
                Text(change.result == .same ? settings.describe(change.new, kind: change.kind) : "\(settings.describe(change.old, kind: change.kind)) → \(settings.describe(change.new, kind: change.kind))")
                    .font(.footnote).monospacedDigit().foregroundStyle(Color.forgeSecondary)
            }
            Spacer()
            Text(difference(change)).font(.subheadline.weight(.semibold)).monospacedDigit().multilineTextAlignment(.trailing)
                .foregroundStyle(change.result == .better ? Color.forgeAccentText : Color.forgeSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    /// "+2,5 kg", "−2 powt.", "+5 kg, −3 powt."
    private func difference(_ change: StrengthAnalytics.LastChange) -> String {
        func signed(_ value: Double, _ text: String) -> String { "\(value < 0 ? "−" : "+")\(text)" }
        guard change.result != .same else { return "bez zmian" }
        var parts: [String] = []
        if change.kind.usesReps {
            let kg = change.new.weightKg - change.old.weightKg, reps = change.new.reps - change.old.reps
            if abs(kg) >= 0.01 { parts.append(signed(kg, settings.weight(abs(kg), decimals: 2))) }
            if reps != 0 { parts.append(signed(Double(reps), "\(abs(reps)) powt.")) }
        } else {
            let seconds = change.new.seconds - change.old.seconds
            if seconds != 0 { parts.append(signed(Double(seconds), NumberText.duration(abs(seconds)))) }
        }
        return parts.joined(separator: "\n")
    }

    private func row(_ item: SessionReview.Item, _ fatigue: SessionReview.Fatigue) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.name).font(.subheadline.weight(.medium))
                Spacer()
                Text(fatigue.drop < 0.005 ? "bez spadku" : "−\(Int((fatigue.drop * 100).rounded()))%").font(.subheadline.weight(.semibold)).monospacedDigit()
            }
            Text("Powtórzenia: \(fatigue.reps.map(String.init).joined(separator: ", "))" + (fatigue.restSeconds.map { ". Przerwa \(NumberText.duration($0))" } ?? "")).font(.footnote).monospacedDigit().foregroundStyle(Color.forgeSecondary)
            if let rest = fatigue.suggestedRest {
                Text("Spróbuj przerwy \(NumberText.duration(rest)), żeby utrzymać powtórzenia.").font(.footnote).foregroundStyle(Color.forgeAccentText)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Corrects a finished workout. Sets with a result but without a tick would vanish on saving, so it asks first.
struct WorkoutEditSheet: View {
    let workout: Workout
    /// A past workout that is being entered. It can still be given up.
    var isNew = false
    /// Called with the workout still in the database, because the sheet shows it until it has gone.
    var onDiscard: () -> Void = {}
    let onDone: () -> Void
    @Environment(WorkoutStore.self) private var store
    @State private var asks = false
    @State private var confirmsDiscard = false

    var body: some View {
        let open = WorkoutStore.unticked(workout).count
        NavigationStack {
            WorkoutEditor(workout: workout)
                .toolbar {
                    if isNew {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Anuluj") { if workout.orderedItems.isEmpty { discard() } else { confirmsDiscard = true } }
                                .confirmationDialog("Odrzucić ten trening?", isPresented: $confirmsDiscard, titleVisibility: .visible) { Button("Odrzuć", role: .destructive, action: discard) }
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Gotowe") {
                            hideKeyboard()
                            if isNew, !workout.hasCompletedSets, WorkoutStore.unticked(workout).isEmpty { return discard() }
                            if WorkoutStore.unticked(workout).isEmpty { finish() } else { asks = true }
                        }
                    }
                }
                .confirmationDialog("\(Plural.sets(open)) bez odhaczenia", isPresented: $asks, titleVisibility: .visible) {
                    Button("Odhacz i zapisz") {
                        store.tickAll(workout)
                        finish()
                    }
                    Button("Usuń nieodhaczone", role: .destructive, action: finish)
                    Button("Wróć", role: .cancel) {}
                } message: { Text("Do historii trafiają tylko odhaczone serie.") }
        }
        .tint(Color.forgeAccentText)
        .interactiveDismissDisabled()
    }
    private func discard() {
        onDiscard()
        onDone()
    }
    private func finish() {
        store.commitEdits(workout)
        onDone()
    }
}

/// What the finished workout means for the week. The ring moves on by this one.
private struct WeekGoalCard: View {
    @Query private var profiles: [UserProfile]
    @Environment(WorkoutStore.self) private var store
    @State private var light = 0
    @State private var counted = false
    private let effects = LightEffects()

    private var goal: Int { profiles.first?.weeklyWorkoutGoal ?? 3 }

    var body: some View {
        let goal = goal
        let count = store.sessions(from: Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start).towardGoal.count
        let shown = counted || !effects.isOn ? count : max(0, count - 1)
        HStack(spacing: Space.l) {
            GaugeRing(value: Double(shown) / Double(max(1, goal)), width: 6, ticks: 40, light: light) {
                Text("\(shown)/\(goal)").font(.forgeNumber).monospacedDigit().contentTransition(.numericText(value: Double(shown))).lineLimit(1).minimumScaleFactor(0.5)
            }
            .frame(width: 92, height: 92)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Space.xs) {
                Text("Cel tygodnia").font(.forgeTitle)
                Text(count >= goal ? "Osiągnięty. \(Plural.workouts(count)) w tym tygodniu." : "Jeszcze \(Plural.workouts(goal - count)) w tym tygodniu.")
                    .font(.subheadline).foregroundStyle(Color.forgeSecondary)
            }
            Spacer(minLength: 0)
        }
        .forgeCard(count >= goal ? .achievement : .standard)
        .accessibilityElement(children: .combine)
        .onScrollVisibilityChange(threshold: 0.6) { isVisible in
            guard isVisible, !counted else { return }
            Task {
                try? await Task.sleep(for: .seconds(0.5))
                withAnimation(Motion.change) { counted = true }
                if count == goal {
                    Haptics.goal()
                    if effects.celebrates { light += 1 }
                }
            }
        }
    }
}

/// The records of the workout that has just ended. When the card comes into view, they are set one after another.
private struct NewRecordsCard: View {
    let records: [PersonalRecord]
    let isLit: Bool
    @State private var didPlay = false
    @State private var landed: [UUID: Int] = [:]
    @State private var old: Set<UUID> = []
    @State private var charging: [UUID: Int] = [:]
    @State private var frame = FramePulse()
    @State private var closed = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionTitle(title: "Nowe rekordy")
            ForEach(records) { record in
                RecordRow(record: record, showsOldValue: old.contains(record.id), charging: charging[record.id] ?? 0, landed: landed[record.id] ?? 0)
            }
        }
        .forgeCard(.achievement)
        .overlay { LightFrame(pulse: frame) }
        .overlay { OneShot(trigger: closed, duration: 1.1, delay: 0.3) { Embers(progress: $0, points: [0.12, 0.35, 0.6, 0.86].map { UnitPoint(x: $0, y: 0.95) }, rise: 110) } }
        .lightPop(closed, scale: 1.018, delay: 0.3)
        .onScrollVisibilityChange(threshold: 0.4) { isVisible in
            guard isVisible, isLit, !didPlay else { return }
            didPlay = true
            Task { await play() }
        }
    }

    private func play() async {
        // Many records together take no longer than about four seconds.
        let pause = min(0.2, max(0, 4 / Double(records.count) - 0.56))
        old = Set(records.map(\.id))
        try? await Task.sleep(for: .seconds(0.2))
        for (n, record) in records.enumerated() {
            charging[record.id, default: 0] += 1
            withAnimation(.snappy(duration: Motion.record)) { _ = old.remove(record.id) }
            try? await Task.sleep(for: .seconds(0.56))
            landed[record.id, default: 0] += 1
            // One for each record, but many at once would only buzz.
            if n < 3 { Haptics.record() }
            frame.draw(from: Double(n) / Double(records.count), to: Double(n + 1) / Double(records.count))
            if n == records.count - 1 { closed += 1 }
            try? await Task.sleep(for: .seconds(pause))
        }
    }
}

struct RecordRow: View {
    let record: PersonalRecord
    var showsDate = false
    /// Shows the value before the record. When this turns off inside an animation, the digits roll to the new one.
    var showsOldValue = false
    var charging = 0
    var landed = 0
    @Environment(AppSettings.self) private var settings
    var body: some View {
        let value = showsOldValue ? record.previousValue : record.value
        HStack(spacing: Space.m) {
            Image(systemName: "trophy.fill").foregroundStyle(Color.forgeAccentText).accessibilityHidden(true)
                .lightPop(landed, scale: 1.7)
                .overlay { Sparks(trigger: charging, count: 16, radius: 38, duration: 0.56, path: .inward) }
                .overlay { Sparks(trigger: landed, count: 18, radius: 58, hasRing: true) }
            VStack(alignment: .leading, spacing: 2) {
                Text(record.exerciseName).font(.subheadline.weight(.medium))
                Text(showsDate ? "\(record.metric.title), \(record.date.formatted(.dateTime.day().month()))" : record.metric.title)
                    .font(.footnote).foregroundStyle(Color.forgeSecondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(settings.text(value, metric: record.metric)).font(.headline).monospacedDigit()
                    .contentTransition(.numericText(value: value))
                    .lightPop(landed, scale: 1.4, anchor: .trailing)
                Text("+\(settings.text(record.value - record.previousValue, metric: record.metric))")
                    .font(.footnote).monospacedDigit().foregroundStyle(Color.forgeAccentText)
                    .opacity(showsOldValue ? 0 : 1)
            }
        }
        .background { LightSweep(trigger: landed, strength: 0.4).padding(.horizontal, -Space.s).padding(.vertical, -6) }
        .accessibilityElement(children: .combine)
    }
}
