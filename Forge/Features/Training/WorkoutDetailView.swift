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
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \PersonalRecord.date, order: .reverse) private var allRecords: [PersonalRecord]
    @State private var selected: MuscleGroup?
    @State private var isEditing = false
    @State private var confirmsDelete = false
    @State private var isLit = false
    @State private var showsModel = false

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
                    MuscleStage(intensities: isLit ? settings.highlighter.byRole(loads) : [:], selected: selected, height: 420, onOpenModel: { showsModel = true }) { selected = $0 }
                    MuscleLegend()
                }
                .onAppear { withAnimation(.easeInOut(duration: 0.8).delay(0.2)) { isLit = true } }

                Grid(horizontalSpacing: Space.l, verticalSpacing: Space.l) {
                    GridRow {
                        StatTile(label: "czas", value: NumberText.duration(Int(workout.duration)))
                        StatTile(label: "objętość", value: settings.volume(totals.volumeKg))
                    }
                    GridRow {
                        StatTile(label: "serie", value: "\(totals.sets)")
                        StatTile(label: "powtórzenia", value: "\(totals.reps)")
                    }
                }
                .forgeCard()

                if record.id == store.sessions.first?.id { CoachCard(session: record) }

                SessionHealthCard(workout: workout)

                if !records.isEmpty {
                    VStack(alignment: .leading, spacing: Space.m) {
                        SectionTitle(title: "Nowe rekordy")
                        ForEach(records) { RecordRow(record: $0) }
                    }
                    .forgeCard()
                }

                ForEach(Array(record.exercises.enumerated()), id: \.offset) { index, exercise in
                    VStack(alignment: .leading, spacing: Space.s) {
                        Text(exercise.name).font(.headline)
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
        .sheet(isPresented: $isEditing, onDismiss: { store.commitEdits(workout) }) {
            NavigationStack {
                WorkoutEditor(workout: workout)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Gotowe") { isEditing = false } } }
            }
            .tint(Color.forgeAccentText)
        }
        .fullScreenCover(isPresented: $showsModel) {
            MuscleModelView(title: workout.name, intensities: settings.highlighter.byRole(loads), loads: loads, sessions: [record], scopeTitle: "W tym treningu")
        }
        .sheet(item: $selected) { MuscleDetailSheet(muscle: $0, scope: [record], scopeTitle: "W tym treningu") }
    }
}

struct RecordRow: View {
    let record: PersonalRecord
    var showsDate = false
    @Environment(AppSettings.self) private var settings
    var body: some View {
        HStack(spacing: Space.m) {
            Image(systemName: "trophy.fill").foregroundStyle(Color.forgeAccentText).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(record.exerciseName).font(.subheadline.weight(.medium))
                Text(showsDate ? "\(record.metric.title), \(record.date.formatted(.dateTime.day().month()))" : record.metric.title)
                    .font(.footnote).foregroundStyle(Color.forgeSecondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(settings.text(record.value, metric: record.metric)).font(.headline).monospacedDigit()
                Text("+\(settings.text(record.value - record.previousValue, metric: record.metric))")
                    .font(.footnote).monospacedDigit().foregroundStyle(Color.forgeAccentText)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
