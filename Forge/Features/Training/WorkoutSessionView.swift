import SwiftUI
import SwiftData
import ForgeCore

/// The running workout, followed by its summary.
struct WorkoutSessionView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(HealthSync.self) private var health
    @Environment(\.notifications) private var notifications
    @Environment(\.dismiss) private var dismiss
    @Environment(AppRouter.self) private var router
    @State private var finished: Workout?
    @State private var confirmsFinish = false
    @State private var asksAboutUnticked = false
    @State private var confirmsDropping = false

    var body: some View {
        @Bindable var router = router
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
                            VStack(spacing: 0) {
                                Text(workout.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                                TimelineView(.periodic(from: workout.startedAt, by: 1)) { timeline in
                                    Text(NumberText.duration(Int(timeline.date.timeIntervalSince(workout.startedAt)))).font(.footnote.weight(.medium)).monospacedDigit().foregroundStyle(Color.forgeSecondary)
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Zakończ") {
                                hideKeyboard()
                                store.parkTimer()
                                // iOS can drop a question that it was just told to show. Asked again from the start, a second tap always works.
                                (confirmsFinish, asksAboutUnticked) = (false, false)
                                Task { if WorkoutStore.unticked(workout).isEmpty { confirmsFinish = true } else { asksAboutUnticked = true } }
                            }
                            .fontWeight(.semibold)
                            .disabled(!workout.hasCompletedSets && WorkoutStore.unticked(workout).isEmpty)
                        }
                    }
                    .safeAreaInset(edge: .bottom) { RestBar() }
                    .confirmationDialog("Zakończyć trening?", isPresented: $confirmsFinish, titleVisibility: .visible) {
                        Button("Zakończ i zapisz") { withAnimation(Motion.move) { finished = store.finish() } }
                        Button("Ćwicz dalej", role: .cancel) {}
                    } message: { Text("Puste serie nie zostaną zapisane.") }
                    .confirmationDialog("Nie wszystkie wpisane serie zostały oznaczone jako wykonane. Co chcesz zrobić?", isPresented: $asksAboutUnticked, titleVisibility: .visible) {
                        let open = WorkoutStore.unticked(workout).count
                        Button("Zakończ i zachowaj \(Plural.setsAsObject(open))") { withAnimation(Motion.move) { finished = store.finish(keepingUnticked: true) } }
                        if workout.hasCompletedSets { Button("Usuń nieukończone i zakończ", role: .destructive) { confirmsDropping = true } }
                        // Without the cancel role: iOS 26 hides such a button here, and going back has to be a visible choice.
                        Button("Wróć do treningu") {}
                    }
                    .alert("Usunąć \(Plural.setsAsObject(WorkoutStore.unticked(workout).count))?", isPresented: $confirmsDropping) {
                        Button("Usuń i zakończ", role: .destructive) { withAnimation(Motion.move) { finished = store.finish() } }
                        Button("Wróć do treningu", role: .cancel) {}
                    } message: { Text("Wpisane, ale nieodhaczone wyniki znikną z tego treningu. Tego nie da się cofnąć.") }
            } else {
                Color.forgeBackground.onAppear { dismiss() }
            }
        }
        .tint(Color.forgeAccentText)
        .fullScreenCover(isPresented: $router.isTimerOpen) { CardioTimerView().preferredColorScheme(settings.values.theme.colorScheme) }
        .touch(.success, trigger: finished != nil)
        .onChange(of: finished == nil && settings.values.keepsScreenOn, initial: true) { _, keeps in UIApplication.shared.isIdleTimerDisabled = keeps }
        .onChange(of: finished == nil, initial: true) { _, runs in
            notifications?.setWorkoutVisible(runs)
            if !runs { health.forgetLive() }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            notifications?.setWorkoutVisible(false)
        }
    }
}

/// Edits exercises and sets. Used both for the running workout and for corrections in history.
/// In the running workout only the exercise that is being done is open. Any other opens with a tap.
struct WorkoutEditor: View {
    @Bindable var workout: Workout
    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var isPicking = false
    @State private var isReordering = false
    @State private var confirmsDiscard = false
    /// The exercise that is being done.
    @State private var current: UUID?
    /// Others that the user opened.
    @State private var opened: Set<UUID> = []
    private let effects = LightEffects()

    private var isRunning: Bool { workout.endedAt == nil }
    /// The first exercise with something left to do.
    private var next: UUID? { workout.orderedItems.first { item in item.orderedSets.contains { !$0.isCompleted } }?.id }
    /// The open one. An exercise that was swapped or deleted makes room for the next.
    private var shown: UUID? { current.flatMap { id in workout.orderedItems.contains { $0.id == id } ? id : nil } ?? next }
    private var done: Set<UUID> { Set(workout.orderedItems.filter { !$0.orderedSets.isEmpty && $0.orderedSets.allSatisfy(\.isCompleted) }.map(\.id)) }

