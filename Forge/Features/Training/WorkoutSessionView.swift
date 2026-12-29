import SwiftUI
import SwiftData
import ForgeCore

/// The running workout, followed by its summary.
struct WorkoutSessionView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var finished: Workout?
    @State private var confirmsFinish = false

    var body: some View {
        NavigationStack {
            if let finished {
                WorkoutDetailView(workout: finished, isSummary: true)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Gotowe") { dismiss() }.fontWeight(.semibold) } }
            } else if let workout = store.active {
                WorkoutEditor(workout: workout)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button { dismiss() } label: { Image(systemName: "chevron.down") }.accessibilityLabel("Zwiń trening")
                        }
                        ToolbarItem(placement: .principal) {
                            TimelineView(.periodic(from: workout.startedAt, by: 1)) { timeline in
                                Text(NumberText.duration(Int(timeline.date.timeIntervalSince(workout.startedAt)))).font(.headline).monospacedDigit()
                            }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Zakończ") {
                                hideKeyboard()
                                confirmsFinish = true
                            }
                            .fontWeight(.semibold)
                            .disabled(!workout.hasCompletedSets)
                        }
                    }
                    .safeAreaInset(edge: .bottom) { RestBar() }
                    .confirmationDialog("Zakończyć trening?", isPresented: $confirmsFinish, titleVisibility: .visible) {
                        Button("Zakończ i zapisz") { withAnimation { finished = store.finish() } }
                        Button("Ćwicz dalej", role: .cancel) {}
                    } message: { Text("Nieodhaczone serie nie zostaną zapisane.") }
            } else {
                Color.forgeBackground.onAppear { dismiss() }
            }
        }
        .tint(Color.forgeAccentText)
        .sensoryFeedback(.success, trigger: finished != nil)
    }
}

/// Edits exercises and sets. Used both for the running workout and for corrections in history.
struct WorkoutEditor: View {
    @Bindable var workout: Workout
    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var isPicking = false
    @State private var isReordering = false
    @State private var confirmsDiscard = false

    var body: some View {
        ScrollView {
            LazyVStack(spacing: Space.l) {
                VStack(alignment: .leading, spacing: Space.s) {
                    TextField("Nazwa treningu", text: $workout.name).font(.title2.bold())
                    TextField("Notatki", text: $workout.notes, axis: .vertical).font(.subheadline).foregroundStyle(Color.forgeSecondary)
                }
                .padding(.horizontal, Space.xs)

                if workout.orderedItems.isEmpty {
                    EmptyCard(icon: "plus.circle", title: "Dodaj pierwsze ćwiczenie",
                              message: "Ciężary z ostatniego treningu wpiszą się same.")
                }
                ForEach(workout.orderedItems) { ExerciseCard(item: $0, workout: workout) }

                Button { isPicking = true } label: { Label("Dodaj ćwiczenie", systemImage: "plus") }.buttonStyle(.forgePrimary)
                if workout.orderedItems.count > 1 {
                    Button { isReordering = true } label: { Label("Zmień kolejność", systemImage: "arrow.up.arrow.down") }.buttonStyle(.forgeSecondary)
                }
                if workout.endedAt == nil {
                    Button("Odrzuć trening", role: .destructive) { confirmsDiscard = true }
                        .foregroundStyle(Color.forgeDanger)
                        .frame(minHeight: 44)
                        .confirmationDialog("Odrzucić trening?", isPresented: $confirmsDiscard, titleVisibility: .visible) {
                            Button("Odrzuć", role: .destructive) {
                                store.discardActive()
                                dismiss()
                            }
                        } message: { Text("Wpisane serie zostaną usunięte.") }
                }
            }
            .padding(Space.l)
        }
        .scrollDismissesKeyboard(.interactively)
        .forgeScreen()
        .navigationBarTitleDisplayMode(.inline)
        .keyboardDoneButton()
        .sheet(isPresented: $isPicking) { ExercisePicker { store.add($0, to: workout) } }
        .sheet(isPresented: $isReordering) { ReorderSheet(workout: workout) }
        .onDisappear { store.save() }
    }
}

struct ExerciseCard: View {
    @Bindable var item: WorkoutExercise
    let workout: Workout
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @State private var showsNotes = false
    @State private var showsInfo = false
    @State private var confirmsRemoval = false

