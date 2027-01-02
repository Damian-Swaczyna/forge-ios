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
    @Environment(\.dynamicTypeSize) private var typeSize
    private let effects = LightEffects()

    var body: some View {
        @Bindable var router = router
        let profile = profiles.first
        let today = settings.values.arrangesHome ? HomeDay(sessions: store.sessions, now: .now) : .unknown
        let day = shownDay ?? today
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Space.l) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)) + (day.title.map { " · \($0)" } ?? "")).font(.subheadline.weight(.medium)).foregroundStyle(Color.forgeSecondary)
                        .contentTransition(.opacity)
                    Text(profile.map { $0.name.isEmpty ? "Cześć" : "Cześć, \($0.name)" } ?? "Cześć").font(.forgeScreen)
                }
                SignatureCard()
                BackupReminderCard()
                TodayCard()
                TipCard()
                ForEach(HomeTile.rows(day.arranged(settings.values.cards), pairs: !typeSize.isAccessibilitySize)) { row in
                    HStack(alignment: .top, spacing: Space.m) {
                        ForEach(row.tiles) { view(of: $0, isHalf: row.tiles.count > 1, profile: profile) }
                    }
                    // Two tiles next to each other are equally high.
                    .fixedSize(horizontal: false, vertical: row.tiles.count > 1)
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
        .safeAreaInset(edge: .top, spacing: 0) {
            // Covers what scrolls under the clock, without an edge of its own.
            Color.clear.frame(height: 0).background(alignment: .top) {
                LinearGradient(stops: [.init(color: .forgeBackground, location: 0), .init(color: .forgeBackground.opacity(0.85), location: 0.7), .init(color: .forgeBackground.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                    .padding(.bottom, -14).ignoresSafeArea()
            }
            .allowsHitTesting(false)
        }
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

extension HomeView {
    @ViewBuilder private func view(of tile: HomeTile, isHalf: Bool, profile: UserProfile?) -> some View {
        switch tile {
        case .week: WeekTile(goal: profile?.weeklyWorkoutGoal ?? 3)
        case .muscles: MusclesCard()
        case .cardio: CardioTile()
        case .activity: ActivityCard()
        case .weight: MeasurementTile(kind: .weight)
        case .waist: MeasurementTile(kind: .waist)
        case .nutrition: NutritionCard(targets: profile?.targets ?? Macros())
        case .supplements: SupplementsCard()
        case .lastWorkout: LastWorkoutCard()
        case .records: RecordTile(isHalf: isHalf)
        }
    }
}

/// What lies on the start screen. Small ones share a row.
enum HomeTile: String, Identifiable {
    case week, muscles, cardio, activity, weight, waist, nutrition, supplements, lastWorkout, records
    var id: String { rawValue }
    private var isSmall: Bool { [.week, .cardio, .weight, .waist, .records].contains(self) }

    struct Row: Identifiable {
        var tiles: [HomeTile]
        var id: String { tiles.map(\.rawValue).joined(separator: "+") }
    }

    /// The cards in the order that the user chose. A small one takes the next small one to its side.
    static func rows(_ cards: [DashboardCard], pairs: Bool) -> [Row] {
        var left = cards.flatMap { card -> [HomeTile] in card == .muscles ? [.week, .muscles] : HomeTile(rawValue: card.rawValue).map { [$0] } ?? [] }
        var rows: [Row] = []
        while !left.isEmpty {
            let tile = left.removeFirst()
            if pairs, tile.isSmall, let next = left.firstIndex(where: \.isSmall) { rows.append(Row(tiles: [tile, left.remove(at: next)])) } else { rows.append(Row(tiles: [tile])) }
        }
        return rows
    }
}

/// The one thing to do next: go back to the running workout, start the next day of the plan, or start an empty one.
private struct TodayCard: View {
    @Query(sort: \PlanDay.order) private var days: [PlanDay]
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var chosen: String?
    @State private var minutes: Int?
    @State private var map: [MuscleGroup: Double] = [:]
    @State private var shortening: WorkoutChoice?
    @State private var avoiding: WorkoutChoice?
    /// What the user agreed to in a sheet. It starts once the sheet is gone.
    @State private var agreed: (choice: WorkoutChoice, targets: [PlanTarget], adjustment: WorkoutAdjustment)?

    var body: some View {
        let choices = store.active == nil ? WorkoutChoice.all(days.map(\.record), sessions: store.sessions, planned: store.planned, gaps: nil) : []
        let choice = (choices.first { $0.id == chosen } ?? choices.first).map(today)
        VStack(alignment: .leading, spacing: Space.l) {
            HStack(alignment: .top, spacing: Space.s) {
                VStack(alignment: .leading, spacing: Space.xs) {
                    if let workout = store.active {
                        Text("Trening trwa").font(.forgeLabel).foregroundStyle(Color.forgeAccentText)
                        Text(workout.name).font(.forgeScreen).lineLimit(2).minimumScaleFactor(0.7)
                        let sets = workout.orderedItems.flatMap(\.orderedSets)
                        Text("\(sets.count(where: \.isCompleted)) z \(Plural.sets(sets.count))").font(.subheadline).monospacedDigit().foregroundStyle(Color.forgeSecondary)
                    } else if let choice {
                        menu(choice, choices)
                        Text(choice.name).font(.forgeScreen).lineLimit(2).minimumScaleFactor(0.7).contentTransition(.opacity)
                        Text("\(Plural.text(choice.targets.count, "ćwiczenie", "ćwiczenia", "ćwiczeń")), \(Plural.sets(choice.targets.map(\.sets).reduce(0, +)))").font(.subheadline).foregroundStyle(Color.forgeSecondary)
                        if let minutes { Measure(value: "\(minutes)", unit: "min, szacunek").padding(.top, Space.xs) }
                    } else {
                        Text("Nowy trening").font(.forgeLabel).foregroundStyle(Color.forgeAccentText)
                        Text("Co dziś ćwiczysz?").font(.forgeScreen).minimumScaleFactor(0.7)
                        Text("Ciężary z ostatniego razu wpiszą się same.").font(.subheadline).foregroundStyle(Color.forgeSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !typeSize.isAccessibilitySize {
                    HStack(spacing: 2) { ForEach(BodySide.allCases) { MuscleFigure(side: $0, intensities: map) } }
                        .frame(height: 138)
                        .figureBackdrop()
                        .accessibilityHidden(true)
                }
            }
            HStack(spacing: Space.m) {
                Button { start(choice) } label: { Label(store.active == nil ? "Zacznij trening" : "Wróć do treningu", systemImage: "play.fill") }
                    .buttonStyle(.forgePrimary)
                    .accessibilityLabel(store.active != nil ? "Wróć do treningu" : choice.map { "Zacznij trening: \($0.name)" } ?? "Rozpocznij trening")
                    .accessibilityIdentifier("startWorkout")
                Button { router.isAddingFood = true } label: { Image(systemName: "plus").font(.headline).frame(width: 30, height: 52) }
                    .buttonStyle(.forgeSecondary)
                    .frame(width: 56)
                    .accessibilityLabel("Dodaj posiłek")
            }
        }
        .forgeCard(.main)
        .task(id: Shown(choice: choice, running: store.active?.id, isOpen: router.isWorkoutOpen)) { (minutes, map) = (choice.flatMap(duration), figure(choice)) }
        .sheet(item: $shortening, onDismiss: open) { ShortWorkoutSheet(choice: $0) { agreed = ($0, $1, $2) } }
        .sheet(item: $avoiding, onDismiss: open) { AvoidMuscleSheet(choice: $0) { agreed = ($0, $1, $2) } }
    }

    private struct Shown: Hashable { let choice: WorkoutChoice?, running: UUID?, isOpen: Bool }

    /// The other days and the changes for today, behind the small title.
    private func menu(_ choice: WorkoutChoice, _ choices: [WorkoutChoice]) -> some View {
        Menu {
            if choices.count > 1 {
                Picker("Dzień planu", selection: Binding(get: { choice.id }, set: { new in withAnimation(.snappy) { chosen = new } })) { ForEach(choices) { Text($0.name).tag($0.id) } }
            }
            Button("Mam mało czasu", systemImage: "timer") { shortening = choice }
            Button("Coś mnie boli", systemImage: "bandage") { avoiding = choice }
            Button("Pusty trening", systemImage: "plus") { start(nil) }
        } label: {
            HStack(spacing: Space.xs) {
                Text(choice.isNext ? "Dzisiaj w planie" : "Inny dzień planu")
                Image(systemName: "chevron.down").font(.caption2.weight(.bold))
            }
            .font(.forgeLabel).foregroundStyle(Color.forgeAccentText)
            .frame(minHeight: 44).contentShape(Rectangle()).padding(.vertical, -12)
        }
        .accessibilityLabel("\(choice.isNext ? "Dzisiaj w planie" : "Inny dzień planu"), zmień trening")
        .accessibilityIdentifier("todayMenu")
    }

    /// In a lighter week half the sets, as they will start.
    private func today(_ choice: WorkoutChoice) -> WorkoutChoice {
        guard settings.isLighterWeek() else { return choice }
        var new = choice
        new.targets = choice.targets.map { var target = $0; if target.kind != .cardio { target.sets = LighterWeek.sets(target.sets) }; return target }
        return new
    }
    private func duration(_ choice: WorkoutChoice) -> Int? {
        let context = store.shortContext()
        let seconds = context.clock.seconds(choice.targets.map { ($0, $0.sets) }, muscles: context.muscles)
        return seconds > 0 ? Int((Double(seconds) / 300).rounded(.up)) * 5 : nil
    }
    private func figure(_ choice: WorkoutChoice?) -> [MuscleGroup: Double] {
        if let workout = store.active { return settings.highlighter.byRole(MuscleAnalytics.loads([workout.record])) }
        let own = store.ownMuscles()
        var map: [MuscleGroup: Double] = [:]
        for target in choice?.targets ?? [] {
            for (muscle, light) in settings.highlighter.byRole(own[target.exerciseID] ?? ExerciseCatalog.definition(target.exerciseID)?.muscles ?? []) { map[muscle] = max(map[muscle] ?? 0, light) }
        }
        return map
    }
    private func open() {
        guard let agreed else { return }
        store.start(agreed.choice, targets: agreed.targets, adjustment: agreed.adjustment)
        (self.agreed, chosen) = (nil, nil)
        router.isWorkoutOpen = true
    }
    private func start(_ choice: WorkoutChoice?) {
        if store.active == nil {
            if case .plan(let id) = choice?.source, let day = days.first(where: { $0.id == id }) { store.start(day) } else { store.start() }
        }
        chosen = nil
        router.isWorkoutOpen = true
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
                IconPlate(icon: "clock.badge.exclamationmark", isLit: true, tint: .forgeWarning)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Odnów FORGE w Sideloadly").font(.headline)
                    Text("Podpis kończy się \(end.formatted(.dateTime.weekday(.wide).hour().minute())). Zainstaluj aplikację ponownie, nie usuwając starej, a dane zostaną.")
                        .font(.subheadline).foregroundStyle(Color.forgeSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .forgeCard(.warning)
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
                    IconPlate(icon: "externaldrive", isLit: true, tint: .forgeWarning)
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
            .forgeCard(.warning)
        }
    }
}

/// Workouts of this week against the goal. The ring moves on when the workout screen has gone.
private struct WeekTile: View {
    let goal: Int
    @Environment(WorkoutStore.self) private var store
    @Environment(AppRouter.self) private var router
    private let effects = LightEffects()
    /// The count from before the workout, until the workout screen has gone and the change can be seen.
    @State private var held: Int?
    @State private var light = 0
    @State private var frame = FramePulse()
    var body: some View {
        let start = Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start
        let week = store.sessions(from: start).towardGoal
        let count = held ?? week.count
        let streak = Trends.weekStreak(store.sessions.towardGoal.map(\.date), goal: goal, now: .now)
        GrowingLink { WeeklyMusclesView() } label: {
            VStack(alignment: .leading, spacing: Space.s) {
                Text("Ten tydzień").font(.forgeTitle).frame(minHeight: 30)
                GaugeRing(value: Double(count) / Double(max(goal, 1)), light: light) {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text("\(count)").font(.forgeNumber).contentTransition(.numericText(value: Double(count))).lightPop(light, scale: 1.3, delay: 0.3)
                        Text("/ \(goal)").font(.subheadline.weight(.medium)).foregroundStyle(Color.forgeSecondary)
                    }
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                }
                .frame(maxWidth: .infinity, maxHeight: 112)
                Spacer(minLength: 0)
                Group {
                    if streak > 0 {
                        Label { Text("\(Plural.text(streak, "tydzień", "tygodnie", "tygodni")) z rzędu") } icon: {
                            Image(systemName: "flame").lightPop(light, scale: 1.6, delay: 0.75, anchor: .bottom)
                        }
                        .foregroundStyle(Color.forgeAccentText)
                    } else {
                        Text(Plural.form(count, "trening siłowy", "treningi siłowe", "treningów siłowych")).foregroundStyle(Color.forgeSecondary)
                    }
                }
                .font(.forgeLabel).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .forgeCard()
            .overlay { LightFrame(pulse: frame, delay: 0.4) }
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("weekTile")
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

/// What the week did for the muscles. Grows into the map.
private struct MusclesCard: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        let review = MuscleReview(.week(0, now: .now), sessions: store.sessions, now: .now, goals: settings.muscleGoals, weighting: settings.values.weighting)
        let least = review.rows.filter(\.muscle.isMajor).sorted { ($0.share, $0.muscle.rawValue) < ($1.share, $1.muscle.rawValue) }.prefix(2).map { $0.muscle.name.lowercased() }
        GrowingLink { WeeklyMusclesView() } label: {
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.m)) : AnyLayout(HStackLayout(alignment: .top, spacing: Space.m))
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mięśnie").font(.forgeTitle)
                    Text("ten tydzień").font(.forgeLabel).foregroundStyle(Color.forgeSecondary)
                    Spacer(minLength: Space.m)
                    Text("\(review.workingSets)").font(.forgeHero).monospacedDigit().contentTransition(.numericText())
                    Text(Plural.form(review.workingSets, "seria", "serie", "serii")).font(.forgeLabel).foregroundStyle(Color.forgeSecondary)
                    Spacer(minLength: Space.m)
                    Text(review.isEmpty ? "Mapa zaświeci" : "Najmniej pracy").font(.forgeLabel).foregroundStyle(Color.forgeSecondary)
                    Text(review.isEmpty ? "po pierwszym treningu" : least.joined(separator: ", ")).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: Space.xs) {
                    ForEach(BodySide.allCases) { MuscleFigure(side: $0, intensities: settings.highlighter.byVolume(review.loads, goals: settings.muscleGoals)) }
                }
                .frame(height: 200)
                .figureBackdrop()
                .accessibilityHidden(true)
            }
            .forgeCard()
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("musclesCard")
    }
}

/// The last value and its line over 30 days.
private struct MeasurementTile: View {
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
        let recent = samples.filter { $0.date >= (start ?? .distantPast) }
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack {
                Text(kind.title).font(.forgeTitle).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Button { isAdding = true } label: { CornerButtonLabel(icon: "plus") }.buttonStyle(.forgeTile).padding(-7).accessibilityLabel("Dodaj pomiar: \(kind.title)")
            }
            if let last = samples.last {
                Measure(value: NumberText.short(settings.display(last.value, for: kind)), unit: settings.unit(for: kind))
                Spacer(minLength: 0)
                if recent.count > 1 { Sparkline(samples: recent).frame(height: 40) }
                if let change = Trends.change(samples, since: start) {
                    Text("\(change < 0 ? "−" : "+")\(NumberText.short(abs(settings.display(change, for: kind)))) \(settings.unit(for: kind)) w 30 dni").font(.footnote).monospacedDigit().foregroundStyle(Color.forgeSecondary)
                }
            } else {
                Text("Dodaj pierwszy pomiar").font(.subheadline).foregroundStyle(Color.forgeSecondary)
                Spacer(minLength: 0)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .forgeCard()
        .sheet(isPresented: $isAdding) { AddMeasurementView(kind: kind) }
    }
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
                SectionTitle(title: "Dzisiaj", detail: targets.kcal > 0 ? total.kcal <= targets.kcal ? "zostało \(Int((targets.kcal - total.kcal).rounded()))" : "ponad cel o \(Int((total.kcal - targets.kcal).rounded()))" : "Dieta")
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(Int(total.kcal.rounded()))").font(.forgeHero).contentTransition(.numericText(value: total.kcal))
                    Text(targets.kcal > 0 ? "/ \(Int(targets.kcal)) kcal" : "kcal").font(.subheadline).foregroundStyle(Color.forgeSecondary)
                }
                HStack(alignment: .top, spacing: Space.m) {
                    MacroColumn(title: "Białko", value: total.protein, target: targets.protein, color: .seriesProtein)
                    MacroColumn(title: "Węglowodany", value: total.carbs, target: targets.carbs, color: .seriesCarbs)
                    MacroColumn(title: "Tłuszcz", value: total.fat, target: targets.fat, color: .seriesFat)
                }
            }
            .animation(.smooth, value: total)
            .forgeCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.forgeTile)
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

/// The latest record. In a whole row there is room for three.
private struct RecordTile: View {
    let isHalf: Bool
    @Environment(AppRouter.self) private var router
    @Environment(AppSettings.self) private var settings
    @Query private var records: [PersonalRecord]
    init(isHalf: Bool) {
        self.isHalf = isHalf
        var descriptor = FetchDescriptor<PersonalRecord>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        descriptor.fetchLimit = 3
        _records = Query(descriptor)
    }
    var body: some View {
        if isHalf || !records.isEmpty {
            Button {
                router.showsStrength = true
                router.tab = .progress
            } label: {
                VStack(alignment: .leading, spacing: isHalf ? Space.xs : Space.m) {
                    HStack {
                        Text(isHalf ? "Rekord" : "Ostatnie rekordy").font(.forgeTitle)
                        Spacer()
                        Image(systemName: "trophy").foregroundStyle(records.isEmpty ? Color.forgeSecondary : Color.forgeAccentText).accessibilityHidden(true)
                    }
                    .frame(minHeight: 30)
                    if !isHalf {
                        ForEach(records) { RecordRow(record: $0, showsDate: true) }
                    } else if let record = records.first {
                        Text(settings.text(record.value, metric: record.metric)).font(.forgeNumber).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                        Spacer(minLength: 0)
                        Text(record.exerciseName).font(.footnote.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
                        Text("+\(settings.text(record.value - record.previousValue, metric: record.metric)), \(record.date.formatted(.dateTime.day().month()))").font(.footnote).monospacedDigit().foregroundStyle(Color.forgeSecondary)
                    } else {
                        Text("Pojawi się, gdy pobijesz swój wynik.").font(.subheadline).foregroundStyle(Color.forgeSecondary).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .forgeCard()
                .contentShape(Rectangle())
            }
            .buttonStyle(.forgeTile)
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
