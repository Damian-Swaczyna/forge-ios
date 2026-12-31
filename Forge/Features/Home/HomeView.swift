import SwiftUI
import SwiftData
import ForgeCore

struct HomeView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Environment(AgentStore.self) private var agent
    @Environment(HealthSync.self) private var health
    @Query private var profiles: [UserProfile]
    @State private var isCustomizing = false
    /// The kind of day that the cards are arranged for. It changes only when this screen can be seen, so that the move is seen too.
    @State private var shownDay: HomeDay?
    private let effects = LightEffects()

    var body: some View {
        @Bindable var router = router
        let profile = profiles.first
        let today = settings.values.arrangesHome ? HomeDay(sessions: store.sessions, now: .now) : .unknown
        let day = shownDay ?? today
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Space.l) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)) + (day.title.map { " · \($0)" } ?? "")).font(.subheadline).foregroundStyle(Color.forgeSecondary)
                        .contentTransition(.opacity)
                    Text(profile.map { $0.name.isEmpty ? "Cześć" : "Cześć, \($0.name)" } ?? "Cześć").font(.largeTitle.bold())
                }
                HStack(spacing: Space.m) {
                    Button {
                        store.start()
                        router.isWorkoutOpen = true
                    } label: { Label(store.active == nil ? "Trening" : "Wróć", systemImage: "play.fill") }
                        .buttonStyle(.forgePrimary)
                        .accessibilityLabel(store.active == nil ? "Rozpocznij trening" : "Wróć do treningu")
                        .accessibilityIdentifier("startWorkout")
                    Button { router.isAddingFood = true } label: { Label("Posiłek", systemImage: "plus") }
                        .buttonStyle(.forgeSecondary)
                        .frame(minHeight: 52)
                        .accessibilityLabel("Dodaj posiłek")
                }
                SignatureCard()
                BackupReminderCard()
                TipCard()
                if day == .training { NextPlanDayCard().transition(.opacity.combined(with: .move(edge: .top))) }
                ForEach(day.arranged(settings.values.cards)) { card in
                    switch card {
                    case .cardio: CardioCard()
                    case .muscles: WeekCard(goal: profile?.weeklyWorkoutGoal ?? 3)
                    case .activity: ActivityCard()
                    case .weight: MeasurementCard(kind: .weight)
                    case .waist: MeasurementCard(kind: .waist)
                    case .nutrition: NutritionCard(targets: profile?.targets ?? Macros())
                    case .supplements: SupplementsCard()
                    case .lastWorkout: LastWorkoutCard()
                    case .records: RecordsCard()
                    }
                }
                Button { isCustomizing = true } label: { Label("Dostosuj ekran", systemImage: "slider.horizontal.3") }.buttonStyle(.forgeSecondary)
            }
            .padding(Space.l)
            // The date and today's cards are made for one day.
            .id(router.today)
        }
        .forgeScreen()
        .toolbar(.hidden, for: .navigationBar)
        // Keeps the status bar readable, because this screen has no navigation bar.
        .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: 0).background(.bar) }
        .navigationDestination(for: Workout.self) { WorkoutDetailView(workout: $0) }
        .task(id: "\(store.sessions.map(\.id).hashValue) \(health.lastSync?.description ?? "") \(router.today)") { await agent.refresh() }
        .task(id: DayChange(day: today, isCovered: router.isWorkoutOpen)) {
            guard !router.isWorkoutOpen, shownDay != today else { return }
            if shownDay == nil || !effects.isOn { return shownDay = today }
            try? await Task.sleep(for: .seconds(0.6))
            guard !Task.isCancelled else { return }
            withAnimation(.smooth(duration: 0.7)) { shownDay = today }
        }
        .sheet(isPresented: $isCustomizing) { CustomizeHomeView() }
        .sheet(isPresented: $router.isAddingFood) { AddFoodView(day: .now) }
    }
}

private struct DayChange: Hashable { let day: HomeDay, isCovered: Bool }

