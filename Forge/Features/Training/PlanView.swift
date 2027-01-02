import SwiftUI
import SwiftData
import ForgeCore

/// What to train today: every day of the plan and a workout for the muscles that got little work. The next day is chosen first, one tap shows another.
struct NextPlanDayCard: View {
    @Query(sort: \PlanDay.order) private var days: [PlanDay]
    @Environment(WorkoutStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(AgentStore.self) private var agent
    @Environment(AppSettings.self) private var settings
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var chosen: String?
    @State private var showsReady = false
    @State private var shortening: WorkoutChoice?
    @State private var avoiding: WorkoutChoice?
    /// What the user agreed to. It starts once the sheet is gone, because this card, which holds the sheet, goes away with the start.
    @State private var agreed: (choice: WorkoutChoice, targets: [PlanTarget], adjustment: WorkoutAdjustment)?

    @Environment(\.workoutSpace) private var space

    var body: some View {
        if store.active == nil {
            let choices = WorkoutChoice.all(days.map(\.record), sessions: store.sessions, planned: store.planned, gaps: agent.snapshot.map(AgentAnswers.missingWork))
            let choice = choices.first { $0.id == chosen } ?? choices.first, isLighter = settings.isLighterWeek()
            VStack(alignment: .leading, spacing: Space.m) {
                if let choice {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(caption(choice)).font(.forgeLabel).foregroundStyle(Color.forgeAccentText).contentTransition(.opacity)
                        Text(choice.name).font(.forgeTitle).contentTransition(.opacity)
                    }
                    if choices.count > 1 {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: Space.s) {
                                ForEach(choices) { item in
                                    Chip(title: item.name, isOn: item.id == choice.id) { withAnimation(Motion.change) { chosen = item.id } }.accessibilityIdentifier("workoutChoice")
                                }
                            }
                        }
                        .scrollClipDisabled()
                    }
                    PlanTargets(targets: isLighter ? choice.targets.map(lighter) : choice.targets)
                    if isLighter { Text("Lżejszy tydzień: te same ciężary, połowa serii.").font(.footnote).foregroundStyle(Color.forgeSecondary) }
                    Button { start(choice) } label: { Label("Zacznij: \(choice.name)", systemImage: "play.fill") }.buttonStyle(.forgePrimary).accessibilityIdentifier("startPlanDay")
                    let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Space.s)) : AnyLayout(HStackLayout(spacing: Space.s))
                    layout {
                        Button("Mam mało czasu") { shortening = offered(choice, isLighter) }.accessibilityIdentifier("shortWorkout")
                        Button("Coś mnie boli") { avoiding = offered(choice, isLighter) }.accessibilityIdentifier("avoidMuscle")
                    }
                    .buttonStyle(.forgeSecondary).lineLimit(1).minimumScaleFactor(0.8)
                }
                // One day is no choice yet.
                if days.count < 2 {
                    if choice == nil {
                        Text("Nie masz jeszcze planu").font(.forgeTitle)
                        Text("Wybierz gotowy na 2, 3 albo 4 dni. FORGE będzie proponować dni po kolei, a Ty wybierzesz, który robisz.").font(.subheadline).foregroundStyle(Color.forgeSecondary)
                    }
                    Button { showsReady = true } label: { Label("Więcej treningów: gotowe plany", systemImage: "list.clipboard") }.buttonStyle(.forgeSecondary).accessibilityIdentifier("moreWorkouts")
                }
            }
            .forgeCard()
            .growSource("plan", in: space)
            .task { if agent.snapshot == nil { await agent.refresh() } }
            .sheet(isPresented: $showsReady) { NavigationStack { ReadyPlansView { showsReady = false } }.tint(Color.forgeAccentText) }
            .sheet(item: $shortening, onDismiss: open) { ShortWorkoutSheet(choice: $0) { agreed = ($0, $1, $2) } }
            .sheet(item: $avoiding, onDismiss: open) { AvoidMuscleSheet(choice: $0) { agreed = ($0, $1, $2) } }
        }
    }

    /// In a lighter week the changes start from half the sets, as the card shows them.
    private func offered(_ choice: WorkoutChoice, _ isLighter: Bool) -> WorkoutChoice {
        var new = choice
        if isLighter { new.targets = choice.targets.map(lighter) }
        return new
    }
    private func caption(_ choice: WorkoutChoice) -> String {
        if case .gaps = choice.source { return "Najmniej pracy w ostatnich 7 dniach" }
        return choice.isNext ? "Następny w planie" : "Inny dzień planu"
    }
    private func lighter(_ target: PlanTarget) -> PlanTarget {
        var new = target
        if new.kind != .cardio { new.sets = LighterWeek.sets(new.sets) }
        return new
    }
    private func open() {
        guard let agreed else { return }
        store.start(agreed.choice, targets: agreed.targets, adjustment: agreed.adjustment)
        (self.agreed, chosen) = (nil, nil)
        router.openWorkout(from: "plan")
    }
    private func start(_ choice: WorkoutChoice) {
        if case .plan(let id) = choice.source, let day = days.first(where: { $0.id == id }) { store.start(day) } else { store.start(choice) }
        chosen = nil
        router.openWorkout(from: "plan")
    }
}