    var body: some View {
        let _ = store.changes
        // Read here and not first in the rows of the lazy stack, so that a change always draws them again.
        let items = workout.orderedItems, shown = shown, opened = opened
        ScrollViewReader { reader in
            ScrollView {
                // Not lazy: with two open exercises and the keyboard going away a lazy stack never finished its layout and the app froze.
                VStack(spacing: Space.m) {
                    if !isRunning { names }
                    if !isRunning { TimeCard(workout: workout) } else if items.isEmpty { AppleWorkoutCard(workout: workout) }

                    if items.isEmpty {
                        EmptyCard(icon: "dumbbell", title: "Dodaj pierwsze ćwiczenie",
                                  message: "Ciężary z ostatniego treningu wpiszą się same.")
                    }
                    ForEach(items, id: \.id) { item in
                        if !isRunning || item.id == shown || opened.contains(item.id) {
                            ExerciseCard(item: item, workout: workout, onFold: isRunning && opened.contains(item.id) && item.id != shown ? { withAnimation(Motion.change) { _ = self.opened.remove(item.id) } } : nil)
                        } else {
                            FoldedExercise(item: item, workout: workout) { withAnimation(Motion.change) { _ = self.opened.insert(item.id) } }
                        }
                    }

                    if items.isEmpty { addButton.buttonStyle(.forgePrimary) } else { addButton.buttonStyle(.forgeSecondary) }
                    if items.count > 1 {
                        Button { isReordering = true } label: { Label("Zmień kolejność", systemImage: "arrow.up.arrow.down") }.buttonStyle(.forgeSecondary)
                    }
                    if isRunning {
                        if !items.isEmpty { AppleWorkoutCard(workout: workout) }
                        names.padding(.top, Space.m)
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
            .onChange(of: next, initial: true) { old, new in move(from: old, to: new, reader) }
            .onChange(of: done) { old, new in
                let finished = new.subtracting(old).intersection(self.opened)
                guard !finished.isEmpty else { return }
                Task {
                    try? await Task.sleep(for: .seconds(1.1))
                    withAnimation(Motion.change) { self.opened.subtract(finished) }
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { if isRunning, !items.isEmpty { WorkoutProgress(workout: workout, current: shown) } }
        .scrollDismissesKeyboard(.interactively)
        .forgeScreen()
        .navigationBarTitleDisplayMode(.inline)
        .keyboardDoneButton()
        .sheet(isPresented: $isPicking) { ExercisePicker(onAdd: add) }
        .sheet(isPresented: $isReordering) { ReorderSheet(workout: workout) }
        .onDisappear { store.save() }
    }

    private var addButton: some View { Button { isPicking = true } label: { Label("Dodaj ćwiczenie", systemImage: "plus") } }
    private var names: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            TextField("Nazwa treningu", text: $workout.name).font(isRunning ? .headline : .title2.bold())
            TextField("Notatki", text: $workout.notes, axis: .vertical).font(.subheadline).foregroundStyle(Color.forgeSecondary)
        }
        .padding(.horizontal, Space.xs)
    }

    /// The next exercise opens once the light of the last set has been seen.
    private func move(from old: UUID?, to new: UUID?, _ reader: ScrollViewProxy) {
        guard isRunning, let new, new != current else { return }
        guard let current, done.contains(current) else { return self.current = new }
        Task {
            try? await Task.sleep(for: .seconds(effects.isOn ? 1.1 : 0.3))
            guard next == new else { return }
            withAnimation(effects.isOn ? Motion.move : nil) {
                self.current = new
                reader.scrollTo(new, anchor: UnitPoint(x: 0.5, y: 0.12))
            }
        }
    }
    /// What is added during a workout is what comes next, so it opens at once.
    private func add(_ exercises: [Exercise]) {
        let before = Set(workout.orderedItems.map(\.id))
        store.add(exercises, to: workout)
        if !before.isEmpty, let first = workout.orderedItems.first(where: { !before.contains($0.id) }) { opened.insert(first.id) }
    }
}

/// How much of the running workout is done: a part for each exercise.
private struct WorkoutProgress: View {
    let workout: Workout
    let current: UUID?
    @Environment(WorkoutStore.self) private var store
    var body: some View {
        let _ = store.changes
        let items = workout.orderedItems, sets = items.flatMap(\.orderedSets)
        VStack(spacing: 6) {
            SegmentBar(parts: items.map { item in
                let all = item.orderedSets
                return all.isEmpty ? 0 : Double(all.count(where: \.isCompleted)) / Double(all.count)
            })
            HStack {
                Text("Ćwiczenie \((items.firstIndex { $0.id == current } ?? items.count - 1) + 1) z \(items.count)")
                Spacer()
                Text("\(sets.count(where: \.isCompleted)) z \(sets.count) serii").contentTransition(.numericText())
            }
            .font(.forgeLabel).monospacedDigit().foregroundStyle(Color.forgeSecondary)
        }
        .padding(.horizontal, Space.l).padding(.vertical, Space.s)
        .topShade()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("workoutProgress")
    }
}

/// An exercise that is done or comes later. A tap opens it.
private struct FoldedExercise: View {
    let item: WorkoutExercise
    let workout: Workout
    let onOpen: () -> Void
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings

    var body: some View {
        let _ = store.changes
        let sets = item.orderedSets, done = sets.count(where: \.isCompleted), isDone = !sets.isEmpty && done == sets.count
        Button(action: onOpen) {
            HStack(spacing: Space.m) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.exerciseName).font(.headline).multilineTextAlignment(.leading)
                    Text(detail(sets, done, isDone)).font(.forgeLabel).monospacedDigit().foregroundStyle(Color.forgeSecondary)
                }
                Spacer(minLength: 0)
                if isDone { TickBox(isOn: true) } else { Image(systemName: "chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(Color.forgeSecondary) }
            }
            .frame(minHeight: 44)
            .forgeCard(isDone ? .active(1) : done > 0 ? .active(Double(done) / Double(sets.count)) : .standard, padding: Space.m + 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.forgeTile)
        .accessibilityLabel("\(item.exerciseName), \(detail(sets, done, isDone))\(isDone ? ", zrobione" : "")")
        .accessibilityHint("Otwiera serie")
        .accessibilityIdentifier("openExercise")
    }

    private func detail(_ sets: [WorkoutSet], _ done: Int, _ isDone: Bool) -> String {
        if isDone, item.kind == .weighted {
            let record = item.record
            return "\(Plural.sets(sets.count)), \(settings.volume(record.workingSets.map { StrengthAnalytics.volume($0, in: record, bodyweightKg: nil) }.reduce(0, +)))"
        }
        if done > 0, !isDone { return "\(done) z \(sets.count) serii" }
        if !isDone, let target = store.target(for: item.exerciseSlug, in: workout) { return target.text }
        return Plural.sets(sets.count)
    }
}

/// Start and length of a finished workout, for corrections.
private struct TimeCard: View {
    let workout: Workout
    @Environment(WorkoutStore.self) private var store
    var body: some View {
        VStack(spacing: Space.s) {
            DatePicker("Początek", selection: Binding(get: { workout.startedAt }, set: { store.move(workout, to: $0) }), in: ...Date.now)
            Stepper("Czas: \(Int((workout.duration / 60).rounded())) min", value: Binding(get: { Int((workout.duration / 60).rounded()) }, set: { store.setDuration($0, of: workout) }), in: 5...600, step: 5)
        }
        .font(.subheadline)
        .forgeCard(padding: Space.m)
    }
}

/// What the ticked sets add up to: the digits roll and the line goes on to the new value.
private struct LiveVolume: View {
    let item: WorkoutExercise
    let workout: Workout
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    private let effects = LightEffects()

    var body: some View {
        let _ = store.changes
        let record = item.record, working = item.orderedSets.filter { !$0.isWarmup }
        let kg = Self.volume(record, bodyweightKg: nil)
        let past = store.sessions.filter { $0.date < workout.startedAt }.sorted { $0.date < $1.date }
            .compactMap { session in session.performance(of: item.exerciseSlug, kind: item.kind, variant: item.variant).map { Self.volume($0, bodyweightKg: session.bodyweightKg) } }.suffix(5)
        HStack(spacing: Space.l) {
            VStack(alignment: .leading, spacing: 2) {
                Text(settings.volume(kg)).font(.forgeNumber).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText(value: kg))
                Text("serie \(working.count(where: \.isCompleted)) z \(working.count)").font(.forgeLabel).monospacedDigit().foregroundStyle(Color.forgeSecondary).contentTransition(.numericText())
            }
            Spacer(minLength: 0)
            if past.count > 1 { VolumeLine(values: past + [kg]).frame(width: 60, height: 32).accessibilityHidden(true) }
        }
        // Never without animation: it would jump over the open set while the card still closes.
        .animation(effects.isOn ? Motion.refill : Motion.change, value: kg)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("liveVolume")
    }
    private static func volume(_ record: ExerciseRecord, bodyweightKg: Double?) -> Double {
        record.workingSets.map { StrengthAnalytics.volume($0, in: record, bodyweightKg: bodyweightKg) }.reduce(0, +)
    }
}

/// The last workouts and the present one as a line. Its end moves as the value grows.
private struct VolumeLine: View, Animatable {
    let past: [Double]
    var last: Double
    nonisolated var animatableData: Double { get { last } set { last = newValue } }
    init(values: [Double]) { (past, last) = (Array(values.dropLast()), values.last ?? 0) }

    var body: some View {
        Canvas { context, size in
            let values: [Double] = past + [last]
            let high: Double = max(values.max() ?? 1, 1)
            let step: Double = (size.width - 10) / Double(max(values.count - 1, 1))
            let height: Double = size.height - 10
            var points: [CGPoint] = []
            for (n, value) in values.enumerated() {
                let x: Double = 5 + step * Double(n)
                let y: Double = 5 + height * (1 - value / high)
                points.append(CGPoint(x: x, y: y))
            }
            var path = Path()
            path.addLines(points)
            context.stroke(path, with: .color(.forgeAccentText.opacity(0.55)), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            if let end = points.last { context.fill(Path(ellipseIn: CGRect(x: end.x - 4, y: end.y - 4, width: 8, height: 8)), with: .color(.forgeAccentText)) }
        }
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
    @State private var asksForVariant = false
    @State private var variantText = ""
    @State private var asksForStep = false
    @State private var isSwapping = false
    @State private var showsPlates = false
    @State private var stepText = ""
    @State private var frame = FramePulse()
    @State private var finished = 0
    /// A set that the user opened. Otherwise the next one to do is open.
    @State private var focus: UUID?
    /// Folds the card again. Nil where it always stays open.
    let onFold: (() -> Void)?
    private let effects = LightEffects()
    @Namespace private var space
    @Environment(\.dynamicTypeSize) private var typeSize

    init(item: WorkoutExercise, workout: Workout, onFold: (() -> Void)? = nil) { (self.item, self.workout, self.onFold) = (item, workout, onFold) }

    var body: some View {
        let _ = store.changes
        let sets = item.orderedSets, ticked = sets.count(where: \.isCompleted), isRunning = workout.endedAt == nil
        let previous = store.previousPerformance(of: item.exerciseSlug, kind: item.kind, variant: item.variant, before: workout)
        VStack(alignment: .leading, spacing: Space.m) {
            header
            if isRunning { helpers(ticked) } else if let previous { past(previous) }
            if isRunning { MachineHint(item: item, workout: workout) }

            if showsNotes || !item.notes.isEmpty {
                TextField("Notatka do ćwiczenia", text: $item.notes, axis: .vertical).font(.subheadline)
                    .padding(Space.m).background(Color.forgeSunken, in: .rect(cornerRadius: Space.smallRadius))
            }

            VStack(spacing: Space.s) {
                // Only in the running workout. In history every set is open.
                let open = isRunning ? sets.first { $0.id == focus }?.id ?? sets.first { !$0.isCompleted }?.id : nil
                ForEach(sets) { set in
                    let index = sets.prefix { $0.id != set.id }.filter { !$0.isWarmup }.count
                    let hint = previous.flatMap { set.isWarmup ? nil : $0.sets.indices.contains(index) ? $0.sets[index] : nil }
                    if isRunning {
                        LiveSetRow(set: set, item: item, number: index + 1, hint: hint, hintDate: previous?.date, isOpen: set.id == open, finished: finished) { focus = $0 }
                    } else {
                        SetRow(set: set, kind: item.kind, number: index + 1, isPerSide: item.isPerSide, hint: hint)
                    }
                }
            }

            if let deleted = store.deletedSet, deleted.itemID == item.id {
                UndoBar(text: deleted.reps == 0 && deleted.seconds == 0 ? "Usunięto pustą serię." : "Usunięto serię: \(settings.describe(SetRecord(weightKg: deleted.weightKg, reps: deleted.reps, seconds: deleted.seconds, distanceMeters: deleted.distanceMeters), kind: item.kind)).") { withAnimation(Motion.change) { _ = store.undoDelete() } }
            }

            if isRunning, ticked > 0, item.kind == .weighted {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Space.m) { LiveVolume(item: item, workout: workout); addButton.frame(width: 92) }
                    VStack(alignment: .leading, spacing: Space.m) { LiveVolume(item: item, workout: workout); addButton }
                }
            } else {
                addButton
                if !isRunning, !store.warmUp(for: item).isEmpty { warmUpButton }
            }
        }
        .forgeCard(isRunning ? .active(sets.isEmpty ? 0 : Double(ticked) / Double(sets.count)) : .standard)
        .overlay { LightFrame(pulse: frame, delay: frame.to >= 0.999 ? 0.35 : 0.1) }
        // The card gets smaller when the last set is done, and the light waits for that.
        .lightPop(finished, scale: 1.015, delay: 0.7)
        .onChange(of: ticked) { old, new in
            let all = item.orderedSets.count
            guard new > old, all > 0, workout.endedAt == nil, effects.isOn else { return }
            frame.draw(from: Double(new - 1) / Double(all), to: Double(new) / Double(all))
            if new == all { finished += 1 }
        }
        .confirmationDialog("Usunąć ćwiczenie z treningu?", isPresented: $confirmsRemoval, titleVisibility: .visible) {
            Button("Usuń", role: .destructive) { withAnimation(Motion.change) { store.remove(item) } }
        } message: { Text("Odhaczone serie tego ćwiczenia też znikną.") }
        .alert("Maszyna lub wariant", isPresented: $asksForVariant) {
            TextField("Na przykład Technogym", text: $variantText)
            Button("Zapisz") { store.setVariant(variantText, for: item) }
            Button("Anuluj", role: .cancel) {}
        } message: { Text("FORGE porównuje wyniki tylko w ramach jednej maszyny, bo ten sam ciężar na dwóch maszynach to nie ten sam wysiłek. Puste pole usuwa nazwę.") }
        .alert("Skok ciężaru", isPresented: $asksForStep) {
            TextField("Na przykład 5", text: $stepText).keyboardType(.decimalPad)
            Button("Zapisz") { if let value = Double(stepText.replacing(",", with: ".")), let kg = WeightSteps.kg(value, settings.values.weightUnit) { store.setWeightStep(kg, for: item) } }
            Button("Anuluj", role: .cancel) {}
        } message: { Text("O ile \(settings.values.weightUnit.rawValue) rośnie ciężar na tej maszynie? Od 0,1 do 100.") }
        .sheet(isPresented: $showsPlates) { PlatesView(item: item) }
        .sheet(isPresented: $isSwapping) { SwapSheet(item: item, workout: workout) }
        .sheet(isPresented: $showsInfo) {
            if let exercise = item.exercise {
                NavigationStack {
                    ExerciseDetailView(exercise: exercise, item: item)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Zamknij") { showsInfo = false } } }
                }
                .grown(from: "exercise", in: effects.growsCards ? space : nil)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 0) {
            Button { showsInfo = true } label: {
                HStack(alignment: .top, spacing: Space.m) {
                    if workout.endedAt == nil, !typeSize.isAccessibilitySize, item.kind != .cardio { WorkingMuscles(item: item).growSource("exercise", in: space) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.exerciseName).font(.title3.weight(.semibold)).multilineTextAlignment(.leading)
                        Text(item.exercise?.primaryMuscleNames ?? "").font(.forgeLabel).foregroundStyle(Color.forgeSecondary)
                        if !item.variant.isEmpty { Text(item.variant).font(.forgeLabel).foregroundStyle(Color.forgeSecondary) }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.forgeTile)
            .disabled(item.exercise == nil)
            .accessibilityHint("Pokazuje historię i technikę")
            Spacer(minLength: Space.s)
            if let onFold {
                Button(action: onFold) { Image(systemName: "chevron.up").font(.footnote.weight(.semibold)).foregroundStyle(Color.forgeSecondary).frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(.forgeTile).accessibilityLabel("Zwiń \(item.exerciseName)")
            }
            menu
        }
    }

    /// What to aim for and what helps before the first set. Nothing of it stays once it is of no more use.
    @ViewBuilder private func helpers(_ ticked: Int) -> some View {
        let target = store.target(for: item.exerciseSlug, in: workout)
        let step = store.nextStep(for: item.exerciseSlug, kind: item.kind, variant: item.variant, before: workout)
        if target != nil || step != nil {
            VStack(alignment: .leading, spacing: Space.xs) {
                if let step { Label("Cel: \(settings.describe(step))", systemImage: "target").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Color.forgeAccentText) }
                if let target { Text("Plan: \(target.text)").font(.footnote).monospacedDigit().foregroundStyle(Color.forgeSecondary) }
            }
        }
        let setsWeight = step.map { step in step.kind.usesReps && item.orderedSets.contains { !$0.isCompleted && !$0.isWarmup && $0.weightKg != step.weightKg } } ?? false
        let hasPlates = item.exercise?.equipment == .barbell && item.kind == .weighted, hasWarmUp = !store.warmUp(for: item).isEmpty
        if setsWeight || hasPlates || hasWarmUp {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.s) { helperButtons(step, setsWeight, hasPlates, hasWarmUp); Spacer(minLength: 0) }
                VStack(alignment: .leading, spacing: 0) { helperButtons(step, setsWeight, hasPlates, hasWarmUp) }
            }
            .padding(.vertical, -4)
        }
    }
    @ViewBuilder private func helperButtons(_ step: NextStep?, _ setsWeight: Bool, _ hasPlates: Bool, _ hasWarmUp: Bool) -> some View {
        if setsWeight, let step { helper("Ustaw ciężar", "arrow.down.to.line") { withAnimation(Motion.change) { store.apply(step, to: item) } } }
        if hasWarmUp { helper("Rozgrzewka", "flame") { withAnimation(Motion.change) { store.addWarmUp(to: item) } }.accessibilityLabel("Dodaj rozgrzewkę").accessibilityIdentifier("addWarmUp") }
        if hasPlates { helper("Talerze", "circle.circle") { showsPlates = true }.accessibilityIdentifier("plates") }
    }
    private func helper(_ title: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(.footnote.weight(.semibold)).lineLimit(1).fixedSize().foregroundStyle(Color.forgeText)
                .padding(.horizontal, 12).frame(minHeight: 34).background(Color.forgeRaised, in: .capsule)
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.forgeTile)
    }

    private func past(_ previous: (date: Date, sets: [SetRecord], kind: ExerciseKind, variant: String)) -> some View {
        Text("Poprzednio, \(previous.date.formatted(.dateTime.day().month())): \(previous.sets.map { settings.describe($0, kind: previous.kind) }.joined(separator: ", "))")
            .font(.footnote).monospacedDigit().foregroundStyle(Color.forgeSecondary)
    }

    private var warmUpButton: some View {
        Button { withAnimation(Motion.change) { store.addWarmUp(to: item) } } label: { Text("Dodaj rozgrzewkę").lineLimit(1) }.buttonStyle(.forgeSecondary).accessibilityIdentifier("addWarmUp")
    }
    private var addButton: some View {
        Button { withAnimation(Motion.change) { store.addSet(to: item) } } label: { Label("Seria", systemImage: "plus").lineLimit(1) }.buttonStyle(.forgeSecondary).accessibilityLabel("Dodaj serię")
    }

    /// Set for this exercise on this machine only, because two machines rarely have the same plates.
    private var stepMenu: some View {
        let unit = settings.values.weightUnit, current = store.weightStep(for: item)
        // Whole steps stay whole also when they were stored as kilograms.
        let shown = current.map { (unit.fromKg($0) * 100).rounded() / 100 }
        let choices = WeightSteps.choices + (shown.map { WeightSteps.choices.contains($0) ? [] : [$0] } ?? [])
        return Menu {
            Picker("Skok ciężaru", selection: Binding(get: { shown }, set: { store.setWeightStep($0.flatMap { WeightSteps.kg($0, unit) }, for: item) })) {
                Text("Nie ustawiony").tag(Double?.none)
                ForEach(choices.sorted(), id: \.self) { Text("\(NumberText.short($0, decimals: 2)) \(unit.rawValue)").tag(Double?.some($0)) }
            }
            Button("Inny…", systemImage: "pencil") {
                stepText = shown.map { NumberText.short($0, decimals: 2) } ?? ""
                asksForStep = true
            }
        } label: { Label(shown.map { "Skok ciężaru: \(NumberText.short($0, decimals: 2)) \(unit.rawValue)" } ?? "Skok ciężaru…", systemImage: "plusminus") }
    }

    /// Machines that were used before are one tap away. A new one is typed.
    @ViewBuilder private var machineMenu: some View {
        let known = store.machines(of: item.exerciseSlug)
        let ask = {
            variantText = item.variant
            asksForVariant = true
        }
        if known.isEmpty { Button("Maszyna lub wariant…", systemImage: "gearshape.2", action: ask) } else {
            Menu {
                Picker("Maszyna lub wariant", selection: Binding(get: { item.variant }, set: { store.setVariant($0, for: item) })) {
                    Text("Bez nazwy maszyny").tag("")
                    ForEach(known.contains(item.variant) || item.variant.isEmpty ? known : known + [item.variant], id: \.self) { Text($0).tag($0) }
                }
                Button("Inna…", systemImage: "pencil", action: ask)
            } label: { Label(item.variant.isEmpty ? "Maszyna lub wariant" : "Maszyna: \(item.variant)", systemImage: "gearshape.2") }
        }
    }

    private var menu: some View {
        Menu {
            if workout.endedAt == nil { Button("Zamień", systemImage: "arrow.left.arrow.right") { isSwapping = true } }
            Button("Dodaj notatkę", systemImage: "note.text") { showsNotes = true }
            machineMenu
            if item.kind.weightLabel != nil { stepMenu }
            Picker("Przerwa", systemImage: "timer", selection: Binding(get: { item.restSeconds }, set: { store.setRest($0, for: item) })) {
                Text("Bez przerwy").tag(0)
                ForEach([30, 45, 60, 90, 120, 150, 180, 240, 300], id: \.self) { Text(NumberText.duration($0)).tag($0) }
            }
            .pickerStyle(.menu)
            Button("Usuń ćwiczenie", systemImage: "trash", role: .destructive) {
                if item.orderedSets.contains(where: \.isCompleted) { confirmsRemoval = true } else { withAnimation(Motion.change) { store.remove(item) } }
            }
        } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle()) }
            .accessibilityLabel("Opcje ćwiczenia \(item.exerciseName)")
    }
}

