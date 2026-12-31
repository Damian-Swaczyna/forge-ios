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
                            TimelineView(.periodic(from: workout.startedAt, by: 1)) { timeline in
                                Text(NumberText.duration(Int(timeline.date.timeIntervalSince(workout.startedAt)))).font(.headline).monospacedDigit()
                            }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Zakończ") {
                                hideKeyboard()
                                store.parkTimer()
                                if WorkoutStore.unticked(workout).isEmpty { confirmsFinish = true } else { asksAboutUnticked = true }
                            }
                            .fontWeight(.semibold)
                            .disabled(!workout.hasCompletedSets && WorkoutStore.unticked(workout).isEmpty)
                        }
                    }
                    .safeAreaInset(edge: .bottom) { RestBar() }
                    .confirmationDialog("Zakończyć trening?", isPresented: $confirmsFinish, titleVisibility: .visible) {
                        Button("Zakończ i zapisz") { withAnimation { finished = store.finish() } }
                        Button("Ćwicz dalej", role: .cancel) {}
                    } message: { Text("Puste serie nie zostaną zapisane.") }
                    .confirmationDialog("Nie wszystkie wpisane serie zostały oznaczone jako wykonane. Co chcesz zrobić?", isPresented: $asksAboutUnticked, titleVisibility: .visible) {
                        let open = WorkoutStore.unticked(workout).count
                        Button("Zakończ i zachowaj \(Plural.setsAsObject(open))") { withAnimation { finished = store.finish(keepingUnticked: true) } }
                        if workout.hasCompletedSets { Button("Usuń nieukończone i zakończ", role: .destructive) { confirmsDropping = true } }
                        // Without the cancel role: iOS 26 hides such a button here, and going back has to be a visible choice.
                        Button("Wróć do treningu") {}
                    }
                    .alert("Usunąć \(Plural.setsAsObject(WorkoutStore.unticked(workout).count))?", isPresented: $confirmsDropping) {
                        Button("Usuń i zakończ", role: .destructive) { withAnimation { finished = store.finish() } }
                        Button("Wróć do treningu", role: .cancel) {}
                    } message: { Text("Wpisane, ale nieodhaczone wyniki znikną z tego treningu. Tego nie da się cofnąć.") }
            } else {
                Color.forgeBackground.onAppear { dismiss() }
            }
        }
        .tint(Color.forgeAccentText)
        .fullScreenCover(isPresented: $router.isTimerOpen) { CardioTimerView().preferredColorScheme(settings.values.theme.colorScheme) }
        .sensoryFeedback(.success, trigger: finished != nil)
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
struct WorkoutEditor: View {
    @Bindable var workout: Workout
    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var isPicking = false
    @State private var isReordering = false
    @State private var confirmsDiscard = false

