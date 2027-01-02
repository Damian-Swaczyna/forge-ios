import SwiftUI
import SwiftData
import ForgeCore

/// "Mam mało czasu": the chosen day in 30, 45 or 60 minutes. Nothing starts before the user says so, and the plan stays as it is.
struct ShortWorkoutSheet: View {
    let choice: WorkoutChoice
    let onStart: (WorkoutChoice, [PlanTarget], WorkoutAdjustment) -> Void
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var short: ShortWorkout?

    var body: some View {
        NavigationStack {
            ScrollView {
                if let short { content(short) } else { ProgressView().frame(maxWidth: .infinity).padding(.top, Space.xl) }
            }
            .forgeScreen()
            .navigationTitle("Mam mało czasu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                Button(action: start) { Label(short?.adjustment.changes.isEmpty ?? true ? "Zacznij trening" : "Zacznij krótszy trening", systemImage: "play.fill") }
                    .buttonStyle(.forgePrimary).disabled(short?.targets.isEmpty ?? true).accessibilityIdentifier("startShort")
                    .padding(Space.l).background(Color.forgeBackground)
            }
            .onAppear { if short == nil { fit(settings.values.shortMinutes) } }
        }
        .tint(Color.forgeAccentText)
    }

    private func content(_ short: ShortWorkout) -> some View {
        VStack(alignment: .leading, spacing: Space.l) {
            HStack(spacing: Space.s) {
                ForEach(ShortWorkout.choices, id: \.self) { minutes in
                    Chip(title: "\(minutes) min", isOn: short.minutes == minutes) { withAnimation(.snappy) { fit(minutes) } }.accessibilityIdentifier("minutes-\(minutes)")
                }
            }
            VStack(alignment: .leading, spacing: Space.xs) {
                HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                    Text("ok. \(minutes(short.seconds)) min").font(.forgeNumber).monospacedDigit().contentTransition(.numericText()).accessibilityIdentifier("shortTime")
                    if minutes(short.seconds) != minutes(short.fullSeconds) { Text("zamiast \(minutes(short.fullSeconds))").font(.subheadline).foregroundStyle(Color.forgeSecondary) }
                }
                Text(short.fits ? (short.adjustment.changes.isEmpty ? "Cały trening mieści się w tym czasie." : "\(choice.name), najważniejsze ćwiczenia zostają.") : "Dłużej niż \(short.minutes) min. Zdejmij serię albo zostaw, jak jest.")
                    .font(.subheadline).foregroundStyle(short.fits ? Color.forgeSecondary : Color.seriesFat)
            }
            VStack(spacing: Space.m) {
                ForEach(short.kept) { item in
                    HStack(spacing: Space.s) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.target.name).font(.subheadline.weight(.medium))
                            if let reason = item.reason { Text(item.sets < item.target.sets ? "W planie \(Plural.sets(item.target.sets)). \(reason)" : reason).font(.footnote).foregroundStyle(Color.forgeSecondary) }
                        }
                        .accessibilityElement(children: .combine)
                        Spacer(minLength: Space.s)
                        SetStepper(name: item.target.name, sets: item.sets) { sets in withAnimation(.snappy) { self.short?.set(sets, for: item.id) } }
                    }
                }
            }
            .forgeCard()
            let removed = short.items.filter(\.isRemoved)
            if !removed.isEmpty {
                VStack(alignment: .leading, spacing: Space.m) {
                    SectionTitle(title: "Dziś pominięte")
                    ForEach(removed) { item in
                        HStack(alignment: .top, spacing: Space.m) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.target.name).font(.subheadline.weight(.medium))
                                Text(item.reason ?? "").font(.footnote).foregroundStyle(Color.forgeSecondary)
                            }
                            .accessibilityElement(children: .combine)
                            Spacer()
                            Button("Przywróć") { withAnimation(.snappy) { self.short?.set(min(2, item.target.sets), for: item.id) } }
                                .font(.subheadline.weight(.semibold)).frame(minHeight: 44).accessibilityLabel("Przywróć: \(item.target.name)").accessibilityIdentifier("bringBack")
                        }
                    }
                }
                .forgeCard()
            }
            Text("Czas to szacunek z \(short.knowsRests ? "Twoich zmierzonych przerw" : "ustawionych przerw"), rozgrzewki, serii i przejść. Plan się nie zmienia, zmiana dotyczy tylko tego treningu.")
                .font(.footnote).foregroundStyle(Color.forgeSecondary)
        }
        .padding(Space.l)
    }

    private func minutes(_ seconds: Int) -> Int { Int((Double(seconds) / 60).rounded()) }
    private func fit(_ minutes: Int) {
        short = ShortWorkout(choice.targets, minutes: minutes, context: store.shortContext())
        if settings.values.shortMinutes != minutes { settings.update { $0.shortMinutes = minutes } }
    }
    private func start() {
        guard let short else { return }
        onStart(choice, short.targets, short.adjustment)
        dismiss()
    }
}

