import SwiftUI
import SwiftData
import ForgeCore

/// This week's cardio on the start screen: the heart fills up with every minute.
struct CardioTile: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @State private var isImporting = false
    @State private var frame = FramePulse()
    @State private var light = 0

    var body: some View {
        let week = CardioWeek(sessions: store.sessions, goalMinutes: settings.values.weeklyCardioMinutes, now: .now)
        GrowingLink { CardioView() } label: {
            VStack(alignment: .leading, spacing: Space.s) {
                Text("Cardio").font(.forgeTitle).frame(minHeight: 30)
                HeartFigure(level: week.level).frame(maxWidth: .infinity, maxHeight: 112).lightPop(light, scale: 1.12)
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(week.minutes)").font(.forgeValue).contentTransition(.numericText(value: Double(week.minutes))).animation(Motion.number, value: week.minutes)
                    Text("/ \(week.goalMinutes) min").font(.forgeLabel).foregroundStyle(week.isReached ? Color.forgeAccentText : Color.forgeSecondary)
                }
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .forgeCard()
            .overlay { LightFrame(pulse: frame) }
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("cardioCard")
        .overlay(alignment: .topTrailing) {
            Button { isImporting = true } label: { CornerButtonLabel(icon: "photo.badge.plus") }.buttonStyle(.forgeTile).padding(9).accessibilityLabel("Dodaj ze zrzutu ekranu")
        }
        .goalLight(week.isReached, $light)
        .onChange(of: light) { frame.draw(from: 0, to: 1) }
        .sheet(isPresented: $isImporting) { CardioImportView() }
    }
}