    var body: some View {
        let _ = store.changes
        ScrollView {
            LazyVStack(spacing: Space.l) {
                VStack(alignment: .leading, spacing: Space.s) {
                    TextField("Nazwa treningu", text: $workout.name).font(.title2.bold())
                    TextField("Notatki", text: $workout.notes, axis: .vertical).font(.subheadline).foregroundStyle(Color.forgeSecondary)
                }
                .padding(.horizontal, Space.xs)

                if workout.endedAt == nil { AppleWorkoutCard(workout: workout) } else { TimeCard(workout: workout) }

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

/// What most often changes between sets, under the next open set: weight in steps, warm-up, and the effort of the last set.
private struct QuickBar: View {
    let set: WorkoutSet
    let item: WorkoutExercise
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings

    var body: some View {
        let unit = settings.values.weightUnit
        let step = store.weightStep(for: item) ?? Coach.increment(item.record, unit)
        HStack(spacing: Space.s) {
            if item.kind.weightLabel != nil {
                button("−\(NumberText.short(unit.fromKg(step), decimals: 2))", label: "Mniej o \(settings.weight(step))") { store.nudge(set, by: -step) }
                    .disabled(set.weightKg <= 0)
                button("+\(NumberText.short(unit.fromKg(step), decimals: 2))", label: "Więcej o \(settings.weight(step))") { store.nudge(set, by: step) }
            }
            button(set.isWarmup ? "Rozgrzewka ✓" : "Rozgrzewka", label: set.isWarmup ? "To rozgrzewka" : "Oznacz jako rozgrzewkę") {
                set.isWarmup.toggle()
                store.save()
            }
            if let last = item.orderedSets.last(where: { $0.isCompleted && !$0.isWarmup }) {
                Menu {
                    Picker("RPE ostatniej serii", selection: Binding(get: { last.rpe }, set: { last.rpe = $0; store.save() })) {
                        Text("Bez RPE").tag(Double?.none)
                        ForEach([6, 6.5, 7, 7.5, 8, 8.5, 9, 9.5, 10], id: \.self) { Text(NumberText.short($0)).tag(Double?.some($0)) }
                    }
                } label: { chip(last.rpe.map { "RPE \(NumberText.short($0))" } ?? "RPE") }
                    .accessibilityLabel("RPE ostatniej serii")
            }
        }
        .buttonStyle(.plain)
    }
    private func button(_ title: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { chip(title) }.accessibilityLabel(label)
    }
    private func chip(_ title: String) -> some View {
        Text(title).font(.footnote.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            .foregroundStyle(Color.forgeText)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Color.forgeRaised, in: .rect(cornerRadius: Space.smallRadius))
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
                Text("objętość, serie \(working.count(where: \.isCompleted)) / \(working.count)").font(.forgeLabel).monospacedDigit().foregroundStyle(Color.forgeSecondary).contentTransition(.numericText())
            }
            Spacer(minLength: 0)
            if past.count > 1 { VolumeLine(values: past + [kg]).frame(width: 110, height: 40).accessibilityHidden(true) }
        }
        .animation(effects.isOn ? .smooth(duration: 0.8) : nil, value: kg)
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
            context.stroke(path, with: .color(.forgeAccentText), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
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
    private let effects = LightEffects()

    var body: some View {
        let _ = store.changes
        let ticked = item.orderedSets.count(where: \.isCompleted)
        let previous = store.previousPerformance(of: item.exerciseSlug, kind: item.kind, variant: item.variant, before: workout)
        VStack(alignment: .leading, spacing: Space.m) {
            HStack(alignment: .top) {
                Button { showsInfo = true } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.exerciseName).font(.headline).multilineTextAlignment(.leading)
                        Text(item.exercise?.primaryMuscleNames ?? "").font(.footnote).foregroundStyle(Color.forgeAccentText)
                        if !item.variant.isEmpty { Text(item.variant).font(.footnote).foregroundStyle(Color.forgeSecondary) }
                    }
                }
                .buttonStyle(.plain)
                .disabled(item.exercise == nil)
                .accessibilityHint("Pokazuje historię i technikę")
                Spacer()
                if item.exercise?.equipment == .barbell, item.kind == .weighted {
                    Button { showsPlates = true } label: {
                        Text("Talerze").font(.footnote.weight(.semibold)).foregroundStyle(Color.forgeAccentText).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("plates")
                }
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

            if let target = store.target(for: item.exerciseSlug, in: workout) {
                Text("Plan: \(target.text)").font(.footnote).monospacedDigit().foregroundStyle(Color.forgeSecondary)
            }

            if workout.endedAt == nil, let step = store.nextStep(for: item.exerciseSlug, kind: item.kind, variant: item.variant, before: workout) {
                HStack {
                    Label("Cel: \(settings.describe(step))", systemImage: "target").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Color.forgeAccentText)
                    Spacer()
                    if step.kind.usesReps, item.orderedSets.contains(where: { !$0.isCompleted && !$0.isWarmup && $0.weightKg != step.weightKg }) {
                        Button("Ustaw ciężar") { store.apply(step, to: item) }.font(.subheadline).tint(Color.forgeAccentText).frame(minHeight: 36)
                    }
                }
            }

            if workout.endedAt == nil { MachineHint(item: item, workout: workout) }

            if showsNotes || !item.notes.isEmpty {
                TextField("Notatka do ćwiczenia", text: $item.notes, axis: .vertical).font(.subheadline)
                    .padding(Space.m).background(Color.forgeRaised, in: .rect(cornerRadius: Space.smallRadius))
            }

            VStack(spacing: Space.s) {
                let sets = item.orderedSets
                // Only in the running workout. In history the fields are enough.
                let next = workout.endedAt == nil ? sets.first { !$0.isCompleted } : nil
                ForEach(sets) { set in
                    let index = sets.prefix { $0.id != set.id }.filter { !$0.isWarmup }.count
                    SetRow(set: set, kind: item.kind, number: index + 1, isPerSide: item.isPerSide,
                           hint: previous.flatMap { $0.sets.indices.contains(index) ? $0.sets[index] : nil }, finished: finished)
                    if set.id == next?.id {
                        if item.kind == .cardio { TimerButton(set: set) }
                        QuickBar(set: set, item: item)
                    }
                }
            }

            if workout.endedAt == nil, ticked > 0, item.kind == .weighted { LiveVolume(item: item, workout: workout) }

            if let deleted = store.deletedSet, deleted.itemID == item.id {
                UndoBar(text: deleted.reps == 0 && deleted.seconds == 0 ? "Usunięto pustą serię." : "Usunięto serię: \(settings.describe(SetRecord(weightKg: deleted.weightKg, reps: deleted.reps, seconds: deleted.seconds, distanceMeters: deleted.distanceMeters), kind: item.kind)).") { withAnimation(.snappy) { _ = store.undoDelete() } }
            }

            if store.warmUp(for: item).isEmpty { addButton } else {
                // One under the other when large text doesn't fit side by side.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Space.s) { warmUpButton; addButton }
                    VStack(spacing: Space.s) { warmUpButton; addButton }
                }
            }
        }
        .forgeCard()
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
            Button("Usuń", role: .destructive) { withAnimation(.snappy) { store.remove(item) } }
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
                    ExerciseDetailView(exercise: exercise)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Zamknij") { showsInfo = false } } }
                }
            }
        }
    }

    private var warmUpButton: some View {
        Button { withAnimation(.snappy) { store.addWarmUp(to: item) } } label: { Text("Dodaj rozgrzewkę").lineLimit(1) }.buttonStyle(.forgeSecondary).accessibilityIdentifier("addWarmUp")
    }
    private var addButton: some View {
        Button { withAnimation(.snappy) { store.addSet(to: item) } } label: { Label("Dodaj serię", systemImage: "plus").lineLimit(1) }.buttonStyle(.forgeSecondary)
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
                if item.orderedSets.contains(where: \.isCompleted) { confirmsRemoval = true } else { withAnimation(.snappy) { store.remove(item) } }
            }
        } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle()) }
            .accessibilityLabel("Opcje ćwiczenia \(item.exerciseName)")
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
            withAnimation(.snappy) { _ = store.swap(item, for: exercise) }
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