    var body: some View {
        let previous = store.previousPerformance(of: item.exerciseSlug, kind: item.kind, before: workout)
        VStack(alignment: .leading, spacing: Space.m) {
            HStack(alignment: .top) {
                Button { showsInfo = true } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.exerciseName).font(.headline).multilineTextAlignment(.leading)
                        Text(item.exercise?.muscleNames(.primary) ?? "").font(.footnote).foregroundStyle(Color.forgeAccentText)
                    }
                }
                .buttonStyle(.plain)
                .disabled(item.exercise == nil)
                .accessibilityHint("Pokazuje historię i technikę")
                Spacer()
                menu
            }

            if let previous {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text("Poprzednio, \(previous.date.formatted(.dateTime.day().month()))").font(.forgeLabel).foregroundStyle(Color.forgeSecondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Array(previous.sets.enumerated()), id: \.offset) { _, set in
                                Text(settings.describe(set, kind: previous.kind))
                                    .font(.footnote.weight(.medium)).monospacedDigit()
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(Color.forgeRaised, in: .capsule)
                            }
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }

            if workout.endedAt == nil, let step = store.nextStep(for: item.exerciseSlug, kind: item.kind, before: workout) {
                HStack {
                    Label("Cel: \(settings.describe(step))", systemImage: "target").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Color.forgeAccentText)
                    Spacer()
                    if step.kind != .timed, item.orderedSets.contains(where: { !$0.isCompleted && !$0.isWarmup && $0.weightKg != step.weightKg }) {
                        Button("Ustaw ciężar") { store.apply(step, to: item) }.font(.subheadline).tint(Color.forgeAccentText).frame(minHeight: 36)
                    }
                }
            }

            if showsNotes || !item.notes.isEmpty {
                TextField("Notatka do ćwiczenia", text: $item.notes, axis: .vertical).font(.subheadline)
                    .padding(Space.m).background(Color.forgeRaised, in: .rect(cornerRadius: Space.smallRadius))
            }

            VStack(spacing: Space.s) {
                let sets = item.orderedSets
                ForEach(sets) { set in
                    let index = sets.prefix { $0.id != set.id }.filter { !$0.isWarmup }.count
                    SetRow(set: set, kind: item.kind, number: index + 1, isPerSide: item.isPerSide,
                           hint: previous.flatMap { $0.sets.indices.contains(index) ? $0.sets[index] : nil })
                }
            }

            Button { withAnimation(.snappy) { store.addSet(to: item) } } label: { Label("Dodaj serię", systemImage: "plus") }.buttonStyle(.forgeSecondary)
        }
        .forgeCard()
        .confirmationDialog("Usunąć ćwiczenie z treningu?", isPresented: $confirmsRemoval, titleVisibility: .visible) {
            Button("Usuń", role: .destructive) { withAnimation(.snappy) { store.remove(item) } }
        } message: { Text("Odhaczone serie tego ćwiczenia też znikną.") }
        .sheet(isPresented: $showsInfo) {
            if let exercise = item.exercise {
                NavigationStack {
                    ExerciseDetailView(exercise: exercise)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Zamknij") { showsInfo = false } } }
                }
            }
        }
    }

    private var menu: some View {
        Menu {
            Button("Dodaj notatkę", systemImage: "note.text") { showsNotes = true }
            Picker("Przerwa", systemImage: "timer", selection: $item.restSeconds) {
                Text("Bez przerwy").tag(0)
                ForEach([30, 45, 60, 90, 120, 150, 180, 240, 300], id: \.self) { Text(NumberText.duration($0)).tag($0) }
            }
            .pickerStyle(.menu)
            Button("Usuń ćwiczenie", systemImage: "trash", role: .destructive) {
                if item.orderedSets.contains(where: \.isCompleted) { confirmsRemoval = true } else { withAnimation(.snappy) { store.remove(item) } }
            }
        } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle()) }
            .accessibilityLabel("Opcje ćwiczenia \(item.exerciseName)")
    }
}

struct SetRow: View {
    @Bindable var set: WorkoutSet
    let kind: ExerciseKind
    let number: Int
    let isPerSide: Bool
    let hint: SetRecord?
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @State private var rejected = 0