/// The muscles of the exercise. They fill up with the ticked sets, which shows how much of the exercise is done and not how hard a muscle worked.
private struct WorkingMuscles: View {
    let item: WorkoutExercise
    @Environment(AppSettings.self) private var settings

    var body: some View {
        let roles = settings.highlighter.byRole(ExerciseCatalog.definition(item.exerciseSlug)?.muscles ?? item.exercise?.involvements ?? [])
        let sets = item.orderedSets, share = sets.isEmpty ? 0 : Double(sets.count(where: \.isCompleted)) / Double(sets.count)
        if let strongest = roles.values.max() {
            let side = BodySide.allCases.max { size(roles, strongest, on: $0) < size(roles, strongest, on: $1) } ?? .front
            MuscleFigure(side: side, intensities: roles.mapValues { $0 * (0.22 + 0.78 * share) })
                .frame(width: 34, height: 64)
                .padding(4)
                .background(StageBackground().clipShape(.rect(cornerRadius: Space.smallRadius)))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
    /// How much of the main muscles can be seen from this side.
    private func size(_ roles: [MuscleGroup: Double], _ strongest: Double, on side: BodySide) -> Double {
        Anatomy.layers(side).filter { roles[$0.muscle] == strongest }.reduce(0) { $0 + $1.width * $1.height }
    }
}

/// Exercises for the same muscles, for when the machine is taken.
private struct SwapSheet: View {
    let item: WorkoutExercise
    let workout: Workout
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Exercise> { !$0.isArchived }, sort: \Exercise.name) private var exercises: [Exercise]
    @State private var options: (known: [Exercise], new: [Exercise]) = ([], [])
    @State private var isReady = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Zajęte").font(.footnote).foregroundStyle(Color.forgeSecondary)
                        Text(item.exerciseName).font(.headline)
                        Text(item.exercise?.primaryMuscleNames ?? "").font(.footnote).foregroundStyle(Color.forgeAccentText)
                    }
                    .accessibilityElement(children: .combine)
                    .listRowBackground(Color.forgeCard)
                }
                if !options.known.isEmpty { Section("Już to robisz") { ForEach(options.known) { row($0) } } }
                if !options.new.isEmpty { Section("Te same mięśnie") { ForEach(options.new) { row($0) } } }
                if let gym = settings.gym, let taken = item.exercise, !gym.missing.contains(taken.slug) {
                    Section {
                        Button("Nie ma jej w „\(gym.name)”") { settings.updateGym { $0.missing.insert(taken.slug) } }.foregroundStyle(Color.forgeAccentText).listRowBackground(Color.forgeCard)
                    } footer: { Text("Zniknie z wyboru ćwiczeń w tej siłowni. Przywrócisz ją w Profil → Siłownia.") }
                }
                Section {} footer: {
                    Text(isReady && options.known.isEmpty && options.new.isEmpty ? "Nie ma w FORGE innego ćwiczenia na te mięśnie. Możesz dodać własne przez „Dodaj ćwiczenie”."
                        : "Serie z wynikiem zostają przy starym ćwiczeniu. Zamieniasz tylko te, których jeszcze nie zrobiono.")
                }
            }
            .forgeScreen()
            .navigationTitle("Zamień ćwiczenie")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() } } }
            .onAppear(perform: find)
        }
        .tint(Color.forgeAccentText)
    }

    private func row(_ exercise: Exercise) -> some View {
        Button {
            withAnimation(Motion.change) { _ = store.swap(item, for: exercise) }
            dismiss()
        } label: {
            HStack {
                ExerciseLabel(exercise: exercise, note: note(exercise))
                Spacer()
                Text("Zamień").font(.subheadline.weight(.semibold)).foregroundStyle(Color.forgeAccentText)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("swapFor")
        .listRowBackground(Color.forgeCard)
    }
    private func note(_ exercise: Exercise) -> String? {
        guard let last = store.previousPerformance(of: exercise.slug, before: workout),
              let best = last.kind == .assisted ? last.sets.min(by: { $0.weightKg < $1.weightKg }) : last.sets.max(by: { ($0.weightKg, $0.reps, $0.seconds) < ($1.weightKg, $1.reps, $1.seconds) }) else { return nil }
        return "Ostatnio \(settings.describe(best, kind: last.kind)) · \(exercise.equipment.title)"
    }

    /// Once, so that the list doesn't change under the finger.
    private func find() {
        guard !isReady, let taken = item.exercise else { return isReady = true }
        func option(_ e: Exercise) -> Swap.Option { .init(id: e.slug, kind: e.kind, muscles: ExerciseCatalog.definition(e.slug)?.muscles ?? e.involvements) }
        let here = exercises.filter { settings.gym?.has($0.slug, $0.equipment) != false }
        let found = Swap.options(for: option(taken), in: here.map(option), alreadyInWorkout: Set(workout.orderedItems.map(\.exerciseSlug)), sessions: store.sessions)
        let bySlug = Dictionary(exercises.map { ($0.slug, $0) }) { first, _ in first }
        options = (found.known.compactMap { bySlug[$0] }, found.new.compactMap { bySlug[$0] })
        isReady = true
    }
}

private extension WorkoutSet {
    /// An empty field with a hint means "same as last time".
    func takeHint(_ hint: SetRecord?, kind: ExerciseKind) {
        guard !isCompleted, let hint else { return }
        if kind.usesReps, reps == 0 { reps = hint.reps }
        // The distance only together with the time: last time's kilometres don't belong to other minutes.
        if !kind.usesReps, seconds == 0 {
            seconds = hint.seconds
            if distanceMeters == nil { distanceMeters = hint.distanceMeters }
        }
    }
}

/// The box of a set or of a whole exercise: empty, or lime with a tick.
struct TickBox: View {
    let isOn: Bool
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10).strokeBorder(Color.forgeTick, lineWidth: 1.6).opacity(isOn ? 0 : 1)
            if isOn { LimeSurface(radius: 10) }
            Image(systemName: "checkmark").font(.footnote.weight(.heavy)).foregroundStyle(Color.forgeOnAccent).opacity(isOn ? 1 : 0)
        }
        .frame(width: 32, height: 32)
    }
}

