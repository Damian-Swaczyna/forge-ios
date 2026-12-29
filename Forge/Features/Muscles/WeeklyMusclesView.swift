import SwiftUI
import ForgeCore

/// All workouts of one week on a single figure.
struct WeeklyMusclesView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @State private var weekOffset = 0
    @State private var selected: MuscleGroup?
    @State private var showsModel = false

    private var week: DateInterval {
        let calendar = Calendar.current
        let day = calendar.date(byAdding: .weekOfYear, value: weekOffset, to: .now) ?? .now
        return calendar.dateInterval(of: .weekOfYear, for: day) ?? DateInterval(start: day, duration: 604_800)
    }

    var body: some View {
        let sessions = store.sessions(from: week.start, to: week.end)
        let loads = MuscleAnalytics.loads(sessions, weighting: settings.values.weighting)
        let target = settings.values.weeklySetTarget
        ScrollView {
            VStack(spacing: Space.l) {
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

                MuscleStage(intensities: settings.highlighter.byVolume(loads, weeklyTarget: target), selected: selected, height: 420, onOpenModel: { showsModel = true }) { selected = $0 }
                Text("Im jaśniejszy mięsień, tym bliżej celu \(NumberText.short(target)) serii w tygodniu. Dotknij mięśnia, aby zobaczyć szczegóły.")
                    .font(.footnote).foregroundStyle(Color.forgeSecondary).multilineTextAlignment(.center)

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
                            SectionTitle(title: "Mało pracy w tym tygodniu")
                            Text(weak.map(\.name).joined(separator: ", ")).foregroundStyle(Color.forgeSecondary)
                        }
                        .forgeCard()
                    }
                    VStack(alignment: .leading, spacing: Space.l) {
                        SectionTitle(title: "Rozkład serii", detail: "ile razy i ile serii")
                        MuscleRanking(loads: loads, target: target) { selected = $0 }
                    }
                    .forgeCard()
                }
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationTitle("Mapa mięśni")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { NavigationLink { MuscleSettingsView() } label: { Label("Ustawienia mapy", systemImage: "slider.horizontal.3") } }
        .fullScreenCover(isPresented: $showsModel) {
            MuscleModelView(title: "Mapa 3D", intensities: settings.highlighter.byVolume(loads, weeklyTarget: target), loads: loads, sessions: sessions,
                            scopeTitle: weekOffset == 0 ? "W tym tygodniu" : "W wybranym tygodniu")
        }
        .sheet(item: $selected) { MuscleDetailSheet(muscle: $0, scope: sessions, scopeTitle: weekOffset == 0 ? "W tym tygodniu" : "W wybranym tygodniu") }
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