/// The week in detail, its goal, and the ways to add cardio.
struct CardioView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Query(filter: #Predicate<Exercise> { $0.kindRaw == "cardio" }, sort: \Exercise.name) private var exercises: [Exercise]
    @State private var isImporting = false
    @State private var light = 0

    var body: some View {
        let week = CardioWeek(sessions: store.sessions, goalMinutes: settings.values.weeklyCardioMinutes, now: .now)
        ScrollView {
            VStack(spacing: Space.l) {
                GaugeRing(value: week.level, width: 9, ticks: 88, light: light) { HeartFigure(level: week.level).clipShape(.circle).padding(Space.s) }.frame(maxWidth: 300)
                VStack(spacing: Space.xs) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(week.minutes)").font(.forgeHero).contentTransition(.numericText(value: Double(week.minutes))).animation(Motion.number, value: week.minutes)
                        Text("/ \(week.goalMinutes) min").font(.body).foregroundStyle(Color.forgeSecondary)
                    }
                    .monospacedDigit()
                    Text(week.isReached ? "Cel tygodnia osiągnięty" : "Brakuje \(week.minutesLeft) min").font(.subheadline.weight(.semibold)).foregroundStyle(week.isReached ? Color.forgeAccentText : Color.forgeSecondary)
                    if week.workouts > 0 { Text(Plural.workouts(week.workouts) + (week.meters > 0 ? ", \(settings.distance(week.meters))" : "")).font(.footnote).foregroundStyle(Color.forgeSecondary) }
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                CardioDays(week: week).forgeCard()
                if store.cardioTimer != nil {
                    Button { open() } label: { Label("Wróć do stopera", systemImage: "stopwatch") }.buttonStyle(.forgePrimary)
                } else {
                    Menu {
                        ForEach(exercises) { exercise in
                            Button(exercise.name) { if store.startCardio(exercise) != nil { open() } }
                        }
                    } label: { Label("Zacznij cardio", systemImage: "stopwatch") }
                        .menuStyle(.button)
                        .buttonStyle(.forgePrimary)
                        .accessibilityIdentifier("startCardio")
                }
                Button("Dodaj ze zrzutu ekranu") { isImporting = true }.buttonStyle(.forgeSecondary)
                VStack(alignment: .leading, spacing: Space.s) {
                    Stepper("Cel: \(week.goalMinutes) min w tygodniu", value: settings.binding(\.weeklyCardioMinutes), in: 10...600, step: 10)
                    Text("Liczą się odhaczone minuty cardio z treningów w FORGE. W poniedziałek serce zaczyna od nowa.").font(.footnote).foregroundStyle(Color.forgeSecondary)
                }
                .forgeCard()
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationTitle("Cardio w tym tygodniu")
        .navigationBarTitleDisplayMode(.inline)
        .goalLight(week.isReached, $light)
        .sheet(isPresented: $isImporting) { CardioImportView() }
    }

    private func open() {
        router.isWorkoutOpen = true
        // The workout has to be on the screen before the stopwatch can lie on top of it.
        Task {
            try? await Task.sleep(for: .seconds(0.6))
            router.isTimerOpen = true
        }
    }
}

private struct CardioDays: View {
    let week: CardioWeek
    var body: some View {
        let top = max(30, week.days.map { $0.seconds / 60 }.max() ?? 0)
        HStack(alignment: .bottom, spacing: Space.xs) {
            ForEach(week.days) { day in
                let minutes = day.seconds / 60, isToday = Calendar.current.isDateInToday(day.date)
                VStack(spacing: 6) {
                    Text(minutes > 0 ? "\(minutes)" : " ").font(.footnote.weight(.semibold)).monospacedDigit()
                    RoundedRectangle(cornerRadius: 5).fill(day.seconds > 0 ? Color.forgeAccent.opacity(isToday ? 1 : 0.6) : Color.forgeTrack)
                        .frame(width: 24, height: max(4, 60 * Double(minutes) / Double(top)))
                    Text(day.date.formatted(.dateTime.weekday(.abbreviated))).font(.footnote.weight(isToday ? .semibold : .regular)).foregroundStyle(isToday ? Color.forgeText : Color.forgeSecondary).lineLimit(1).minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(day.date.formatted(.dateTime.weekday(.wide))): \(minutes) min")
            }
        }
    }
}

/// Starts or shows the stopwatch, under the open cardio set.
struct TimerButton: View {
    let set: WorkoutSet
    @Environment(WorkoutStore.self) private var store
    @Environment(AppRouter.self) private var router
    var body: some View {
        let timer = store.cardioTimer.flatMap { $0.setID == set.id ? $0 : nil }
        Button {
            hideKeyboard()
            store.startTimer(for: set)
            router.isTimerOpen = true
        } label: {
            if let timer {
                TimelineView(.periodic(from: timer.startedAt ?? .now, by: 1)) { timeline in
                    Label(NumberText.duration(Int(timer.elapsed(at: timeline.date))) + (timer.isRunning ? "" : " · pauza"), systemImage: "stopwatch").monospacedDigit()
                }
            } else { Label("Stoper", systemImage: "stopwatch") }
        }
        .buttonStyle(.forgeSecondary)
        .accessibilityIdentifier("cardioTimer")
    }
}

/// The stopwatch: a ring that closes at the goal. The time goes on when FORGE is closed.
struct CardioTimerView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var asksForDistance = false
    @State private var distance = ""
    /// Whether it ran before it was paused for the question.
    @State private var wasRunning = false

    var body: some View {
        NavigationStack {
            if let timer = store.cardioTimer, let set = store.cardioTimerSet, let item = set.item {
                ScrollView {
                    VStack(spacing: Space.l) {
                        TimelineView(.periodic(from: timer.startedAt ?? .now, by: 1)) { timeline in
                            let now = timeline.date, elapsed = timer.elapsed(at: now)
                            VStack(spacing: Space.xl) {
                                ring(timer, elapsed: elapsed, now: now)
                                facts(item, elapsed: Int(elapsed))
                            }
                        }
                        HStack(spacing: Space.m) {
                            Button { store.toggleTimer() } label: { Label(timer.isRunning ? "Pauza" : "Wznów", systemImage: timer.isRunning ? "pause.fill" : "play.fill") }
                                .accessibilityIdentifier("timerPause")
                            Button("+1 min") { store.extendTimer(by: 60) }.accessibilityLabel("Cel dłuższy o minutę")
                        }
                        .buttonStyle(.forgeSecondary)
                        Button("Zakończ i wpisz dystans") {
                            wasRunning = timer.isRunning
                            store.parkTimer()
                            distance = set.distanceMeters.map { NumberText.short(settings.displayDistance($0), decimals: 2) } ?? ""
                            asksForDistance = true
                        }
                        .buttonStyle(.forgePrimary)
                        .accessibilityIdentifier("timerFinish")
                    }
                    .padding(Space.l)
                }
                .forgeScreen()
                .navigationTitle(item.exerciseName)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button { dismiss() } label: { Image(systemName: "chevron.down") }.accessibilityLabel("Zwiń stoper")
                    }
                }
                .alert("Dystans", isPresented: $asksForDistance) {
                    TextField(settings.distanceUnit, text: $distance).keyboardType(.decimalPad)
                    Button("Zapisz") { finish(NumberText.parse(distance).map { settings.storedDistance(min($0, 1000)) }) }
                    Button("Bez dystansu") { finish(nil) }
                    Button("Wróć", role: .cancel) { if wasRunning { store.toggleTimer() } }
                } message: { Text("Ile \(settings.distanceUnit) pokazuje maszyna? Czas \(NumberText.duration(Int(timer.elapsed(at: .now)))) zapisze się w treningu.") }
            } else {
                Color.forgeBackground.ignoresSafeArea().onAppear { dismiss() }
            }
        }
        .tint(Color.forgeAccentText)
    }

    private func finish(_ meters: Double?) { if store.finishTimer(distanceMeters: meters) { dismiss() } }

    private func ring(_ timer: CardioTimer, elapsed: TimeInterval, now: Date) -> some View {
        let left = Int((Double(timer.goalSeconds) - elapsed).rounded(.up))
        return ZStack {
            GaugeRing(value: timer.progress(at: now), width: 12, ticks: 60) { Color.clear }
            VStack(spacing: Space.s) {
                Text(NumberText.duration(Int(elapsed))).font(.system(size: 60, weight: .bold).width(.expanded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                Text(left > 0 ? "zostało \(NumberText.duration(left))" : "cel zrobiony").font(.headline).monospacedDigit().foregroundStyle(left > 0 ? Color.forgeSecondary : Color.forgeAccentText)
            }
            .padding(36)
        }
        .frame(maxWidth: 320)
        .aspectRatio(1, contentMode: .fit)
        .padding(.top, Space.l)
        .padding(.horizontal, Space.m)
        .accessibilityElement(children: .combine)
    }

    private func facts(_ item: WorkoutExercise, elapsed: Int) -> some View {
        let week = CardioWeek(sessions: store.sessions, goalMinutes: settings.values.weeklyCardioMinutes, now: .now)
        let last = store.previousPerformance(of: item.exerciseSlug, kind: .cardio)?.sets.first
        return HStack(alignment: .top) {
            StatTile(label: "minuty w tygodniu", value: "\((week.seconds + elapsed) / 60) / \(week.goalMinutes)")
            if let last { StatTile(label: "ostatnio" + (last.distanceMeters.map { ", \(settings.distance($0))" } ?? ""), value: NumberText.duration(last.seconds)) }
        }
        .forgeCard()
    }
}