/// A set of the running workout. The one to do next is open, with big numbers and one button. The others take one line.
private struct LiveSetRow: View {
    @Bindable var set: WorkoutSet
    let item: WorkoutExercise
    let number: Int
    let hint: SetRecord?
    let hintDate: Date?
    let isOpen: Bool
    /// Counts the times the whole exercise got done.
    let finished: Int
    /// Opens a set, or the next one to do.
    let onFocus: (UUID?) -> Void
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var rejected = 0
    @State private var light = 0
    @Namespace private var space
    private let effects = LightEffects()
    private var kind: ExerciseKind { item.kind }

    var body: some View {
        // What goes away fades at once, so that two rows are never read over each other.
        let swap = AnyTransition.asymmetric(insertion: .opacity, removal: .opacity.animation(Motion.leave))
        Group { if isOpen { open.transition(swap) } else { line.transition(swap) } }
            .touch(.impact, trigger: set.isCompleted) { set.isCompleted }
            .touch(.error, trigger: rejected)
    }

    // MARK: One line

    private var line: some View {
        HStack(spacing: 0) {
            options { Text(set.isWarmup ? "R" : "\(number)").font(.subheadline.weight(.semibold)).foregroundStyle(set.isWarmup ? Color.forgeWarning : Color.forgeSecondary).frame(width: 40, height: 48).contentShape(Rectangle()) }
            Button { withAnimation(Motion.change) { onFocus(set.id) } } label: {
                Text(summary).font(.forgeValue).monospacedDigit().foregroundStyle(set.isCompleted ? Color.forgeText : Color.forgeSecondary)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(set.isWarmup ? "Rozgrzewka" : "Seria \(number)"): \(summary)")
            .accessibilityHint("Otwiera serię do zmiany")
            if set.isCompleted, !set.isWarmup, kind != .cardio { effort }
            Button(action: toggle) {
                TickBox(isOn: set.isCompleted).matchedGeometryEffect(id: "tick", in: space).frame(width: 50, height: 48).contentShape(Rectangle())
            }
            .buttonStyle(.forgeTile)
            .lightPop(light, scale: 1.2, delay: 0.16)
            .overlay { Sparks(trigger: light, count: 12, radius: 40, delay: 0.16, hasRing: true) }
            .overlay { Sparks(trigger: finished, count: 12, radius: 50, delay: 0.75, hasRing: true) }
            .accessibilityLabel(set.isCompleted ? "Seria \(number) wykonana" : "Odhacz serię \(number)")
            .accessibilityIdentifier("complete")
        }
        .background(Color.forgeRaised.opacity(set.isCompleted ? 0.55 : 0.3), in: .rect(cornerRadius: Space.smallRadius))
        .overlay { LightSweep(trigger: light, delay: 0.12, isReversed: true, strength: 0.5) }
    }

    /// How hard it was, one tap away.
    private var effort: some View {
        Menu { effortPicker } label: {
            Text(set.rpe.map { "RPE \(NumberText.short($0))" } ?? "RPE").font(.forgeLabel).foregroundStyle(set.rpe == nil ? Color.forgeSecondary.opacity(0.8) : Color.forgeSecondary)
                .padding(.horizontal, Space.s).frame(minWidth: 52, minHeight: 48).contentShape(Rectangle())
        }
        .accessibilityLabel("RPE serii \(number)")
        .accessibilityValue(set.rpe.map { NumberText.short($0) } ?? "nie podano")
        .accessibilityIdentifier("effort")
    }
    private var effortPicker: some View {
        Picker("RPE", selection: Binding(get: { set.rpe }, set: { set.rpe = $0; store.save() })) {
            Text("Bez RPE").tag(Double?.none)
            ForEach([6, 6.5, 7, 7.5, 8, 8.5, 9, 9.5, 10], id: \.self) { Text(NumberText.short($0)).tag(Double?.some($0)) }
        }
    }

    /// What was done, or what last time suggests.
    private var summary: String {
        var record = set.record
        if kind.usesReps, record.reps == 0 { record.reps = hint?.reps ?? 0 }
        if !kind.usesReps, record.seconds == 0 { (record.seconds, record.distanceMeters) = (hint?.seconds ?? 0, record.distanceMeters ?? hint?.distanceMeters) }
        if kind.usesReps, record.reps == 0 { return kind.weightLabel == nil ? "–" : "\(settings.weight(record.weightKg, decimals: 2)) × –" }
        if !kind.usesReps, record.seconds == 0 { return "–" }
        return settings.describe(record, kind: kind)
    }

    // MARK: Open

    private var open: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(spacing: Space.s) {
                options {
                    HStack(spacing: 5) {
                        Text(set.isWarmup ? "Rozgrzewka" : "Seria \(number)").font(.subheadline.weight(.semibold)).foregroundStyle(set.isWarmup ? Color.forgeWarning : Color.forgeText)
                        Image(systemName: "chevron.down").font(.caption2.weight(.bold)).foregroundStyle(Color.forgeSecondary)
                    }
                    .frame(minHeight: 36).contentShape(Rectangle().inset(by: -4))
                }
                Spacer(minLength: 0)
                if let hint { Text((hintDate.map { "\($0.formatted(.dateTime.day().month())): " } ?? "") + settings.describe(hint, kind: kind)).font(.forgeLabel).monospacedDigit().foregroundStyle(Color.forgeSecondary).lineLimit(1).minimumScaleFactor(0.7).accessibilityLabel("Poprzednio \(settings.describe(hint, kind: kind))") }
            }
            .padding(.horizontal, Space.s)
            let layout = typeSize >= .accessibility2 ? AnyLayout(VStackLayout(spacing: Space.s)) : AnyLayout(HStackLayout(spacing: Space.s))
            layout { panels }
            if kind == .cardio { TimerButton(set: set) }
            Button(action: toggle) {
                Label(set.isCompleted ? "Zapisz zmiany" : "Zalicz serię", systemImage: "checkmark").font(.headline).foregroundStyle(set.isCompleted ? Color.forgeText : Color.forgeOnAccent)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background { if set.isCompleted { RoundedRectangle(cornerRadius: Space.control).fill(Color.forgeRaised) } else { LimeSurface(radius: Space.control).matchedGeometryEffect(id: "tick", in: space) } }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.forgeTile)
            .accessibilityLabel(set.isCompleted ? "Zapisz zmiany serii \(number)" : "Odhacz serię \(number)")
            .accessibilityIdentifier("complete")
        }
        .padding(Space.s)
        .background { RoundedRectangle(cornerRadius: Space.control + 2).fill(LinearGradient(colors: [.forgeRaised, .forgeRaised.opacity(0.6)], startPoint: .top, endPoint: .bottom)) }
        .overlay { RoundedRectangle(cornerRadius: Space.control + 2).strokeBorder(Color.forgeAccent.opacity(0.4), lineWidth: 1).allowsHitTesting(false) }
    }

    @ViewBuilder private var panels: some View {
        let unit = settings.values.weightUnit
        if let label = kind.weightLabel {
            let step = store.weightStep(for: item) ?? Coach.increment(item.record, unit)
            panel(label, id: "weight", unit: unit.rawValue + (item.isPerSide ? "/str." : ""), value: unit.fromKg(set.weightKg), placeholder: hint.map { NumberText.short(unit.fromKg($0.weightKg), decimals: 2) } ?? "0",
                  decimals: 2, maximum: 2000, step: settings.weight(step), set: { set.weightKg = unit.toKg($0) }) { way in withAnimation(Motion.change) { store.nudge(set, by: step * way) } }
        }
        if kind.usesReps {
            panel("Powtórzenia", id: "reps", unit: "powt.", value: Double(set.reps), placeholder: hint.map { "\($0.reps)" } ?? "0", decimals: 0, maximum: 999, step: "jedno powtórzenie",
                  set: { set.reps = Int($0) }) { set.reps = min(999, max(0, (set.reps == 0 ? hint?.reps ?? 0 : set.reps) + Int($0))) }
        } else if kind == .cardio {
            panel("Czas", id: "minutes", unit: "min", value: Double(set.seconds) / 60, placeholder: hint.map { NumberText.short(Double($0.seconds) / 60) } ?? "0", decimals: 1, maximum: 600, step: "minutę",
                  set: { set.seconds = Int(($0 * 60).rounded()) }) { set.seconds = min(36_000, max(0, (set.seconds == 0 ? hint?.seconds ?? 0 : set.seconds) + 60 * Int($0))) }
            panel("Dystans", id: "distance", unit: settings.distanceUnit, value: settings.displayDistance(set.distanceMeters ?? 0), placeholder: hint?.distanceMeters.map { NumberText.short(settings.displayDistance($0), decimals: 2) } ?? "0",
                  decimals: 2, maximum: 1000, step: "0,1 \(settings.distanceUnit)", set: { set.distanceMeters = $0 > 0 ? settings.storedDistance($0) : nil }) {
                let new = max(0, ((settings.displayDistance(set.distanceMeters ?? hint?.distanceMeters ?? 0) + 0.1 * $0) * 100).rounded() / 100)
                set.distanceMeters = new > 0 ? settings.storedDistance(new) : nil
            }
        } else {
            panel("Czas", id: "seconds", unit: "s", value: Double(set.seconds), placeholder: hint.map { "\($0.seconds)" } ?? "0", decimals: 0, maximum: 36_000, step: "5 sekund",
                  set: { set.seconds = Int($0) }) { set.seconds = min(36_000, max(0, (set.seconds == 0 ? hint?.seconds ?? 0 : set.seconds) + 5 * Int($0))) }
        }
    }

    /// A number between minus and plus. A tap on the number itself types it.
    private func panel(_ label: String, id: String, unit: String, value: Double, placeholder: String, decimals: Int, maximum: Double, step: String, set: @escaping (Double) -> Void, nudge: @escaping (Double) -> Void) -> some View {
        HStack(spacing: 0) {
            nudgeButton("minus", "Mniej o \(step)") { nudge(-1) }
            VStack(spacing: 0) {
                NumberField(label: label, value: value, placeholder: placeholder, decimals: decimals, maximum: maximum, rolls: true, onChange: set)
                    .font(.forgeNumber).monospacedDigit().multilineTextAlignment(.center).minimumScaleFactor(0.5).accessibilityIdentifier(id)
                Text(unit).font(.caption.weight(.medium)).foregroundStyle(Color.forgeSecondary).accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity)
            nudgeButton("plus", "Więcej o \(step)") { nudge(1) }
        }
        .frame(minHeight: 76)
        .background(Color.forgeSunken, in: .rect(cornerRadius: Space.control - 2))
        .overlay { RoundedRectangle(cornerRadius: Space.control - 2).strokeBorder(Color.forgeHairline, lineWidth: 1).allowsHitTesting(false) }
    }
    private func nudgeButton(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        // With the keyboard up the field would keep the typed text.
        Button { hideKeyboard(); action() } label: { Image(systemName: icon).font(.headline).foregroundStyle(Color.forgeText).frame(width: 44).frame(maxHeight: .infinity).contentShape(Rectangle()) }
            .buttonStyle(.forgeTile)
            .buttonRepeatBehavior(.enabled)
            .accessibilityLabel(label)
    }

    // MARK: Actions

    private func options(@ViewBuilder _ label: () -> some View) -> some View {
        Menu {
            Toggle("Rozgrzewka", systemImage: "flame", isOn: Binding(get: { set.isWarmup }, set: { set.isWarmup = $0; store.save() }))
            if kind != .cardio { effortPicker.pickerStyle(.menu) }
            Button("Usuń serię", systemImage: "trash", role: .destructive) {
                onFocus(nil)
                withAnimation(Motion.change) { store.deleteWithUndo(set) }
            }
        } label: { label() }
            .accessibilityLabel(set.isWarmup ? "Rozgrzewka, opcje" : "Seria \(number), opcje")
    }

    private func toggle() {
        hideKeyboard()
        // An open set that is already done was only corrected.
        if isOpen, set.isCompleted {
            store.save()
            return withAnimation(Motion.change) { onFocus(nil) }
        }
        if store.cardioTimer?.setID == set.id { store.parkTimer() }
        set.takeHint(hint, kind: kind)
        withAnimation(effects.isOn ? Motion.complete : Motion.fade) {
            if store.toggle(set) { onFocus(nil) } else {
                rejected += 1
                onFocus(set.id)
            }
        }
        if set.isCompleted, effects.isOn { light += 1 }
    }
}