extension HomeDay {
    var title: String? {
        switch self {
        case .training: "dzień treningu"
        case .done: "po treningu"
        case .rest: "dzień wolny"
        case .unknown: nil
        }
    }
    /// The same cards, with those for this day first. Nothing hidden comes back, and the rest keeps the order that the user chose.
    func arranged(_ cards: [DashboardCard]) -> [DashboardCard] {
        let first: [DashboardCard] = switch self {
        case .training: [.muscles]
        case .done: [.lastWorkout, .nutrition, .muscles]
        case .rest: [.cardio, .nutrition]
        case .unknown: []
        }
        return first.filter(cards.contains) + cards.filter { !first.contains($0) }
    }
}

/// Shown on the last day of the signature, also when notifications are off.
private struct SignatureCard: View {
    var body: some View {
        if let end = NotificationService.signatureEnd, AppSignature.isEnding(end, now: .now) {
            HStack(alignment: .top, spacing: Space.m) {
                Image(systemName: "clock.badge.exclamationmark").font(.title3).foregroundStyle(Color.forgeAccentText).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Odnów FORGE w Sideloadly").font(.headline)
                    Text("Podpis kończy się \(end.formatted(.dateTime.weekday(.wide).hour().minute())). Zainstaluj aplikację ponownie, nie usuwając starej, a dane zostaną.")
                        .font(.subheadline).foregroundStyle(Color.forgeSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .forgeCard()
            .accessibilityElement(children: .combine)
        }
    }
}

/// Everything lives on this phone only, so a lost phone without a copy means lost training data.
private struct BackupReminderCard: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(AppSettings.self) private var settings
    var body: some View {
        let values = settings.values
        if values.remindsOfBackup, store.active == nil, BackupReminder.isDue(workouts: store.sessions.count, last: values.lastBackup, snoozedUntil: values.backupSnoozedUntil, every: values.backupFrequency, now: .now) {
            VStack(alignment: .leading, spacing: Space.m) {
                HStack(alignment: .top, spacing: Space.m) {
                    Image(systemName: "externaldrive").font(.title3).foregroundStyle(Color.forgeAccentText).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Zrób kopię danych").font(.headline)
                        Text(values.lastBackup.map { "Ostatnia kopia: \($0.formatted(.dateTime.day().month().year()))." } ?? "Nie masz jeszcze kopii. Treningi są zapisane tylko na tym iPhonie.")
                            .font(.subheadline).foregroundStyle(Color.forgeSecondary)
                    }
                }
                HStack(spacing: Space.m) {
                    Button("Zrób kopię") { router.isMakingBackup = true }.buttonStyle(.forgeSecondary)
                    Button("Za tydzień") { settings.update { $0.backupSnoozedUntil = .now.addingTimeInterval(7 * 86_400) } }.buttonStyle(.forgeSecondary)
                }
            }
            .forgeCard()
        }
    }
}