    var body: some View {
        HStack(spacing: Space.s) {
            Menu {
                Toggle("Rozgrzewka", systemImage: "flame", isOn: $set.isWarmup)
                Picker("RPE", selection: $set.rpe) {
                    Text("Bez RPE").tag(Double?.none)
                    ForEach([6, 6.5, 7, 7.5, 8, 8.5, 9, 9.5, 10], id: \.self) { Text(NumberText.short($0)).tag(Double?.some($0)) }
                }
                .pickerStyle(.menu)
                Button("Usuń serię", systemImage: "trash", role: .destructive) { withAnimation(.snappy) { store.delete(set) } }
            } label: {
                VStack(spacing: 0) {
                    Text(set.isWarmup ? "R" : "\(number)").font(.headline)
                    if let rpe = set.rpe { Text("@\(NumberText.short(rpe))").font(.caption2.weight(.semibold)) }
                }
                .foregroundStyle(set.isWarmup ? Color.seriesFat : Color.forgeText)
                .frame(width: 40, height: 46)
                .background(Color.forgeRaised, in: .rect(cornerRadius: Space.smallRadius))
            }
            .accessibilityLabel(set.isWarmup ? "Rozgrzewka, opcje" : "Seria \(number), opcje")

            if let label = kind.weightLabel {
                field(label, unit: settings.values.weightUnit.rawValue + (isPerSide ? "/str." : ""),
                      value: settings.values.weightUnit.fromKg(set.weightKg),
                      placeholder: hint.map { NumberText.short(settings.values.weightUnit.fromKg($0.weightKg), decimals: 2) } ?? "0", decimals: 2, maximum: 2000) {
                    set.weightKg = settings.values.weightUnit.toKg($0)
                }
                .accessibilityIdentifier("weight")
            }
            if kind.usesReps {
                field("Powtórzenia", unit: "powt.", value: Double(set.reps), placeholder: hint.map { "\($0.reps)" } ?? "0", decimals: 0, maximum: 999) {
                    set.reps = Int($0)
                }
                .accessibilityIdentifier("reps")
            } else {
                field("Czas", unit: "s", value: Double(set.seconds), placeholder: hint.map { "\($0.seconds)" } ?? "0", decimals: 0, maximum: 36_000) {
                    set.seconds = Int($0)
                }
            }

            Button(action: complete) {
                Image(systemName: "checkmark").font(.headline)
                    .foregroundStyle(set.isCompleted ? Color.forgeOnAccent : Color.forgeSecondary)
                    .frame(width: 48, height: 46)
                    .background(set.isCompleted ? Color.forgeAccent : Color.forgeRaised, in: .rect(cornerRadius: Space.smallRadius))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(set.isCompleted ? "Seria \(number) wykonana" : "Odhacz serię \(number)")
            .accessibilityIdentifier("complete")
        }
        .sensoryFeedback(.impact, trigger: set.isCompleted) { _, new in new }
        .sensoryFeedback(.error, trigger: rejected)
    }

    private func complete() {
        // An empty field with a hint means "same as last time".
        if !set.isCompleted, let hint {
            if kind.usesReps, set.reps == 0 { set.reps = hint.reps }
            if kind == .timed, set.seconds == 0 { set.seconds = hint.seconds }
        }
        withAnimation(.snappy) { if !store.toggle(set) { rejected += 1 } }
    }

    private func field(_ label: String, unit: String, value: Double, placeholder: String, decimals: Int, maximum: Double,
                       onChange: @escaping (Double) -> Void) -> some View {
        VStack(spacing: 0) {
            NumberField(label: label, value: value, placeholder: placeholder, decimals: decimals, maximum: maximum, onChange: onChange)
                .font(.headline).monospacedDigit().multilineTextAlignment(.center)
            Text(unit).font(.caption2).foregroundStyle(Color.forgeSecondary)
        }
        .frame(maxWidth: .infinity, minHeight: 46)
        .background(Color.forgeRaised, in: .rect(cornerRadius: Space.smallRadius))
    }
}

/// Countdown between sets.
struct RestBar: View {
    @Environment(WorkoutStore.self) private var store
    var body: some View {
        if let rest = store.rest {
            TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
                let left = rest.endsAt.timeIntervalSince(timeline.date)
                let total = max(1, rest.endsAt.timeIntervalSince(rest.startedAt))
                VStack(spacing: Space.s) {
                    HStack(spacing: Space.m) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(left > 0 ? "Przerwa" : "Czas na serię").font(.forgeLabel).foregroundStyle(Color.forgeSecondary)
                            Text(NumberText.duration(Int(left.rounded(.up)))).font(.forgeNumber).monospacedDigit()
                        }
                        Spacer()
                        // Whole 44-point fields, easy to hit between sets.
                        Button { store.extendRest(by: -15) } label: { Text("−15 s").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                        Button { store.extendRest(by: 15) } label: { Text("+15 s").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                        Button { withAnimation { store.stopRest() } } label: { Text("Pomiń").fontWeight(.semibold).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                    }
                    .font(.subheadline)
                    .frame(minHeight: 44)
                    ProgressBar(value: left / total)
                }
                .sensoryFeedback(.success, trigger: left <= 0) { _, done in done }
            }
            .padding(Space.l)
            .background(.ultraThinMaterial, in: .rect(cornerRadius: Space.radius))
            .padding(.horizontal, Space.m)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

struct ReorderSheet: View {
    let workout: Workout
    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                ForEach(workout.orderedItems) { Text($0.exerciseName) }
                    .onMove { from, to in
                        var items = workout.orderedItems
                        items.move(fromOffsets: from, toOffset: to)
                        store.reorder(items)
                    }
            }
            .environment(\.editMode, .constant(.active))
            .forgeScreen()
            .navigationTitle("Kolejność ćwiczeń")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Gotowe") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}