/// A set of a finished workout: everything can be corrected in place.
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
                Button("Usuń serię", systemImage: "trash", role: .destructive) { withAnimation(Motion.change) { store.deleteWithUndo(set) } }
            } label: {
                VStack(spacing: 0) {
                    Text(set.isWarmup ? "R" : "\(number)").font(.headline)
                    if let rpe = set.rpe { Text("@\(NumberText.short(rpe))").font(.caption2.weight(.semibold)) }
                }
                .foregroundStyle(set.isWarmup ? Color.forgeWarning : Color.forgeText)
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
            } else if kind == .cardio {
                field("Czas", unit: "min", value: Double(set.seconds) / 60, placeholder: hint.map { NumberText.short(Double($0.seconds) / 60) } ?? "0", decimals: 1, maximum: 600) {
                    set.seconds = Int(($0 * 60).rounded())
                }
                .accessibilityIdentifier("minutes")
                field("Dystans", unit: settings.distanceUnit, value: settings.displayDistance(set.distanceMeters ?? 0),
                      placeholder: hint?.distanceMeters.map { NumberText.short(settings.displayDistance($0), decimals: 2) } ?? "0", decimals: 2, maximum: 1000) {
                    set.distanceMeters = $0 > 0 ? settings.storedDistance($0) : nil
                }
                .accessibilityIdentifier("distance")
            } else {
                field("Czas", unit: "s", value: Double(set.seconds), placeholder: hint.map { "\($0.seconds)" } ?? "0", decimals: 0, maximum: 36_000) {
                    set.seconds = Int($0)
                }
            }

            Button(action: complete) {
                TickBox(isOn: set.isCompleted).frame(width: 48, height: 46).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(set.isCompleted ? "Seria \(number) wykonana" : "Odhacz serię \(number)")
            .accessibilityIdentifier("complete")
        }
        .touch(.impact, trigger: set.isCompleted) { set.isCompleted }
        .touch(.error, trigger: rejected)
    }

    private func complete() {
        set.takeHint(hint, kind: kind)
        withAnimation(Motion.change) { if !store.toggle(set) { rejected += 1 } }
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
    @Environment(AppSettings.self) private var settings
    private let effects = LightEffects()
    var body: some View {
        if let rest = store.rest {
            let isLit = effects.isOn
            TimelineView(RestSchedule(endsAt: rest.endsAt, isLit: isLit)) { timeline in
                let left = rest.endsAt.timeIntervalSince(timeline.date)
                let total = max(1, rest.endsAt.timeIntervalSince(rest.startedAt))
                let beat = isLit ? RestLight.beat(left: left) : 0
                let isLast = left <= Double(RestLight.seconds)
                VStack(spacing: Space.m) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Space.s) { clock(left, beat, isLast).fixedSize(); Spacer(minLength: 0); controls }
                        VStack(alignment: .leading, spacing: Space.s) { clock(left, beat, isLast); HStack(spacing: Space.s) { controls } }
                    }
                    TickScale(value: max(0, left / total), isLit: true).frame(height: 15).shadow(color: .forgeAccent.opacity(beat), radius: 8)
                }
                .padding(Space.l)
                .overlay { if isLit, RestLight.isRunning(left: left) { RestGlow(left: left) } }
                .onChange(of: left <= 0) { _, isOver in if isOver { Haptics.restEnd() } }
            }
            .background(.ultraThinMaterial, in: .rect(cornerRadius: Space.radius))
            .overlay { RoundedRectangle(cornerRadius: Space.radius).strokeBorder(LinearGradient(colors: [.forgeTopEdge, .forgeHairline], startPoint: .top, endPoint: .center), lineWidth: 1).allowsHitTesting(false) }
            .padding(.horizontal, Space.m)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    /// The set that waits at the end of the rest.
    private var next: String? {
        let _ = store.changes
        let items = store.active?.orderedItems ?? []
        let item = items.first { item in item.orderedSets.contains(where: \.isCompleted) && !item.orderedSets.allSatisfy(\.isCompleted) } ?? items.first { !$0.orderedSets.allSatisfy(\.isCompleted) }
        guard let item, let set = item.orderedSets.first(where: { !$0.isCompleted }), item.kind.usesReps else { return nil }
        // Repetitions may still be open, then the weight alone says what to set up.
        guard set.reps > 0 else { return set.weightKg > 0 && item.kind == .weighted ? settings.weight(set.weightKg, decimals: 2) : nil }
        return settings.describe(set.record, kind: item.kind)
    }

    private func clock(_ left: TimeInterval, _ beat: Double, _ isLast: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(left > 0 ? "Przerwa" + (next.map { ", potem \($0)" } ?? "") : "Czas na serię" + (next.map { ": \($0)" } ?? "")).font(.forgeLabel).monospacedDigit().foregroundStyle(left > 0 ? Color.forgeSecondary : Color.forgeAccentText)
            Text(NumberText.duration(max(0, Int(left.rounded(.up))))).font(.forgeHero).monospacedDigit().lineLimit(1)
                .foregroundStyle(isLast ? Color.forgeAccentText : Color.forgeText)
                .scaleEffect(1 + 0.12 * beat, anchor: .leading)
        }
    }
    /// Whole 44-point fields, easy to hit between sets.
    @ViewBuilder private var controls: some View {
        control("−15", label: "−15 s") { store.extendRest(by: -15) }
        control("+15", label: "+15 s") { store.extendRest(by: 15) }
        control("Pomiń", label: "Pomiń") { withAnimation(Motion.change) { store.stopRest() } }
    }
    private func control(_ title: String, label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).fixedSize().foregroundStyle(Color.forgeText)
                .padding(.horizontal, 10).frame(minWidth: 48, minHeight: 44).background(Color.forgeText.opacity(0.08), in: .rect(cornerRadius: Space.smallRadius)).contentShape(Rectangle())
        }
        .buttonStyle(.forgeTile)
        .accessibilityLabel(label)
    }
}

/// The light on the countdown at one moment.
private struct RestGlow: View {
    let left: Double
    var body: some View {
        let after = -left
        ZStack {
            if after > 0, after < 0.65 { SweepBand(progress: after / 0.65, strength: 0.4).clipShape(.rect(cornerRadius: Space.radius)) }
            LightOutline(end: RestLight.frame(left: left), flare: after > 0 ? max(0, 1 - after / 0.6) : 0)
                .opacity(after > 0 ? min(1, max(0, (RestLight.afterglow - after) / 0.5)) : 1)
            if after > 0, after < 1.2 { Embers(progress: after / 1.2, points: [0.1, 0.3, 0.5, 0.7, 0.9].map { UnitPoint(x: $0, y: 0.94) }, rise: 90) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