struct SetRow: View {
    @Bindable var set: WorkoutSet
    let kind: ExerciseKind
    let number: Int
    let isPerSide: Bool
    let hint: SetRecord?
    /// Counts the times the whole exercise got done.
    var finished = 0
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @State private var rejected = 0
    @State private var light = 0
    private let effects = LightEffects()

    var body: some View {
        HStack(spacing: Space.s) {
            Menu {
                Toggle("Rozgrzewka", systemImage: "flame", isOn: $set.isWarmup)
                Picker("RPE", selection: $set.rpe) {
                    Text("Bez RPE").tag(Double?.none)
                    ForEach([6, 6.5, 7, 7.5, 8, 8.5, 9, 9.5, 10], id: \.self) { Text(NumberText.short($0)).tag(Double?.some($0)) }
                }
                .pickerStyle(.menu)
                Button("Usuń serię", systemImage: "trash", role: .destructive) { withAnimation(.snappy) { store.deleteWithUndo(set) } }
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
                Image(systemName: "checkmark").font(.headline)
                    .foregroundStyle(set.isCompleted ? Color.forgeOnAccent : Color.forgeSecondary)
                    .frame(width: 48, height: 46)
                    .background(set.isCompleted ? Color.forgeAccent : Color.forgeRaised, in: .rect(cornerRadius: Space.smallRadius))
            }
            .buttonStyle(.plain)
            .lightPop(light, scale: 1.12)
            .overlay { Sparks(trigger: light, count: 12, radius: 44, hasRing: true) }
            .overlay { Sparks(trigger: finished, count: 12, radius: 54, delay: 0.75, hasRing: true) }
            .accessibilityLabel(set.isCompleted ? "Seria \(number) wykonana" : "Odhacz serię \(number)")
            .accessibilityIdentifier("complete")
        }
        .overlay { LightSweep(trigger: light, isReversed: true, strength: 0.55) }
        .sensoryFeedback(.impact, trigger: set.isCompleted) { _, new in new }
        .sensoryFeedback(.error, trigger: rejected)
    }