/// Offers a lighter week when many results stand still, and says while it lasts.
struct LighterWeekCard: View {
    @Environment(AppSettings.self) private var settings
    @Environment(AgentStore.self) private var agent
    @Environment(WorkoutStore.self) private var store

    var body: some View {
        if let start = settings.values.lighterWeek, settings.isLighterWeek() {
            VStack(alignment: .leading, spacing: Space.s) {
                SectionTitle(title: "Lżejszy tydzień", detail: "do \(start.addingTimeInterval(Double(LighterWeek.days) * 86_400).formatted(.dateTime.day().month()))")
                Text("FORGE podaje połowę serii z tym samym ciężarem. Zostaw w zapasie 3–4 powtórzenia. Potem wszystko wraca samo.").font(.subheadline).foregroundStyle(Color.forgeSecondary)
                Button("Zakończ wcześniej") { settings.update { $0.lighterWeek = .now.addingTimeInterval(-Double(LighterWeek.days) * 86_400) } }.buttonStyle(.forgeSecondary)
            }
            .forgeCard()
        } else if store.active == nil, settings.values.lighterWeekSnoozed.map({ $0 <= .now }) ?? true,
                  let proposal = agent.snapshot.flatMap({ LighterWeek.proposal($0, last: settings.values.lighterWeek) }) {
            VStack(alignment: .leading, spacing: Space.m) {
                SectionTitle(title: "Może lżejszy tydzień?")
                Text("\(proposal.reason) Przez 7 dni te same ciężary i połowa serii, a potem dalej normalnie.").font(.subheadline).foregroundStyle(Color.forgeSecondary)
                HStack(spacing: Space.m) {
                    Button("Zacznij") { withAnimation(Motion.change) { settings.update { $0.lighterWeek = .now } } }.buttonStyle(.forgeSecondary).accessibilityIdentifier("startLighterWeek")
                    Button("Nie teraz") { withAnimation(Motion.change) { settings.update { $0.lighterWeekSnoozed = .now.addingTimeInterval(14 * 86_400) } } }.buttonStyle(.forgeSecondary)
                }
                Text("To zwyczaj treningowy, a nie pewna przyczyna zastoju. Przy bólu idź do specjalisty.").font(.footnote).foregroundStyle(Color.forgeSecondary)
            }
            .forgeCard()
        }
    }
}

