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
    private let effects = LightEffects()
    @State private var showsModel = false
    @State private var addedDay: String?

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
                    Text(workout.name).font(.title.bold())
                    Text(workout.startedAt.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute()))
                        .font(.subheadline).foregroundStyle(Color.forgeSecondary)
                }

                VStack(spacing: Space.m) {
                    MuscleStage(intensities: isLit ? settings.highlighter.byRole(loads) : [:], selected: selected, height: 420, scanStart: scanStart, onOpenModel: { showsModel = true }) { selected = $0 }
                    MuscleLegend()
                }
                .task {
                    guard !isLit else { return }
                    guard isSummary, effects.isOn else { return withAnimation(.easeInOut(duration: 0.8).delay(0.2)) { isLit = true } }
                    // The screen first has to slide in.
                    try? await Task.sleep(for: .seconds(0.35))
                    (isLit, scanStart) = (true, .now)
                    try? await Task.sleep(for: .seconds(ScanTiming.total))
                    scanStart = nil
                }

                if totals.setsWithoutLoad > 0 {
                    Text("Objętość nie obejmuje \(Plural.sets(totals.setsWithoutLoad)) z masą ciała, bo FORGE nie zna Twojej wagi z tego dnia. Dodasz ją w Postępach.")
                        .font(.footnote).foregroundStyle(Color.forgeSecondary)
                }
                Grid(horizontalSpacing: Space.l, verticalSpacing: Space.l) {
                    GridRow {
                        StatTile(label: "czas", value: NumberText.duration(Int(workout.duration)))
                        StatTile(label: "objętość", value: settings.volume(totals.volumeKg))
                    }
                    GridRow {
                        StatTile(label: "serie", value: "\(totals.sets)")
                        StatTile(label: "powtórzenia", value: "\(totals.reps)")
                    }
                    if totals.cardioSeconds > 0 {
                        GridRow {
                            StatTile(label: "cardio", value: NumberText.duration(totals.cardioSeconds))
                            if totals.cardioMeters > 0 { StatTile(label: "dystans", value: settings.distance(totals.cardioMeters)) }
                        }
                    }
                }
                .forgeCard()

                PlanResultCard(session: record)

                if record.id == store.sessions.first?.id { CoachCard(session: record) }

                SessionHealthCard(workout: workout)

                if !records.isEmpty {
                    NewRecordsCard(records: records, isLit: isSummary && effects.isOn)
                }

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
                        router.isWorkoutOpen = true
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
        .fullScreenCover(isPresented: $showsModel) {
            MuscleModelView(title: workout.name, intensities: settings.highlighter.byRole(loads), loads: loads, sessions: [record], scopeTitle: "W tym treningu")
        }
        .sheet(item: $selected) { MuscleDetailSheet(muscle: $0, scope: [record], scopeTitle: "W tym treningu") }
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
        .forgeCard()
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
            withAnimation(.snappy(duration: 0.55)) { _ = old.remove(record.id) }
            try? await Task.sleep(for: .seconds(0.56))
            landed[record.id, default: 0] += 1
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