/// Fewer or more sets with big buttons. Zero leaves the exercise out.
private struct SetStepper: View {
    let name: String
    let sets: Int
    let onChange: (Int) -> Void
    var body: some View {
        HStack(spacing: 0) {
            button("minus", "Mniej serii: \(name)") { onChange(sets - 1) }
            Text("\(sets)").font(.headline).monospacedDigit().frame(minWidth: 22).contentTransition(.numericText()).accessibilityLabel(Plural.sets(sets))
            button("plus", "Więcej serii: \(name)") { onChange(sets + 1) }
        }
        .background(Color.forgeRaised, in: .capsule)
    }
    private func button(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon).font(.subheadline.weight(.semibold)).frame(width: 44, height: 44).contentShape(Rectangle()) }
            .buttonStyle(.plain).accessibilityLabel(label)
    }
}

/// "Coś mnie boli": the chosen day around a muscle, for this one workout.
struct AvoidMuscleSheet: View {
    let choice: WorkoutChoice
    let onStart: (WorkoutChoice, [PlanTarget], WorkoutAdjustment) -> Void
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Exercise> { !$0.isArchived }, sort: \Exercise.name) private var exercises: [Exercise]
    @State private var muscles: Set<MuscleGroup> = []
    @State private var level = AvoidMuscle.Level.skip
    @State private var note = ""
    @State private var result: AvoidMuscle?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.l) {
                    Text(AvoidMuscle.advice).font(.subheadline).foregroundStyle(Color.forgeText)
                        .padding(Space.m).frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(RoundedRectangle(cornerRadius: Space.smallRadius).strokeBorder(Color.seriesFat))
                    HStack {
                        Text(muscles.isEmpty ? "Dotknij mięśnia na sylwetce albo wybierz z listy." : picked).font(.subheadline.weight(muscles.isEmpty ? .regular : .semibold)).accessibilityIdentifier("avoided")
                        Spacer()
                        Menu {
                            ForEach(MuscleGroup.allCases) { muscle in
                                Button { toggle(muscle) } label: { if muscles.contains(muscle) { Label(muscle.name, systemImage: "checkmark") } else { Text(muscle.name) } }
                            }
                        } label: { Label("Lista", systemImage: "list.bullet").font(.subheadline.weight(.semibold)).frame(minHeight: 44) }
                            .accessibilityLabel("Wybierz mięsień z listy").accessibilityIdentifier("muscleList")
                    }
                    MuscleStage(intensities: Dictionary(uniqueKeysWithValues: muscles.map { ($0, 1.0) }), height: 250, showsLabels: false, onTap: { toggle($0) })
                    if let result {
                        HStack(spacing: Space.s) { ForEach(AvoidMuscle.Level.allCases) { item in Chip(title: item.title, isOn: level == item) { withAnimation(.snappy) { level = item; find() } }.accessibilityIdentifier("level-\(item.rawValue)") } }
                        changes(result)
                        TextField("Notatka, jeśli chcesz (np. od wczoraj)", text: $note, axis: .vertical).lineLimit(1...3)
                            .padding(Space.m).background(Color.forgeRaised, in: .rect(cornerRadius: Space.smallRadius)).accessibilityIdentifier("painNote")
                        Text(AvoidMuscle.limitation).font(.footnote).foregroundStyle(Color.forgeSecondary)
                    }
                }
                .padding(Space.l)
            }
            .scrollDismissesKeyboard(.immediately)
            .forgeScreen()
            .navigationTitle("Coś mnie boli")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                if let result {
                    let targets = targets(result)
                    Button(action: start) { Label(targets.isEmpty ? "Nic nie zostało na dziś" : "Zacznij: \(Plural.text(targets.count, "ćwiczenie", "ćwiczenia", "ćwiczeń"))", systemImage: "play.fill") }
                        .buttonStyle(.forgePrimary).disabled(targets.isEmpty).accessibilityIdentifier("startAdapted")
                        .padding(Space.l).background(Color.forgeBackground)
                }
            }
        }
        .tint(Color.forgeAccentText)
    }

    @ViewBuilder private func changes(_ result: AvoidMuscle) -> some View {
        if result.touched.isEmpty {
            Text("Żadne ćwiczenie z „\(choice.name)” nie trenuje tego mięśnia, więc nic się nie zmienia.").font(.subheadline).forgeCard()
        } else {
            VStack(alignment: .leading, spacing: Space.m) {
                SectionTitle(title: "Propozycja na dziś")
                ForEach(result.touched) { item in
                    HStack(alignment: .top, spacing: Space.s) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.target.name).font(.subheadline.weight(.medium)).strikethrough(isGone(item.choice))
                            if case .swap(let id) = item.choice { Text("→ \(name(id))").font(.subheadline.weight(.semibold)).foregroundStyle(Color.forgeAccentText) }
                            Text(item.reason).font(.footnote).foregroundStyle(Color.forgeSecondary)
                        }
                        .accessibilityElement(children: .combine)
                        Spacer(minLength: Space.s)
                        Menu {
                            Button("Zostaw bez zmian") { choose(.keep, item) }
                            if item.target.sets > 1, item.target.kind != .cardio { Button("Mniej serii: \(LighterWeek.sets(item.target.sets))") { choose(.fewer(LighterWeek.sets(item.target.sets)), item) } }
                            ForEach(item.alternatives, id: \.self) { id in Button("Zamień na: \(name(id))") { choose(.swap(id), item) } }
                            Button("Pomiń dzisiaj") { choose(.skip, item) }
                        } label: {
                            Label(title(item.choice), systemImage: "chevron.up.chevron.down").font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                        }
                        .accessibilityLabel("\(item.target.name): \(title(item.choice)). Zmień").accessibilityIdentifier("decision")
                    }
                }
                let rest = result.items.filter { !$0.isTouched }.map(\.target.name)
                if !rest.isEmpty { Text("Bez zmian: \(rest.joined(separator: ", ")).").font(.footnote).foregroundStyle(Color.forgeSecondary) }
            }
            .forgeCard()
        }
    }

    private var picked: String { MuscleGroup.allCases.filter(muscles.contains).map(\.name).joined(separator: ", ") }
    private func isGone(_ choice: AvoidMuscle.Choice) -> Bool { switch choice { case .skip, .swap: true; default: false } }
    private func title(_ choice: AvoidMuscle.Choice) -> String {
        switch choice {
        case .keep: "Zostaje"
        case .skip: "Pomiń"
        case .fewer(let sets): Plural.sets(sets)
        case .swap: "Zamiana"
        }
    }
    private func name(_ id: String) -> String { exercises.first { $0.slug == id }?.name ?? ExerciseCatalog.definition(id)?.name ?? id }
    private func kind(_ id: String) -> ExerciseKind { exercises.first { $0.slug == id }?.kind ?? ExerciseCatalog.definition(id)?.kind ?? .weighted }

    private func toggle(_ muscle: MuscleGroup) {
        withAnimation(.snappy) {
            if muscles.remove(muscle) == nil { muscles.insert(muscle) }
            find()
        }
    }
    /// Starts from the proposal again, because another muscle changes every decision.
    private func find() {
        guard !muscles.isEmpty else { return result = nil }
        let usable = exercises.filter { settings.gym?.has($0.slug, $0.equipment) != false && settings.values.agent.allows($0.equipment) }
        result = AvoidMuscle(choice.targets, avoiding: MuscleGroup.allCases.filter(muscles.contains), level: level,
                             available: usable.map { .init(id: $0.slug, kind: $0.kind, muscles: store.muscles(of: $0)) }, sessions: store.sessions, own: store.ownMuscles())
    }
    private func choose(_ choice: AvoidMuscle.Choice, _ item: AvoidMuscle.Item) { withAnimation(.snappy) { result?.choose(choice, for: item.id) } }
    private func targets(_ result: AvoidMuscle) -> [PlanTarget] { result.targets(name: name, kind: kind) }
    private func start() {
        guard let result else { return }
        onStart(choice, targets(result), result.adjustment(note: note, name: name))
        dismiss()
    }
}

/// What was different from the plan in one workout, and why.
struct AdjustmentCard: View {
    let session: SessionRecord
    @Environment(AppSettings.self) private var settings
    var body: some View {
        if let adjustment = settings.values.adjustments[session.id.uuidString] {
            VStack(alignment: .leading, spacing: Space.m) {
                SectionTitle(title: adjustment.title)
                ForEach(adjustment.changes) { change in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(change.text).font(.subheadline.weight(.medium))
                        Text(change.reason).font(.footnote).foregroundStyle(Color.forgeSecondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                if !adjustment.note.isEmpty { Text("Notatka: \(adjustment.note)").font(.footnote).foregroundStyle(Color.forgeSecondary) }
                Text("Zmiana dotyczyła tylko tego treningu.").font(.footnote).foregroundStyle(Color.forgeSecondary)
            }
            .forgeCard()
            .accessibilityIdentifier("adjustment")
        }
    }
}