struct PlanTargets: View {
    let targets: [PlanTarget]
    var body: some View {
        VStack(spacing: Space.s) {
            ForEach(Array(targets.enumerated()), id: \.offset) { _, target in
                HStack(alignment: .firstTextBaseline) {
                    Text(target.name)
                    Spacer()
                    Text(target.text).monospacedDigit().foregroundStyle(Color.forgeSecondary)
                }
                .font(.subheadline)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// How much of the plan a finished workout covered.
struct PlanResultCard: View {
    let session: SessionRecord
    @Environment(WorkoutStore.self) private var store
    var body: some View {
        if let planned = store.planned[session.id], !planned.targets.isEmpty {
            let result = PlanFulfillment(session, plan: planned)
            VStack(alignment: .leading, spacing: Space.m) {
                SectionTitle(title: "Plan: \(planned.dayName)", detail: "\(result.doneSets) z \(Plural.sets(result.plannedSets))")
                ProgressBar(value: result.share)
                if !result.skipped.isEmpty {
                    Text("Pominięte: \(result.skipped.map(\.name).joined(separator: ", ")).").font(.footnote).foregroundStyle(Color.forgeSecondary)
                }
            }
            .forgeCard()
        }
    }
}

struct PlanView: View {
    @Query(sort: \PlanDay.order) private var days: [PlanDay]
    @Environment(WorkoutStore.self) private var store
    @Environment(\.modelContext) private var context
    @State private var editing: PlanDay?
    @State private var isReordering = false
    @State private var showsReady = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                if days.isEmpty {
                    EmptyCard(icon: "calendar", title: "Nie masz jeszcze planu",
                              message: "Dodaj dni, na przykład A i B. FORGE podpowie, który jest następny, i policzy, ile z planu robisz. Dzień możesz też utworzyć z minionego treningu, w jego menu.")
                } else {
                    Text("Dni robisz po kolei. Opuszczony tydzień niczego nie przeskakuje.").font(.subheadline).foregroundStyle(Color.forgeSecondary)
                }
                ForEach(days) { day in
                    Button { editing = day } label: {
                        VStack(alignment: .leading, spacing: Space.m) {
                            HStack {
                                Text(day.name).font(.forgeTitle)
                                Spacer()
                                Image(systemName: "pencil").foregroundStyle(Color.forgeAccentText).accessibilityHidden(true)
                            }
                            if day.orderedItems.isEmpty { Text("Brak ćwiczeń").font(.subheadline).foregroundStyle(Color.forgeSecondary) } else { PlanTargets(targets: day.record.targets) }
                        }
                        .forgeCard()
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Otwiera edycję dnia")
                }
                Button(action: add) { Label("Dodaj dzień", systemImage: "plus") }.buttonStyle(.forgePrimary)
                Button { showsReady = true } label: { Label("Gotowe plany", systemImage: "list.clipboard") }.buttonStyle(.forgeSecondary).accessibilityIdentifier("readyPlans")
                if days.count > 1 { Button { isReordering = true } label: { Label("Zmień kolejność", systemImage: "arrow.up.arrow.down") }.buttonStyle(.forgeSecondary) }
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationTitle("Plan treningowy")
        .navigationBarTitleDisplayMode(.inline)
        // A sheet, because a pushed page with links of its own made this one redraw without end.
        .sheet(isPresented: $showsReady) { NavigationStack { ReadyPlansView { showsReady = false } }.tint(Color.forgeAccentText) }
        .sheet(item: $editing) { PlanDayEditor(day: $0) }
        .sheet(isPresented: $isReordering) { PlanOrderSheet(days: days) }
    }

    private func add() {
        let letters = ["A", "B", "C", "D", "E", "F", "G"], names = Set(days.map(\.name))
        let name = letters.map { "Dzień \($0)" }.first { !names.contains($0) } ?? "Dzień \(days.count + 1)"
        let day = PlanDay(name: name, order: (days.map(\.order).max() ?? -1) + 1)
        context.insert(day)
        store.save()
        editing = day
    }
}

private struct PlanOrderSheet: View {
    let days: [PlanDay]
    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                ForEach(days) { Text($0.name) }.onMove { from, to in
                    var new = days
                    new.move(fromOffsets: from, toOffset: to)
                    for (n, day) in new.enumerated() { day.order = n }
                    store.save()
                }
            }
            .environment(\.editMode, .constant(.active))
            .forgeScreen()
            .navigationTitle("Kolejność dni")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Gotowe") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct PlanDayEditor: View {
    @Bindable var day: PlanDay
    @Environment(WorkoutStore.self) private var store
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var isPicking = false
    @State private var confirmsDelete = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.l) {
                    TextField("Nazwa dnia", text: $day.name).font(.title2.bold()).padding(.horizontal, Space.xs)
                    ForEach(day.orderedItems) { item in PlanItemCard(item: item, onMove: { move(item, by: $0) }) { remove(item) } }
                    Button { isPicking = true } label: { Label("Dodaj ćwiczenie", systemImage: "plus") }.buttonStyle(.forgePrimary)
                    Text("Gdy każda seria osiągnie górną granicę powtórzeń, FORGE zaproponuje większy ciężar.").font(.footnote).foregroundStyle(Color.forgeSecondary)
                    Button("Usuń dzień", role: .destructive) { confirmsDelete = true }.foregroundStyle(Color.forgeDanger)
                        .foregroundStyle(Color.forgeDanger).frame(maxWidth: .infinity, minHeight: 44)
                        .confirmationDialog("Usunąć ten dzień planu?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                            Button("Usuń", role: .destructive) {
                                context.delete(day)
                                dismiss()
                            }
                        } message: { Text("Wykonane treningi zostaną w historii.") }
                }
                .padding(Space.l)
            }
            .scrollDismissesKeyboard(.interactively)
            .forgeScreen()
            .navigationTitle("Dzień planu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Gotowe") { dismiss() }.fontWeight(.semibold) } }
        }
        .tint(Color.forgeAccentText)
        .sheet(isPresented: $isPicking) { ExercisePicker(onAdd: add) }
        .onDisappear {
            if !day.isDeleted, day.modelContext != nil, day.name.trimmingCharacters(in: .whitespaces).isEmpty { day.name = "Dzień planu" }
            store.save()
        }
    }

    private func add(_ exercises: [Exercise]) {
        var order = (day.items ?? []).map(\.order).max() ?? -1
        for exercise in exercises {
            order += 1
            // What was done last time is a better start than a rule of thumb.
            let last = store.sessions.lazy.compactMap { $0.performance(of: exercise.slug, kind: exercise.kind) }.first.flatMap { PlanTarget(from: $0) }
            var target = last ?? PlanTarget(exerciseID: exercise.slug, name: exercise.name, kind: exercise.kind, sets: exercise.kind == .cardio ? 1 : 3,
                                            low: exercise.kind == .cardio ? 1200 : exercise.kind == .timed ? 30 : 8, high: exercise.kind == .cardio ? 1200 : exercise.kind == .timed ? 45 : 12)
            target.name = exercise.name
            let item = PlanItem(target, order: order)
            context.insert(item)
            // The array and not `item.day`, because the screen only hears about a change of the array.
            day.items = (day.items ?? []) + [item]
        }
        store.save()
    }
    private func remove(_ item: PlanItem) {
        day.items?.removeAll { $0.id == item.id }
        context.delete(item)
        store.save()
    }
    private func move(_ item: PlanItem, by step: Int) {
        var items = day.orderedItems
        guard let index = items.firstIndex(where: { $0.id == item.id }), items.indices.contains(index + step) else { return }
        items.swapAt(index, index + step)
        for (n, item) in items.enumerated() { item.order = n }
        store.save()
    }
}