private struct WeekCard: View {
    let goal: Int
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    private let effects = LightEffects()
    /// The count from before the workout, until the workout screen has gone and the change can be seen.
    @State private var held: Int?
    @State private var light = 0
    @State private var frame = FramePulse()
    var body: some View {
        let start = Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start
        let week = store.sessions(from: start).towardGoal
        let loads = MuscleAnalytics.loads(week, weighting: settings.values.weighting)
        let count = held ?? week.count
        let streak = Trends.weekStreak(store.sessions.towardGoal.map(\.date), goal: goal, now: .now)
        GrowingLink { WeeklyMusclesView() } label: {
            HStack(spacing: Space.l) {
                VStack(alignment: .leading, spacing: Space.m) {
                    Text("Ten tydzień").font(.forgeTitle)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(count)").font(.forgeHero).monospacedDigit().contentTransition(.numericText(value: Double(count))).lightPop(light, scale: 1.4, delay: 0.3, anchor: .leading)
                        Text("/ \(goal)").font(.forgeNumber).foregroundStyle(Color.forgeSecondary)
                    }
                    Text(Plural.form(count, "trening siłowy", "treningi siłowe", "treningów siłowych")).font(.forgeLabel).foregroundStyle(Color.forgeSecondary)
                    ProgressBar(value: Double(count) / Double(max(goal, 1)), light: light)
                    if streak > 0 {
                        Label { Text("\(Plural.text(streak, "tydzień", "tygodnie", "tygodni")) z rzędu") } icon: {
                            Image(systemName: "flame.fill").lightPop(light, scale: 1.7, delay: 0.75, anchor: .bottom).overlay { Sparks(trigger: light, count: 12, radius: 34, delay: 0.8) }
                        }
                            .font(.footnote.weight(.medium)).foregroundStyle(Color.forgeAccentText)
                    }
                    HStack(spacing: 4) {
                        Text("Mapa mięśni")
                        Image(systemName: "chevron.right")
                    }
                    .font(.footnote).foregroundStyle(Color.forgeSecondary)
                }
                HStack(spacing: Space.xs) {
                    ForEach(BodySide.allCases) {
                        MuscleFigure(side: $0, intensities: settings.highlighter.byVolume(loads, weeklyTarget: settings.values.weeklySetTarget))
                    }
                }
                .frame(height: 220)
                .padding(Space.s)
                .background(StageBackground())
                .accessibilityHidden(true)
            }
            .forgeCard()
            .overlay { LightFrame(pulse: frame, delay: 0.4) }
            .overlay { OneShot(trigger: light, duration: 1, delay: 0.8) { Embers(progress: $0, points: [UnitPoint(x: 0.08, y: 0.72)], perPoint: 16, rise: 90) } }
            .contentShape(Rectangle())
        }
        .onAppear { if !router.isWorkoutOpen { held = nil } }
        .onChange(of: router.isWorkoutOpen) { _, isOpen in
            guard !isOpen, let before = held else {
                held = isOpen && effects.isOn ? week.count : nil
                return
            }
            let now = store.sessions(from: start).towardGoal.count
            Task {
                try? await Task.sleep(for: .seconds(0.6))
                // Another workout may have been opened in the meantime.
                guard !router.isWorkoutOpen else { return }
                withAnimation(.snappy(duration: 0.5)) { held = nil }
                if before < goal, now >= goal {
                    light += 1
                    frame.draw(from: 0, to: 1)
                }
            }
        }
    }
}

private struct MeasurementCard: View {
    let kind: MeasurementKind
    @Environment(AppSettings.self) private var settings
    @Query private var items: [BodyMeasurement]
    @State private var isAdding = false

    init(kind: MeasurementKind) {
        self.kind = kind
        let raw = kind.rawValue
        _items = Query(filter: #Predicate { $0.kindRaw == raw }, sort: \.date)
    }

    var body: some View {
        let samples = items.map(\.sample)
        let start = TimeRange.month.start(from: .now)
        HStack(alignment: .center, spacing: Space.l) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(kind.title).font(.forgeTitle)
                if let last = samples.last {
                    Text(text(last.value)).font(.forgeNumber).monospacedDigit()
                    if let change = Trends.change(samples, since: start) {
                        Text("\(change < 0 ? "−" : "+")\(text(abs(change))) w 30 dni").font(.footnote).monospacedDigit().foregroundStyle(Color.forgeSecondary)
                    }
                } else {
                    Text("Dodaj pierwszy pomiar").font(.subheadline).foregroundStyle(Color.forgeSecondary)
                }
            }
            Spacer(minLength: 0)
            let recent = samples.filter { $0.date >= (start ?? .distantPast) }
            if recent.count > 1 { Sparkline(samples: recent).frame(width: 90, height: 44) }
            Button { isAdding = true } label: {
                Image(systemName: "plus").font(.headline).foregroundStyle(Color.forgeText).frame(width: 44, height: 44).background(Color.forgeRaised, in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dodaj pomiar: \(kind.title)")
        }
        .forgeCard()
        .sheet(isPresented: $isAdding) { AddMeasurementView(kind: kind) }
    }

    private func text(_ value: Double) -> String { kind == .weight ? settings.weight(value) : settings.length(value) }
}

private struct NutritionCard: View {
    let targets: Macros
    @Environment(AppRouter.self) private var router
    @Query private var meals: [Meal]

