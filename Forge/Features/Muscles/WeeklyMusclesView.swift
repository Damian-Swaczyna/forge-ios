import SwiftUI
import ForgeCore

/// What the figure shows. All of them count sets with estimated shares, none measures a muscle.
private enum MapMode: String, CaseIterable, Identifiable {
    case week, recency, fourWeeks
    var id: String { rawValue }
    var title: String {
        switch self {
        case .week: "Tydzień"
        case .recency: "Dni od pracy"
        case .fourWeeks: "4 tygodnie"
        }
    }
}

/// All workouts of one week on a single figure, the days since each muscle worked, or four weeks against the four before.
struct WeeklyMusclesView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(AgentStore.self) private var agent
    @State private var mode = MapMode.week
    @State private var weekOffset = 0
    @State private var selected: MuscleGroup?
    @State private var showsModel = false

    private var week: DateInterval {
        let calendar = Calendar.current
        let day = calendar.date(byAdding: .weekOfYear, value: weekOffset, to: .now) ?? .now
        return calendar.dateInterval(of: .weekOfYear, for: day) ?? DateInterval(start: day, duration: 604_800)
    }

    private var fourWeeks: [SessionRecord] {
        let calendar = Calendar.current
        return store.sessions(from: calendar.date(byAdding: .day, value: -27, to: calendar.startOfDay(for: .now)))
    }

    var body: some View {
        let sessions = switch mode {
        case .week: store.sessions(from: week.start, to: week.end)
        case .recency: store.sessions
        case .fourWeeks: fourWeeks
        }
        let loads = MuscleAnalytics.loads(sessions, weighting: settings.values.weighting)
        let target = settings.values.weeklySetTarget
        let days = TrainingAnalyst.daysSinceTrained(store.sessions, now: .now)
        let highlights = switch mode {
        case .week: settings.highlighter.byVolume(loads, weeklyTarget: target)
        case .recency: settings.highlighter.byRecency(days)
        // Four weeks of sets against four weeks of the goal.
        case .fourWeeks: settings.highlighter.byVolume(loads, weeklyTarget: target * 4)
        }
        ScrollView {
            VStack(spacing: Space.l) {
                switch mode {
                case .week: weekPicker
                case .recency: header("Dni od ostatniej pracy", "licząc od dzisiaj")
                case .fourWeeks: header("Ostatnie 4 tygodnie", "obok poprzednich 4 tygodni")
                }

                MuscleStage(intensities: highlights, selected: selected, height: 420, onOpenModel: { showsModel = true }) { selected = $0 }
                // Below the figure, so that it stays in the same place in every mode.
                HStack(spacing: Space.s) { ForEach(MapMode.allCases) { item in Chip(title: item.title, isOn: mode == item) { withAnimation(.snappy) { mode = item } } } }
                switch mode {
                case .week, .fourWeeks:
                    Text("Im jaśniejszy mięsień, tym bliżej celu \(NumberText.short(target)) serii w tygodniu. Dotknij mięśnia, aby zobaczyć szczegóły.")
                        .font(.footnote).foregroundStyle(Color.forgeSecondary).multilineTextAlignment(.center)
                case .recency: recencyLegend
                }

                switch mode {
                case .week: weekCards(sessions, loads, target)
                case .recency: recencyCard(days)
                case .fourWeeks: comparisonCard
                }
                Text(MuscleAnalytics.limitation).font(.footnote).foregroundStyle(Color.forgeSecondary)
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationTitle("Mapa mięśni")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { NavigationLink { MuscleSettingsView() } label: { Label("Ustawienia mapy", systemImage: "slider.horizontal.3") } }
        .fullScreenCover(isPresented: $showsModel) {
            MuscleModelView(title: "Mapa 3D", intensities: highlights, loads: loads, sessions: sessions, scopeTitle: scopeTitle)
        }
        .sheet(item: $selected) { MuscleDetailSheet(muscle: $0, scope: sessions, scopeTitle: scopeTitle) }
    }

    private var scopeTitle: String {
        switch mode {
        case .week: weekOffset == 0 ? "W tym tygodniu" : "W wybranym tygodniu"
        case .recency: "We wszystkich treningach"
        case .fourWeeks: "W ostatnich 4 tygodniach"
        }
    }

    private var weekPicker: some View {
        HStack {
            Button { weekOffset -= 1 } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                .accessibilityLabel("Poprzedni tydzień")
            Spacer()
            VStack(spacing: 2) {
                Text(weekOffset == 0 ? "Ten tydzień" : weekOffset == -1 ? "Poprzedni tydzień" : "\(-weekOffset) tyg. temu").font(.headline)
                Text("\(week.start.formatted(.dateTime.day().month())) – \(week.end.addingTimeInterval(-1).formatted(.dateTime.day().month()))")
                    .font(.footnote).foregroundStyle(Color.forgeSecondary)
            }
            Spacer()
            Button { weekOffset += 1 } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                .disabled(weekOffset == 0)
                .opacity(weekOffset == 0 ? 0.3 : 1)
                .accessibilityLabel("Następny tydzień")
        }
        .tint(Color.forgeAccentText)
    }
    private func header(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.headline)
            Text(detail).font(.footnote).foregroundStyle(Color.forgeSecondary)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
    }

    @ViewBuilder private func weekCards(_ sessions: [SessionRecord], _ loads: [MuscleGroup: MuscleLoad], _ target: Double) -> some View {
        if sessions.isEmpty {
            EmptyCard(icon: "figure.strengthtraining.traditional", title: "Brak treningów w tym tygodniu",
                      message: "Zapisany trening od razu pokaże się na mapie.")
        } else {
            let totals = sessions.map(StrengthAnalytics.totals)
            HStack(alignment: .top) {
                StatTile(label: "treningi", value: "\(sessions.count)")
                StatTile(label: "serie", value: "\(totals.map(\.sets).reduce(0, +))")
                StatTile(label: "objętość", value: settings.volume(totals.map(\.volumeKg).reduce(0, +)))
            }
            .forgeCard()

            let weak = MuscleAnalytics.undertrained(loads, weeklyTarget: target)
            if !weak.isEmpty {
                VStack(alignment: .leading, spacing: Space.s) {
                    // A week that is still running can't have had too little yet.
                    SectionTitle(title: weekOffset == 0 ? "Zostało do celu w tym tygodniu" : "Mało pracy w tym tygodniu")
                    Text(weak.map(\.name).joined(separator: ", ")).foregroundStyle(Color.forgeSecondary)
                }
                .forgeCard()
            }
            if weekOffset == 0, let insight = agent.report?.first(.neglectedMuscles) {
                InsightRow(insight: insight, allowsAnswer: false).forgeCard()
            }
            VStack(alignment: .leading, spacing: Space.l) {
                SectionTitle(title: "Rozkład serii", detail: "ile razy i ile serii")
                MuscleRanking(loads: loads, target: target) { selected = $0 }
            }
            .forgeCard()
        }
    }

    private var recencyLegend: some View {
        VStack(spacing: Space.s) {
            HStack(spacing: Space.m) {
                ForEach(MuscleHighlighter.recency, id: \.days) { step in
                    HStack(spacing: 4) {
                        Circle().fill(Color.forgeAccent.opacity(step.intensity)).frame(width: 10, height: 10)
                        Text(step.title)
                    }
                }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            Text("Ciemny mięsień nie pracował od co najmniej 14 dni. To kalendarz, a nie pomiar regeneracji.").multilineTextAlignment(.center)
        }
        .font(.footnote).foregroundStyle(Color.forgeSecondary)
    }

    @ViewBuilder private func recencyCard(_ days: [MuscleGroup: Int]) -> some View {
        if days.isEmpty {
            EmptyCard(icon: "calendar", title: "Brak treningów", message: "Po pierwszym treningu zobaczysz, kiedy pracował każdy mięsień.")
        } else {
            VStack(alignment: .leading, spacing: Space.m) {
                SectionTitle(title: "Ostatnia praca", detail: "dni temu")
                ForEach(MuscleGroup.allCases.sorted { (days[$0] ?? .max) > (days[$1] ?? .max) }) { muscle in
                    Button { selected = muscle } label: {
                        HStack {
                            Text(muscle.name).font(.subheadline)
                            Spacer()
                            Text(days[muscle].map { $0 == 0 ? "dzisiaj" : "\($0)" } ?? "nigdy").font(.subheadline.weight(.semibold)).monospacedDigit()
                        }
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .forgeCard()
        }
    }

    @ViewBuilder private var comparisonCard: some View {
        if let list = MuscleComparison.fourWeeks(store.sessions, now: .now, weighting: settings.values.weighting) {
            VStack(alignment: .leading, spacing: Space.m) {
                SectionTitle(title: "Serie w tygodniu", detail: "wcześniej i teraz")
                ForEach(list) { item in
                    HStack {
                        Text(item.muscle.name).font(.subheadline)
                        Spacer()
                        Text("\(NumberText.short(item.before)) → \(NumberText.short(item.now))").font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(item.muscle.name): wcześniej \(NumberText.short(item.before)), teraz \(NumberText.short(item.now))")
                }
                Text("Średnio na tydzień, z szacowanym udziałem mięśni pomocniczych.").font(.footnote).foregroundStyle(Color.forgeSecondary)
            }
            .forgeCard()
        } else {
            EmptyCard(icon: "chart.bar", title: "Za mało danych do porównania", message: "Potrzebny jest co najmniej jeden trening sprzed 4 do 8 tygodni.")
        }
    }
}

struct MuscleSettingsView: View {
    @Environment(AppSettings.self) private var settings
    var body: some View {
        Form {
            Section {
                slider("Mięśnie główne", \.primaryIntensity, 0.5...1)
                slider("Mięśnie pomocnicze", \.secondaryIntensity, 0.15...0.8)
            } header: { Text("Siła podświetlenia") }
            Section {
                slider("Mięśnie główne", \.weighting.primary, 0.5...1)
                slider("Mięśnie pomocnicze", \.weighting.secondary, 0...1)
            } header: { Text("Udział w serii") } footer: {
                Text("Przy 50% cztery serie wyciskania liczą się dla tricepsa jak dwie.")
            }
            Section {
                Stepper("Cel: \(NumberText.short(settings.values.weeklySetTarget)) serii", value: settings.binding(\.weeklySetTarget), in: 4...25)
            } header: { Text("Cel tygodniowy na mięsień") } footer: {
                Text("Mięsień świeci w pełni, gdy tygodniowa liczba serii osiągnie cel.")
            }
            MuscleStage(intensities: settings.highlighter.byRole(ExerciseCatalog.definition("machine-chest-press")?.muscles ?? []), height: 260)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
        }
        .forgeScreen()
        .navigationTitle("Ustawienia mapy")
    }

    private func slider(_ title: String, _ path: WritableKeyPath<AppSettings.Values, Double>, _ range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading) {
            HStack {
                Text(title)
                Spacer()
                Text(settings.values[keyPath: path].formatted(.percent.precision(.fractionLength(0)))).foregroundStyle(Color.forgeSecondary)
            }
            Slider(value: settings.binding(path), in: range, step: 0.05) { Text(title) }
        }
    }
}