private struct PlanItemCard: View {
    @Bindable var item: PlanItem
    let onMove: (Int) -> Void
    let onRemove: () -> Void

    private var kind: ExerciseKind { ExerciseKind(rawValue: item.kindRaw) ?? .weighted }
    private func text(_ value: Int) -> String {
        kind == .cardio ? NumberText.duration(value) : "\(value) \(kind == .timed ? "s" : "powt.")"
    }

    var body: some View {
        let step = kind == .cardio ? 60 : kind == .timed ? 5 : 1, top = kind == .cardio ? 36_000 : kind == .timed ? 3600 : 100
        VStack(alignment: .leading, spacing: Space.s) {
            HStack {
                Text(item.exerciseName).font(.headline)
                Spacer()
                Menu {
                    Button("W górę", systemImage: "arrow.up") { onMove(-1) }
                    Button("W dół", systemImage: "arrow.down") { onMove(1) }
                    Button("Usuń ćwiczenie", systemImage: "trash", role: .destructive, action: onRemove)
                } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .accessibilityLabel("Opcje ćwiczenia \(item.exerciseName)")
            }
            Stepper("Serie: \(item.sets)", value: $item.sets, in: 1...20)
            // The ends push each other, so the range can never be upside down.
            Stepper("Od: \(text(item.low))", value: Binding(get: { item.low }, set: {
                item.low = $0
                item.high = max(item.high, $0)
            }), in: step...top, step: step)
            Stepper("Do: \(text(item.high))", value: Binding(get: { item.high }, set: {
                item.high = $0
                item.low = min(item.low, $0)
            }), in: step...top, step: step)
        }
        .font(.subheadline).monospacedDigit()
        .forgeCard()
    }
}