    private func complete() {
        if store.cardioTimer?.setID == set.id { store.parkTimer() }
        // An empty field with a hint means "same as last time".
        if !set.isCompleted, let hint {
            if kind.usesReps, set.reps == 0 { set.reps = hint.reps }
            // The distance only together with the time: last time's kilometres don't belong to other minutes.
            if !kind.usesReps, set.seconds == 0 {
                set.seconds = hint.seconds
                if set.distanceMeters == nil { set.distanceMeters = hint.distanceMeters }
            }
        }
        withAnimation(.snappy) { if !store.toggle(set) { rejected += 1 } }
        if set.isCompleted, effects.isOn { light += 1 }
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
    private let effects = LightEffects()
    var body: some View {
        if let rest = store.rest {
            let isLit = effects.isOn
            TimelineView(RestSchedule(endsAt: rest.endsAt, isLit: isLit)) { timeline in
                let left = rest.endsAt.timeIntervalSince(timeline.date)
                let total = max(1, rest.endsAt.timeIntervalSince(rest.startedAt))
                let beat = isLit ? RestLight.beat(left: left) : 0
                VStack(spacing: Space.s) {
                    HStack(spacing: Space.m) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(left > 0 ? "Przerwa" : "Czas na serię").font(.forgeLabel).foregroundStyle(Color.forgeSecondary)
                            Text(NumberText.duration(Int(left.rounded(.up)))).font(.forgeNumber).monospacedDigit()
                                .foregroundStyle(beat > 0.5 ? Color.forgeAccentText : Color.forgeText)
                                .scaleEffect(1 + 0.3 * beat, anchor: .leading)
                        }
                        Spacer()
                        // Whole 44-point fields, easy to hit between sets.
                        Button { store.extendRest(by: -15) } label: { Text("−15 s").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                        Button { store.extendRest(by: 15) } label: { Text("+15 s").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                        Button { withAnimation { store.stopRest() } } label: { Text("Pomiń").fontWeight(.semibold).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                    }
                    .font(.subheadline)
                    .frame(minHeight: 44)
                    ProgressBar(value: left / total, isSmooth: !(isLit && RestLight.isRunning(left: left))).shadow(color: .forgeAccent.opacity(beat), radius: 8)
                }
                .padding(Space.l)
                .overlay { if isLit, RestLight.isRunning(left: left) { RestGlow(left: left) } }
                .onChange(of: left <= 0) { _, isOver in if isOver { Haptics.restEnd() } }
            }
            .background(.ultraThinMaterial, in: .rect(cornerRadius: Space.radius))
            .padding(.horizontal, Space.m)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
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