    init(targets: Macros) {
        self.targets = targets
        let today = DayKey.key(for: .now)
        _meals = Query(filter: #Predicate { $0.dayKey == today })
    }

    var body: some View {
        let total = meals.map(\.total).reduce(Macros(), +)
        Button { router.tab = .nutrition } label: {
            VStack(alignment: .leading, spacing: Space.m) {
                SectionTitle(title: "Dzisiaj", detail: "Dieta")
                row("Kalorie", total.kcal, targets.kcal, "kcal")
                row("Białko", total.protein, targets.protein, "g")
            }
            .forgeCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func row(_ title: String, _ value: Double, _ target: Double, _ unit: String) -> some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.subheadline)
                Spacer()
                Text("\(Int(value.rounded()))").font(.forgeNumber).monospacedDigit().contentTransition(.numericText(value: value)).animation(.smooth, value: value)
                Text(target > 0 ? "/ \(Int(target)) \(unit)" : unit).font(.footnote).foregroundStyle(Color.forgeSecondary)
            }
            if target > 0 { ProgressBar(value: value / target) }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct SupplementsCard: View {
    @Query(filter: #Predicate<Supplement> { !$0.isArchived }, sort: \Supplement.createdAt) private var supplements: [Supplement]
    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            NavigationLink { SupplementsView() } label: {
                HStack {
                    Text("Suplementy").font(.forgeTitle)
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(Color.forgeSecondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if supplements.isEmpty {
                Text("Dodaj kreatynę lub inny suplement i odhaczaj porcje.").font(.subheadline).foregroundStyle(Color.forgeSecondary)
            }
            ForEach(supplements) { SupplementTick(supplement: $0) }
        }
        .forgeCard()
    }
}

private struct LastWorkoutCard: View {
    @Query private var workouts: [Workout]
    init() {
        var descriptor = FetchDescriptor<Workout>(predicate: #Predicate { $0.endedAt != nil }, sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        descriptor.fetchLimit = 1
        _workouts = Query(descriptor)
    }
    var body: some View {
        if let workout = workouts.first {
            VStack(alignment: .leading, spacing: Space.s) {
                SectionTitle(title: "Ostatni trening")
                GrowingLink { WorkoutDetailView(workout: workout) } label: { WorkoutRow(workout: workout) }
            }
        }
    }
}

private struct RecordsCard: View {
    @Query private var records: [PersonalRecord]
    init() {
        var descriptor = FetchDescriptor<PersonalRecord>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        descriptor.fetchLimit = 3
        _records = Query(descriptor)
    }
    var body: some View {
        if !records.isEmpty {
            VStack(alignment: .leading, spacing: Space.m) {
                SectionTitle(title: "Ostatnie rekordy")
                ForEach(records) { RecordRow(record: $0, showsDate: true) }
            }
            .forgeCard()
        }
    }
}

/// Choose and order the cards.
struct CustomizeHomeView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let shown = settings.values.cards
        let hidden = DashboardCard.allCases.filter { !shown.contains($0) }
        NavigationStack {
            List {
                Section {
                    Toggle("Układaj według dnia", isOn: Binding(get: { settings.values.arrangesHome }, set: { on in settings.update { $0.arrangesHome = on } })).tint(Color.forgeAccent)
                } footer: { Text("W dzień treningu na górze jest plan, po treningu jego wynik, a w dzień wolny cardio i jedzenie. Reszta zostaje w Twojej kolejności.") }
                Section("Widoczne") {
                    ForEach(shown) { Label($0.title, systemImage: $0.icon) }
                        .onMove { from, to in settings.update { $0.cards.move(fromOffsets: from, toOffset: to) } }
                        .onDelete { offsets in settings.update { $0.cards.remove(atOffsets: offsets) } }
                }
                if !hidden.isEmpty {
                    Section("Ukryte") {
                        ForEach(hidden) { card in
                            Button { settings.update { $0.cards.append(card) } } label: {
                                HStack {
                                    Label(card.title, systemImage: card.icon)
                                    Spacer()
                                    Image(systemName: "plus.circle.fill").foregroundStyle(Color.forgeAccentText)
                                }
                            }
                            .foregroundStyle(Color.forgeText)
                        }
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .forgeScreen()
            .navigationTitle("Dostosuj ekran")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Gotowe") { dismiss() } } }
        }
    }
}
